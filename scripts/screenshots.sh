#!/usr/bin/env bash
# Retake the README screenshots: an empty workspace, then the launcher, dashboard, wallpaper strip and sidebar,
# each captured from the focused monitor into docs/screenshots/*.webp. Then puts you back where you were.
#   scripts/screenshots.sh [-w workspace] [main-wallpaper [theme-wallpaper...]]
# -w: a workspace with no windows on it (default 9). MAIN: the wallpaper the full set is taken on (default: the current
# one). Each THEME wallpaper adds a dashboard shot, theme-1.webp, theme-2.webp..., to show the colours following it.
# Your wallpaper (a picture, or a video / Workshop scene) comes back afterwards.
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); O=$R/docs/screenshots; WS=9
[ "${1:-}" = -w ] && { WS=$2; shift 2; }
Q="qs -c caelestia ipc call"
[ "$($Q lock isLocked 2>/dev/null)" = true ] && { echo "the session is locked; unlock it first" >&2; exit 1; }
for w in "$@"; do [ -f "$w" ] || { echo "no such wallpaper: $w" >&2; exit 1; }; done
mon=$(hyprctl monitors -j | python3 -c 'import json,sys; print(next(m["name"] for m in json.load(sys.stdin) if m["focused"]))')
back=$(hyprctl activeworkspace -j | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
dnd=$($Q notifs isDndEnabled 2>/dev/null || echo false)   # no notification popups in the shots (DND, and the ones
# already up are hidden before each shot); restored after
wall=$($Q wallpaper get); video=$($Q wallpaper isVideo)
last=$(cat "$HOME/.cache/skwd-wall/last-wallpaper.json" 2>/dev/null || echo '{}')   # what skwd plays: {type, path, we_id}
tmp=$(mktemp -d)

restore() {
    rm -rf "$tmp"
    [ "$dnd" = true ] || $Q notifs disableDnd >/dev/null || true
    if [ $# -gt 0 ]; then   # only when this run changed the wallpaper
        if [ "$video" = true ]; then
            # the scene / video's first frame for the colours, then the player itself (as the launcher does)
            what=$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(json.dumps({k: d[k] for k in ("type", "path", "we_id") if d.get(k)}))' "$last")
            caelestia wallpaper -f "$wall" >/dev/null 2>&1 || true
            $Q wallpaper videoOn "" "$what" >/dev/null || true
            screens=$(hyprctl monitors -j | python3 -c 'import json,sys; print(json.dumps([m["name"] for m in json.load(sys.stdin)]))')
            skwd wall apply "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); d["screens"]=json.loads(sys.argv[2]); print(json.dumps(d))' "$what" "$screens")" >/dev/null || true
        else
            $Q wallpaper set "$wall" >/dev/null || true
        fi
    fi
    hyprctl dispatch "hl.dsp.focus({ workspace = $back })" >/dev/null
}
trap 'restore "$@"' EXIT
$Q notifs enableDnd >/dev/null

hide() { $Q notifs enableDnd >/dev/null; $Q notifs hidePopups >/dev/null; }   # again each time: a theme change can reload the shell
shot() { hide; sleep 1; hide; sleep 0.6; grim -o "$mon" "$tmp/$1.png" && magick "$tmp/$1.png" -resize 1920x -quality 82 "$O/$1.webp" && echo "  $1.webp"; }
# Sets a wallpaper and waits for matugen and the light/dark crossfade. Now and then the screen ends up showing another
# picture, so a 64x36 capture is compared with the wallpaper (RMSE; a match is well under 0.2) and it's set again.
setwall() {
    local d try
    magick "$1" -resize '64x36^' -gravity center -extent 64x36 "$tmp/ref.png"
    for try in 1 2 3; do
        $Q wallpaper set "$1" >/dev/null; sleep 12
        grim -o "$mon" - | magick - -resize '64x36!' "$tmp/now.png"
        d=$(magick compare -metric RMSE "$tmp/now.png" "$tmp/ref.png" null: 2>&1 | sed -E 's/.*\((.*)\).*/\1/' || true)
        python3 -c 'import sys; sys.exit(float(sys.argv[1]) >= 0.2)' "$d" && { echo "  $(basename "$1") is on screen ($d)"; return; }
        echo "  the screen doesn't show $(basename "$1") (difference $d), setting it again" >&2
    done
    echo "couldn't get $(basename "$1") on screen" >&2; exit 1
}
mkdir -p "$O"
hyprctl dispatch "hl.dsp.focus({ workspace = $WS })" >/dev/null
[ $# -gt 0 ] && setwall "$1"
sleep 1.5
shot desktop
$Q drawers toggle launcher;  sleep 1.2; shot launcher;   $Q drawers toggle launcher;  sleep 0.8
$Q drawers toggle dashboard; sleep 1.2; shot dashboard;  $Q drawers toggle dashboard; sleep 0.8
$Q launcher wallpaper;       sleep 4;   shot wallpapers; $Q launcher wallpaper;       sleep 0.8
$Q drawers toggle sidebar;   sleep 1.2; shot sidebar;    $Q drawers toggle sidebar;   sleep 0.8
i=0
for w in "${@:2}"; do
    i=$((i + 1)); setwall "$w"
    $Q drawers toggle dashboard; sleep 1.2; shot "theme-$i"; $Q drawers toggle dashboard; sleep 0.8
done
echo "Check them for anything private before committing: git -C $R status docs/screenshots"
