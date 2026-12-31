#!/bin/bash
# Run an instrumented copy of the widget in plasmoidviewer and print its log.
#
# usage: oz-run.sh [--real | --headless] [--extra patches.py] <steps.js> <seconds> [plasmoidviewer args...]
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
# --headless: isolated as above, and in its own invisible KWin session. Nothing appears on the
# user's screen, and other windows can't take focus from the menu (which closes it). Needed for
# parallel runs. No real mouse input there.
#
# Prints OZT lines and QML errors. console.log normally goes to the journal, which every
# plasmoidviewer shares, so the output is sent to this run's own file instead. That makes
# parallel runs safe, as long as each has its own $OZ_WORK.
# A "main.qml: TypeError: Property 'isScreenUiReady'..." line is plasmoidviewer noise and is filtered.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${OZ_WORK:-${TMPDIR:-/tmp}/onzemenu-test}
real=0; headless=0; extra=()
while [ $# -gt 0 ]; do
    case $1 in
        --real) real=1; shift ;;
        --headless) headless=1; shift ;;
        --extra) extra=(--extra "$2"); shift 2 ;;
        *) break ;;
    esac
done
[ $# -ge 2 ] || { sed -n '2,19p' "$0"; exit 2; }
steps=$1; secs=$2; shift 2

mkdir -p "$WORK"
python3 -I "$HERE/oz-instrument.py" "$steps" "$WORK/pkg" "${extra[@]}" >/dev/null || exit 1
LOG=$WORK/viewer.log
export QT_FORCE_STDERR_LOGGING=1
cd "$WORK/pkg" || exit 1
if [ $real = 1 ]; then
    timeout "$secs" plasmoidviewer -a . "$@" >"$LOG" 2>&1
else
    wrap=(plasmoidviewer -a . "$@")
    if [ $headless = 1 ]; then
        # KWin takes the client as one command string. The time limit goes on the client: KWin
        # exits with it, but would outlive a killed dbus-run-session. The outer limit is a fallback.
        wrap=(kwin_wayland --virtual --no-lockscreen --no-global-shortcuts --socket "oz-test-$$"
              --exit-with-session "$(printf '%q ' timeout "$secs" "${wrap[@]}")")
        secs=$((secs + 10))
    fi
    H=$WORK/isohome; mkdir -p "$H/config" "$H/data" "$H/cache" "$H/state"
    XDG_CONFIG_HOME=${OZ_ISO_CONFIG:-$H/config} XDG_DATA_HOME=$H/data XDG_CACHE_HOME=$H/cache XDG_STATE_HOME=$H/state \
        timeout "$secs" dbus-run-session -- "${wrap[@]}" >"$LOG" 2>&1
fi
grep -aE "OZT|$WORK/pkg|TypeError|ReferenceError|Error:" "$LOG" | grep -vE "isScreenUiReady|xdg-desktop-portal-WARNING" \
    | sed "s|file://$WORK/pkg/contents/ui/||; s/^qml: //"
