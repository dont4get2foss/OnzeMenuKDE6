#!/usr/bin/env python3
"""Real-input test driver (uinput virtual mouse) for things synthetic QtTest events can't do on
Wayland: real popup menus, drag-and-drop, hover through the compositor.

usage: oz-drive.py [--real] [--move-to X,Y] [--seconds N] <steps.js> [plasmoidviewer args...]
  e.g. oz-drive.py .claude/scripts/examples/drag-reorder.js -l bottomedge -f horizontal

The scenario lives next to the steps file as <name>.drive.py and is exec'd with these in scope:
  at(name)        global coordinates of a target the QML side reported in its READY line
  move_to(x, y)   closed-loop pointer move (aborts if the cursor ends up outside the menu)
  glide(name)     slow move to a target while a button is held (for drags)
  press(btn) / release(btn)   btn is e.BTN_LEFT / e.BTN_RIGHT; press() refuses outside the menu
  cursor(), log(...), menu_windows(), kwin(js), time, e (evdev.ecodes), ui (the UInput device)
The steps file must log one line: t.log("READY " + JSON.stringify({size: [root.width, root.height],
targets: {name: [x, y], ...}})) with target coordinates in menu-window coordinates.

Requirements: python-evdev, and the user in the "input" group (for /dev/uinput).
This moves the user's REAL cursor while it runs. Every press is checked to be inside the test
menu window, so nothing else on the desktop gets clicked. Default is an isolated D-Bus session
with throwaway XDG dirs (same as oz-run.sh); --real uses the user's session: hover-only scenarios.
--move-to moves the menu window (e.g. onto another monitor) before the scenario runs.
"""
import argparse
import datetime
import json
import os
import subprocess
import sys
import time

from evdev import UInput, ecodes as e

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.environ.get('OZ_WORK', os.path.join(os.environ.get('TMPDIR', '/tmp'), 'onzemenu-test'))

ap = argparse.ArgumentParser()
ap.add_argument('--real', action='store_true')
ap.add_argument('--move-to')
ap.add_argument('--seconds', type=int, default=90)
ap.add_argument('--extra')
ap.add_argument('steps')
args, viewer_args = ap.parse_known_args()


def kwin(js):
    return subprocess.run([os.path.join(HERE, 'oz-kwin.sh'), js], capture_output=True, text=True).stdout.strip().splitlines()


def cursor():
    x, y = kwin('out(workspace.cursorPos.x + " " + workspace.cursorPos.y);')[0].split()
    return float(x), float(y)


def menu_windows():
    out = kwin('workspace.windowList().forEach(function(w){ if (w.resourceClass.indexOf("plasmoidviewer") >= 0) {'
               ' var g = w.frameGeometry; out(JSON.stringify({id: w.internalId.toString(), x: g.x, y: g.y, w: g.width,'
               ' h: g.height, popup: w.popupWindow, normal: w.normalWindow})); } });')
    return [json.loads(line) for line in out]


def journal(since):
    out = subprocess.run(['journalctl', '--user', '--since', since, '--no-pager', '-o', 'cat', '_COMM=plasmoidviewer'],
                         capture_output=True, text=True).stdout
    return [line for line in out.splitlines() if 'OZT' in line or WORK + '/pkg' in line]


def log(*a):
    print('DRV', *a, flush=True)


def inside(b, x, y):
    return b['x'] <= x < b['x'] + b['w'] and b['y'] <= y < b['y'] + b['h']


subprocess.run([sys.executable, '-I', os.path.join(HERE, 'oz-instrument.py'), args.steps, os.path.join(WORK, 'pkg')]
               + (['--extra', args.extra] if args.extra else []), check=True, capture_output=True)
