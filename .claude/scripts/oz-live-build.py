#!/usr/bin/env python3
"""Build a diagnostic copy of the widget to install into the user's REAL plasmashell.

usage: oz-live-build.py <outdir> [--extra patches.py] [--no-watchdog]

Unlike oz-instrument.py there are no mocks and no step runner: the build behaves exactly like
the normal widget, plus:
  * kicker.ozp(...) logs "OZP <appletId> scrX=<screen x> <epoch ms> ..." to the journal, so lines
    from several panel instances (one per monitor) can be told apart and lined up in time;
  * a 20 ms watchdog timer that logs "STALL <n>ms" whenever the GUI thread was blocked > 100 ms
    (all instances share one plasmashell thread, so every instance reports the same stall).
Add the logging you need with --extra (patch(file, old, new) is in scope, and it asserts a
unique match). See .claude/skills/live-diagnose/SKILL.md for the full consent/restore procedure.

Read the log with:
  journalctl --user --since "-10 min" -o cat _COMM=plasmashell | grep OZP
"""
import argparse
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.normpath(os.path.join(HERE, '..', '..', 'package'))

ap = argparse.ArgumentParser()
ap.add_argument('outdir')
ap.add_argument('--extra')
ap.add_argument('--no-watchdog', action='store_true')
args = ap.parse_args()

shutil.rmtree(args.outdir, ignore_errors=True)
shutil.copytree(SRC, args.outdir)
ui = os.path.join(args.outdir, 'contents', 'ui')


def patch(name, old, new):
    p = os.path.join(ui, name)
    s = open(p).read()
    n = s.count(old)
    assert n == 1, f'{name}: expected exactly one match, found {n}: {old[:80]!r}'
    open(p, 'w').write(s.replace(old, new))


helper = '''
    // OZP diagnostic logging (oz-live-build.py). Not part of the normal widget.
    function ozp() {
        var a = Array.prototype.slice.call(arguments);
        console.log("OZP", Plasmoid.id, "scrX=" + Math.round(kicker.screenGeometry.x), Date.now(), a.join(" "));
    }
'''
if not args.no_watchdog:
    helper += '''    Timer {
        property double last: 0
        interval: 20; repeat: true; running: true
        onTriggered: {
            var now = Date.now();
            if (last && now - last > 100) kicker.ozp("STALL", (now - last) + "ms");
            last = now;
        }
    }
'''
patch('main.qml', '''    Kicker.DragHelper {
        id: dragHelper
    }
''', '''    Kicker.DragHelper {
        id: dragHelper
    }
''' + helper)

if args.extra:
    exec(open(args.extra).read(), {'patch': patch, 'ui': ui})
print('built', args.outdir)
