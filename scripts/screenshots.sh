#!/usr/bin/env bash
# Retake the README screenshots: an empty workspace, then the launcher, dashboard, wallpaper strip and sidebar,
# each captured from the focused monitor into docs/screenshots/*.webp. Takes ~15 s, then puts you back where you were.
#   scripts/screenshots.sh [workspace]   (default 9; use one with no windows on it)
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); O=$R/docs/screenshots; WS=${1:-9}
Q="qs -c caelestia ipc call"
[ "$($Q lock isLocked 2>/dev/null)" = true ] && { echo "the session is locked; unlock it first" >&2; exit 1; }
mon=$(hyprctl monitors -j | python3 -c 'import json,sys; print(next(m["name"] for m in json.load(sys.stdin) if m["focused"]))')
back=$(hyprctl activeworkspace -j | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
dnd=$($Q notifs isDndEnabled 2>/dev/null || echo false)   # no notification popups in the shots; restored after
tmp=$(mktemp -d); trap 'rm -rf "$tmp"; [ "$dnd" = true ] || $Q notifs disableDnd >/dev/null; hyprctl dispatch "hl.dsp.focus({ workspace = $back })" >/dev/null' EXIT
$Q notifs enableDnd >/dev/null
shot() { grim -o "$mon" "$tmp/$1.png" && magick "$tmp/$1.png" -resize 1920x -quality 82 "$O/$1.webp" && echo "  $1.webp"; }
mkdir -p "$O"
hyprctl dispatch "hl.dsp.focus({ workspace = $WS })" >/dev/null; sleep 6   # let open popups time out
shot desktop
$Q drawers toggle launcher;  sleep 1.2; shot launcher;   $Q drawers toggle launcher;  sleep 0.8
$Q drawers toggle dashboard; sleep 1.2; shot dashboard;  $Q drawers toggle dashboard; sleep 0.8
$Q launcher wallpaper;       sleep 2;   shot wallpapers; $Q launcher wallpaper;       sleep 0.8
$Q drawers toggle sidebar;   sleep 1.2; shot sidebar;    $Q drawers toggle sidebar;   sleep 0.8
echo "Check them for anything private before committing: git -C $R status docs/screenshots"