env = dict(os.environ)
cmd = ['timeout', str(args.seconds), 'plasmoidviewer', '-a', '.'] + viewer_args
if not args.real:
    H = os.path.join(WORK, 'isohome')
    for d in ('config', 'data', 'cache', 'state'):
        os.makedirs(os.path.join(H, d), exist_ok=True)
    env.update(XDG_CONFIG_HOME=os.environ.get('OZ_ISO_CONFIG', H + '/config'), XDG_DATA_HOME=H + '/data',
               XDG_CACHE_HOME=H + '/cache', XDG_STATE_HOME=H + '/state')
    cmd = ['timeout', str(args.seconds), 'dbus-run-session', '--'] + cmd[2:]

ui = UInput({e.EV_REL: [e.REL_X, e.REL_Y], e.EV_KEY: [e.BTN_LEFT, e.BTN_RIGHT, e.BTN_MIDDLE]},
            name='onzemenu-selftest-pointer')
time.sleep(1.0)
since = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')
proc = subprocess.Popen(cmd, cwd=os.path.join(WORK, 'pkg'), env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
m = None


def move_to(tx, ty, tol=1.5, tries=25):
    for _ in range(tries):
        x, y = cursor()
        dx, dy = tx - x, ty - y
        if abs(dx) <= tol and abs(dy) <= tol:
            return x, y
        # Small relative steps keep pointer acceleration out of the way.
        sx = 0 if abs(dx) <= tol else max(-40, min(40, int(round(dx * 0.8)) or (1 if dx > 0 else -1)))
        sy = 0 if abs(dy) <= tol else max(-40, min(40, int(round(dy * 0.8)) or (1 if dy > 0 else -1)))
        ui.write(e.EV_REL, e.REL_X, sx); ui.write(e.EV_REL, e.REL_Y, sy); ui.syn()
        time.sleep(0.03)
    x, y = cursor()
    if not inside(m, x, y):
        raise SystemExit(f'ABORT: cursor {x},{y} not inside test window {m}')
    return x, y


def glide(name, steps=25, dt=0.03):
    tx, ty = at(name)
    x0, y0 = cursor()
    for _ in range(steps):
        ui.write(e.EV_REL, e.REL_X, int(round((tx - x0) / steps)))
        ui.write(e.EV_REL, e.REL_Y, int(round((ty - y0) / steps)))
        ui.syn(); time.sleep(dt)
    return move_to(tx, ty, tol=4)


def press(btn):
    x, y = cursor()
    if not inside(m, x, y):
        raise SystemExit(f'ABORT: refusing to press at {x},{y}: outside test window {m}')
    ui.write(e.EV_KEY, btn, 1); ui.syn()


def release(btn):
    ui.write(e.EV_KEY, btn, 0); ui.syn()


try:
    ready = None
    for _ in range(40):
        time.sleep(0.5)
        for line in journal(since):
            if 'OZT READY' in line:
                ready = json.loads(line.split('OZT READY ', 1)[1])
        if ready:
            break
    if not ready:
        raise SystemExit('menu never logged READY')
    W, H_ = ready['size']
    menus = [w for w in menu_windows() if abs(w['w'] - W) <= 2 and abs(w['h'] - H_) <= 2]
    if len(menus) != 1:
        raise SystemExit(f'could not identify the menu window among {menu_windows()}')
    m = menus[0]
    if args.move_to:
        tx, ty = [int(v) for v in args.move_to.split(',')]
        kwin('workspace.windowList().forEach(function(w){ if (w.internalId.toString() === "%s") { var g = w.frameGeometry;'
             ' w.frameGeometry = {x: %d, y: %d, width: g.width, height: g.height}; } });' % (m['id'], tx, ty))
        time.sleep(1.0)
        m = [w for w in menu_windows() if w['id'] == m['id']][0]
    log('menu window', m)

    def at(name):
        tx, ty = ready['targets'][name]
        return m['x'] + tx, m['y'] + ty

    scenario = os.path.splitext(args.steps)[0] + '.drive.py'
    exec(open(scenario).read())
finally:
    for b in (e.BTN_LEFT, e.BTN_RIGHT):
        release(b)
    time.sleep(1.5)
    proc.terminate()
    try:
        proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        proc.kill()
    ui.close()
    for line in journal(since):
        print(line.replace('file://' + WORK + '/pkg/contents/ui/', ''))
