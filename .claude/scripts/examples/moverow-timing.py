# --extra patch for oz-instrument.py: report every pinned-app reorder and how long moveRow blocked.
# Emits kicker.ozMoveLog(from, to, t0, t1); drag-reorder.js connects to it.
# If the anchor line changes, patch() fails loudly; update the anchor to match ItemGridView.qml.
patch('ItemGridView.qml',
      '                        item.GridView.view.model.moveRow(dragSource.itemIndex, item.itemIndex);\n',
      '                        var ozT0 = Date.now(), ozFrom = dragSource.itemIndex, ozTo = item.itemIndex;\n'
      '                        item.GridView.view.model.moveRow(dragSource.itemIndex, item.itemIndex);\n'
      '                        kicker.ozMoveLog(ozFrom, ozTo, ozT0, Date.now());\n')
patch('main.qml', '    property Item dragSource: null\n',
      '    property Item dragSource: null\n    signal ozMoveLog(int from, int to, double t0, double t1)\n')
