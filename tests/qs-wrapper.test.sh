#!/usr/bin/env bash
# bin/qs (on PATH first only in this Hyprland, via hypr-user.lua): `-c caelestia` goes to the private upstream
# Quickshell build, everything else to the system qs. Run: tests/qs-wrapper.test.sh
set -uo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); W=$R/bin/qs
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0 FAIL=0
check() { if eval "$1"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $2"; fi; }
mkdir -p "$T/up/bin"
printf '#!/bin/sh\necho "upstream QML=$QML_IMPORT_PATH $*"\n' > "$T/up/bin/qs"; printf '#!/bin/sh\necho "system $*"\n' > "$T/sysqs"
chmod +x "$T/up/bin/qs" "$T/sysqs"
qsw() { QS_UPSTREAM=$T/up QS_SYSTEM=$T/sysqs QML_IMPORT_PATH= "$W" "$@"; }
check '[ "$(qsw -c caelestia -n -d)" = "upstream QML=$T/up/lib/qt6/qml -c caelestia -n -d" ]' "qs -c caelestia goes to upstream with its QML dir"
check '[ "$(qsw --config=caelestia list)" = "upstream QML=$T/up/lib/qt6/qml --config=caelestia list" ]' "qs --config=caelestia goes to upstream"
check '[ "$(qsw -c spotlight ipc call x)" = "system -c spotlight ipc call x" ]' "other configs stay on the system qs"
check '[ "$(qsw -p caelestia)" = "system -p caelestia" ]' "a path named caelestia is not the config"
check '[ "$(QS_UPSTREAM=$T/none QS_SYSTEM=$T/sysqs "$W" -c caelestia)" = "system -c caelestia" ]' "no upstream build: falls back to the system qs"
echo "qs wrapper: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
