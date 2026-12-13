#!/usr/bin/env bash
# Tests the login screen's session command the way greetd 0.10 runs it: greetd joins the argv with plain spaces
# (no quoting) into  sh -c '<profile lines>; exec <cmd>'.  A command with shell syntax inside one argv element
# falls apart there; that is how the 2026-12-08 login loop happened (in yomichi). Run: tests/greeter.test.sh
set -uo pipefail
R=$(cd "$(dirname "$0")/.." && pwd)
# the dots switcher (session loop + dots) when installed; its part of the test is skipped without it
SESSION=$(readlink -f "$HOME/.local/bin/yomichi-session" 2>/dev/null); DOTS=$(readlink -f "$HOME/.local/bin/dots" 2>/dev/null)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PASS=0 FAIL=0
check() { if eval "$1"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $2"; fi; }

# greetd's wrapper, copied from the format string in the greetd binary (strings $(which greetd))
greetd_run() {  # greetd_run <argv...>
  local IFS=' '
  HOME=$T/home PATH="$T/bin:$PATH" XDG_STATE_HOME=$T/home/.local/state \
    sh -c "[ -f /etc/profile ] && . /etc/profile; [ -f \$HOME/.profile ] && . \$HOME/.profile; exec $*"
}
setup() {  # setup <yomichi-session stub body or "none">
  rm -rf "$T/home" "$T/bin" "$T/ran"; mkdir -p "$T/home/.local/bin" "$T/bin" "$T/data"
  printf '#!/bin/sh\necho start-hyprland >> %s/ran\n' "$T" > "$T/bin/start-hyprland"
  chmod +x "$T/bin/start-hyprland"
  if [ "$1" != none ]; then
    printf '#!/bin/sh\necho yomichi-session >> %s/ran\n%s\n' "$T" "$1" > "$T/home/.local/bin/yomichi-session"
    chmod +x "$T/home/.local/bin/yomichi-session"
  fi
  cp "$R/login/greeter/user-session.sh" "$T/data/user-session.sh"; chmod +x "$T/data/user-session.sh"
}
ran() { tr '\n' ' ' 2>/dev/null < "$T/ran" | sed 's/ $//'; }

# --- the command in shell.qml: every argv element is one word with no shell syntax ---
line=$(grep -m1 'property var sessionCmd:' "$R/login/greeter/shell.qml")
check '[ -n "$line" ]' "shell.qml defines sessionCmd"
words=$(grep -o '"[^"]*"' <<<"$line")
check '! grep -q "[[:space:];|&\$]" <<<"$words"' "no sessionCmd element has spaces or shell syntax ($words)"
check 'grep -q "user-session.sh" <<<"$line"' "sessionCmd runs user-session.sh"
check 'grep -q "user-session.sh" "$R/login/greeter/sync.sh"' "sync.sh installs user-session.sh"

# --- the harness itself catches the old command ---
setup 'exit 0'
greetd_run /bin/sh -c 'if [ -x "$HOME/.local/bin/yomichi-session" ]; then exec "$HOME/.local/bin/yomichi-session"; fi; exec start-hyprland' >/dev/null 2>&1
check '[ -z "$(ran)" ]' "the 2026-12-08 command runs nothing under greetd (harness sanity)"

# --- user-session.sh under greetd's join rule ---
setup 'exit 0'
greetd_run "$T/data/user-session.sh"; rc=$?
check '[ "$(ran)" = yomichi-session ] && [ $rc -eq 0 ]' "runs yomichi-session when installed"

setup none
greetd_run "$T/data/user-session.sh"
check '[ "$(ran)" = start-hyprland ]' "falls back to start-hyprland when yomichi-session is missing"

setup 'exit 1'
greetd_run "$T/data/user-session.sh"
check '[ "$(ran)" = "yomichi-session start-hyprland" ]' "falls back to start-hyprland when yomichi-session fails at once"
check 'grep -q "failed at once" "$T/home/.local/state/yomichi/dots/session.log"' "the fallback is logged"

# --- the real session loop under greetd, with a fake Hyprland that logs out at once ---
if [ -x "$SESSION" ] && [ -x "$DOTS" ]; then
  setup none
  ln -s "$SESSION" "$T/home/.local/bin/yomichi-session"
  ln -s "$DOTS" "$T/home/.local/bin/dots"
  DOTS_QUICK=0 DOTS_NO_SPLASH=1 greetd_run "$T/data/user-session.sh"
  check 'grep -q "^.* start " "$T/home/.local/state/yomichi/dots/session.log"' "the real session loop starts and logs it"
  check '[ "$(ran)" = start-hyprland ]' "the real session loop ran Hyprland once"
else
  echo "greeter: dots not installed, skipped the real session loop"
fi

echo "greeter: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
