#!/usr/bin/env python3
"""Build an instrumented copy of the widget for plasmoidviewer test runs.

usage: oz-instrument.py <steps.js> <outdir> [--extra patches.py]

The copy:
  * mocks the footer's SessionManagement, so lock/shutdown buttons only log
    ("OZT MOCK lock called") and can never lock or shut down the session;
  * opens the menu automatically 2 s after load;
  * injects Tester.qml (next to this script) into the menu's focus scope, with
    the steps file pasted in. The steps file must define
        function makeSteps(t) { return [[delayMs, function() {...}], ...]; }
    Steps run in MenuRepresentation's scope, so ids like globalFavoritesGrid,
    allAppsGrid, runnerGrid, documentsFavoritesGrid, searchField, root, kicker,
    rootModel, runnerModel, dragHelper and the Tester helpers (t.log, t.find,
    t.cellCenter, ev = QtTest TestEvent, ...) are all reachable.

--extra runs a Python file with `patch(file, old, new)` in scope, for one-off
timing/logging patches. patch() asserts that `old` occurs exactly once, so a
stale patch fails loudly instead of silently doing nothing.
"""
import argparse
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.normpath(os.path.join(HERE, '..', '..', 'package'))

ap = argparse.ArgumentParser()
ap.add_argument('steps')
ap.add_argument('outdir')
ap.add_argument('--extra')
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


# Never really lock or shut down: mock SessionManagement, keep the real one reachable to check its API.
patch('Footer.qml', 'Sessions.SessionManagement { id: sessionManagement }',
      'Sessions.SessionManagement { id: realSessionManagement }\n'
      '    QtObject { id: sessionManagement; objectName: "mockSessions"\n'
      '        property bool canLock: realSessionManagement.canLock\n'
      '        property var realApi: realSessionManagement\n'
      '        function lock() { console.warn("OZT MOCK lock called") }\n'
      '        function requestShutdown() { console.warn("OZT MOCK requestShutdown called") }\n'
      '        function requestLogoutPrompt() { console.warn("OZT MOCK requestLogoutPrompt called") } }')
patch('Footer.qml', 'RowLayout {\n',
      'RowLayout {\n    objectName: "footerRow"\n    property alias sessions: sessionManagement\n')

# Open the menu automatically.
patch('CompactRepresentation.qml',
      '        dashWindow = menuComponent.createObject(root, { appletItem: root });\n',
      '        dashWindow = menuComponent.createObject(root, { appletItem: root });\n        ozSelfTestOpen.start();\n')
patch('CompactRepresentation.qml', '    Component {\n        id: menuComponent',
      '    Timer { id: ozSelfTestOpen; interval: 2000; onTriggered: dashWindow.toggle() }\n'
      '    Component {\n        id: menuComponent')

# Attach the step runner inside the menu.
patch('MenuRepresentation.qml', '        property bool done: false\n',
      '        property bool done: false\n\n        Tester { id: ozSelfTester }\n')

if args.extra:
    exec(open(args.extra).read(), {'patch': patch, 'ui': ui})

tester = open(os.path.join(HERE, 'Tester.qml')).read()
tester = tester.replace('//STEPS//', open(args.steps).read())
open(os.path.join(ui, 'Tester.qml'), 'w').write(tester)
print('built', args.outdir)
