#!/bin/bash
# Install or upgrade the widget for the current user from ./package, and verify the copy.
#
# usage: oz-install.sh
#
# Installs to ~/.local/share/plasma/plasmoids/OnzeMenu. Running panel instances keep the old
# QML until Plasma restarts; leave the restart to the user (it reloads their panels):
#   plasmashell --replace &      (or log out and back in)
set -eu
REPO=$(cd "$(dirname "$0")/../.." && pwd)
DEST=$HOME/.local/share/plasma/plasmoids/OnzeMenu
if [ -d "$DEST" ]; then
    kpackagetool6 -t Plasma/Applet -u "$REPO/package" | tail -1
else
    kpackagetool6 -t Plasma/Applet -i "$REPO/package" | tail -1
fi
if diff -rq "$REPO/package" "$DEST" >/dev/null; then
    echo "installed copy matches $(git -C "$REPO" rev-parse --abbrev-ref HEAD) @ $(git -C "$REPO" rev-parse --short HEAD)$(git -C "$REPO" diff --quiet || echo ' + uncommitted changes')"
else
    echo "WARNING: installed copy differs from $REPO/package" >&2
    exit 1
fi
echo "Restart Plasma to load it: plasmashell --replace &"
