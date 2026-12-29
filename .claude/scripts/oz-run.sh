#!/bin/bash
# Run an instrumented copy of the widget in plasmoidviewer and print its log.
#
# usage: oz-run.sh [--real] [--extra patches.py] <steps.js> <seconds> [plasmoidviewer args...]
#   e.g. oz-run.sh .claude/scripts/examples/smoke.js 12 -l bottomedge -f horizontal
#
# Default: a private D-Bus session with throwaway XDG dirs under $OZ_WORK/isohome, so
# favorites, activity data and widget config never touch the user's real profile.
# Favorites are shared by every KDE menu through kactivitymanagerd, so anything that adds,
# removes, reorders or launches MUST run isolated.
#
# --real: run on the user's real session (real apps, recent files, file search results).
# Only for read-only steps: hovering, typing a search, scrolling. Never click/launch/reorder.
#
# Prints OZT lines and QML errors from the journal (console.log goes to the journal, not stderr).
# A "main.qml: TypeError: Property 'isScreenUiReady'..." line is plasmoidviewer noise and is filtered.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${OZ_WORK:-${TMPDIR:-/tmp}/onzemenu-test}
real=0; extra=()
while [ $# -gt 0 ]; do
    case $1 in
        --real) real=1; shift ;;
        --extra) extra=(--extra "$2"); shift 2 ;;
        *) break ;;
    esac
done
[ $# -ge 2 ] || { sed -n '2,15p' "$0"; exit 2; }
steps=$1; secs=$2; shift 2

mkdir -p "$WORK"
python3 -I "$HERE/oz-instrument.py" "$steps" "$WORK/pkg" "${extra[@]}" >/dev/null || exit 1
since=$(date '+%Y-%m-%d %H:%M:%S')
cd "$WORK/pkg" || exit 1
if [ $real = 1 ]; then
    timeout "$secs" plasmoidviewer -a . "$@" >/dev/null 2>&1
else
    H=$WORK/isohome; mkdir -p "$H/config" "$H/data" "$H/cache" "$H/state"
    XDG_CONFIG_HOME=${OZ_ISO_CONFIG:-$H/config} XDG_DATA_HOME=$H/data XDG_CACHE_HOME=$H/cache XDG_STATE_HOME=$H/state \
        timeout "$secs" dbus-run-session -- plasmoidviewer -a . "$@" >/dev/null 2>&1
fi
sleep 0.3
journalctl --user --since "$since" --no-pager -o cat _COMM=plasmoidviewer \
    | grep -E "OZT|$WORK/pkg|TypeError|ReferenceError|Error:" | grep -v "isScreenUiReady" \
    | sed "s|file://$WORK/pkg/contents/ui/||"
