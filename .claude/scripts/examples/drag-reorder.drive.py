# Scenario for drag-reorder.js (exec'd by oz-drive.py): drag pinned app 0 across cells 1-3,
# back to 0, then to 3, and drop it there. Expected final order: old 1|2|3 shifted left, 0 last.
move_to(*at('pin0')); time.sleep(0.5)
press(e.BTN_LEFT); time.sleep(0.2)
for name in ['pin1', 'pin2', 'pin3', 'pin0', 'pin3']:
    glide(name)
    log('arrived', name)
    time.sleep(1.0)
release(e.BTN_LEFT)
log('dropped')
time.sleep(2.0)
