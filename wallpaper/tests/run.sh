#!/usr/bin/env sh
DIR="$(cd "$(dirname "$0")" && pwd)"
export SKWD_WALL_QML="$(cd "$DIR/../qml" && pwd)"
RT="$(mktemp -d)"
export XDG_RUNTIME_DIR="$RT"
unset WAYLAND_DISPLAY

QT_QPA_PLATFORM=offscreen qs -p "$DIR/qs" >"$RT/out.log" 2>&1
code=$?
sed 's/\x1b\[[0-9;]*m//g' "$RT/out.log" | grep -aE 'QMLTEST|  - ' || true
rm -rf "$RT"
# input tests (synthetic wheel events) need QtTest's runner
QTR=/usr/lib/qt6/bin/qmltestrunner; [ -x "$QTR" ] || QTR="$(command -v qmltestrunner6 || command -v qmltestrunner)"
if [ -x "$QTR" ]; then
  out="$(QT_QPA_PLATFORM=offscreen "$QTR" -input "$DIR/qmltest" 2>&1)" || code=1
  printf '%s\n' "$out" | grep -aE '^(FAIL|Totals)|Actual|Expected'
fi
python3 -I "$DIR/wallhaven_tags_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL wallhaven_tags_test.py"; code=1; }
python3 -I "$DIR/wallfx_caelestia_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL wallfx_caelestia_test.py"; code=1; }
python3 -I "$DIR/wallfx_noctalia_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL wallfx_noctalia_test.py"; code=1; }
python3 -I "$DIR/wallfx_count_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL wallfx_count_test.py"; code=1; }
python3 -I "$DIR/clear_covers_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL clear_covers_test.py"; code=1; }
python3 -I "$DIR/steam_thumbs_test.py" 2>&1 | tail -1 | grep -q "^OK" || { echo "FAIL steam_thumbs_test.py"; code=1; }
sh "$DIR/upscale_test.sh" | tail -1 | grep -q "^OK" || { echo "FAIL upscale_test.sh"; code=1; }
exit $code
