#!/usr/bin/env sh
# Render the minimal picker offscreen to a PNG without touching the desktop.
#   tests/preview/run.sh [state] [out.png]
# state: "" | filter | audio | settings | wallhaven | steam | effects | advanced | menu | flip | views | peek
#   tests/preview/run.sh shell   -> load the real shell.qml offscreen with selectorUi=minimal and
#                                  fail on any QML load error (catches missing qmldir entries etc.)
#   SKWD_PREVIEW_VIEW=<registry id> picks the layout, SKWD_PREVIEW_AUTOHIDE=1 hides the rail,
#   SKWD_PREVIEW_KEYS=right,right,down presses those navigate() keys first (logged as "PREVIEW key"),
#   SKWD_PREVIEW_GPU=1 renders in a real (briefly visible) window on the GPU instead of offscreen:
#   the only way to see shaders and MultiEffect, and to catch shaders a strict driver refuses.
# Uses a throwaway copy of the config (API keys blanked) so nothing real is written.
DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="${1:-}"
OUT="${2:-${TMPDIR:-/tmp}/skwd-minimal-preview${STATE:+-$STATE}.png}"
CFG_SRC="${SKWD_WALL_CONFIG:-$HOME/.config/skwd-wall}"
TMPCFG="$(mktemp -d)"
trap 'rm -rf "$TMPCFG"' EXIT
python3 - "$CFG_SRC/config.json" "$TMPCFG/config.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
def blank(o):
    if isinstance(o, dict):
        for k in list(o):
            if "apikey" in k.lower().replace("_", "") or k.lower() in ("token", "password"):
                o[k] = ""
            else:
                blank(o[k])
blank(d)
d["selectorUi"] = "minimal"
import os
mu = d.setdefault("minimalUi", {})
# SKWD_PREVIEW_VIEW=hex, SKWD_PREVIEW_AUTOHIDE=1: preview a layout / the auto-hiding rail
if os.environ.get("SKWD_PREVIEW_VIEW"): mu["view"] = os.environ["SKWD_PREVIEW_VIEW"]
if os.environ.get("SKWD_PREVIEW_AUTOHIDE"): mu.setdefault("rail", {})["autoHide"] = os.environ["SKWD_PREVIEW_AUTOHIDE"] == "1"
json.dump(d, open(sys.argv[2], "w"), indent=2)
PY
touch "$TMPCFG/.bootstrapped"
export SKWD_WALL_CONFIG="$TMPCFG"
export SKWD_WALL_INSTALL="$(cd "$DIR/../.." && pwd)"
export SKWD_MINIMAL_PREVIEW_OUT="$OUT"
export SKWD_MINIMAL_PREVIEW_STATE="$STATE"
PLATFORM=offscreen
if [ -n "$SKWD_PREVIEW_GPU" ]; then PLATFORM=wayland; else unset WAYLAND_DISPLAY; fi
if [ "$STATE" = "shell" ]; then
  ERRS="$(QT_QPA_PLATFORM=offscreen timeout 12 qs -p "$SKWD_WALL_INSTALL/shell.qml" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' \
    | grep -aE "WARN scene|ERROR|TypeError|ReferenceError|is not a type" \
    | python3 -c '
import re, sys
lines = sys.stdin.read().splitlines()
# offscreen has no layer-shell: a custom type that holds a PanelWindow reports
# "Type X unavailable" followed by "X.qml[..]: No PanelWindow backend loaded" (not a bug)
skip = set()
for i, l in enumerate(lines):
    m = re.search(r"Type (\w+) unavailable", l)
    if m and i + 1 < len(lines) and re.search(m.group(1) + r"\.qml\[.*No PanelWindow backend", lines[i + 1]):
        skip.add(i)
for i, l in enumerate(lines):
    if i not in skip and "No PanelWindow backend" not in l:
        print(l)
')"
  if [ -n "$ERRS" ]; then echo "SHELL LOAD FAIL"; echo "$ERRS"; exit 1; fi
  echo "SHELL LOAD OK"; exit 0
fi
QT_QPA_PLATFORM=$PLATFORM timeout $(( 40 + ${SKWD_PREVIEW_SHOT_DELAY:-0} / 1000 )) qs --allow-duplicate -p "$DIR/../../preview-minimal.qml" 2>&1 | sed 's/\x1b\[[0-9;]*m//g' | { [ -n "$SKWD_PREVIEW_LOG" ] && cat || grep -aE "PREVIEW|ERROR|Error|TypeError|ReferenceError|WARN.*qml|[Ss]hader" | head -40; }
echo "$OUT"
