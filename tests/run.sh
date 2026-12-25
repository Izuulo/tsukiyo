#!/usr/bin/env bash
# tsukiyo's checks: Caelestia's shell loads with upstream Quickshell, its Hyprland starts no second keyring or polkit
# agent, the login command survives greetd, the qs wrapper routes right, the JS tests pass, and no personal details are committed.
set -u
R=$(cd "$(dirname "$0")/.." && pwd); fail=0
"$R/checks/check-shell.sh" || fail=1
"$R/checks/check-execs.sh" || fail=1
"$R/tests/greeter.test.sh" || fail=1     # the login command under greetd's rules, with kigae's session loop
"$R/tests/qs-wrapper.test.sh" || fail=1  # bin/qs sends only Caelestia to upstream Quickshell
python3 -I "$R/tests/wooting.test.py" >/dev/null 2>&1 || { echo "failed: python3 -I tests/wooting.test.py"; fail=1; }  # wooting-sync: Fn, modes
node --test "$R"/tests/*.test.mjs "$R"/spotlight/tests/*.test.mjs >/dev/null 2>&1 \
  || { echo "node tests failed: node --test tests/*.test.mjs spotlight/tests/*.test.mjs"; fail=1; }
# Personal details: e-mail addresses and LAN addresses. Upstream code (shell/) and third-party shaders are skipped;
# config/shell.json names the file manager by full path because ~/.local/bin isn't on Hyprland's PATH.
if git -C "$R" grep -nIE '/home/[a-z0-9_-]{2,}/|@gmail\.|192\.168\.[0-9]+\.[0-9]+[^/0-9]' -- ':!shell' ':!config/cava/shaders' ':!tests/run.sh' \
     ':!spotlight/tests' ':!spotlight/plugins/*/tests'; then
    echo "personal details committed"; fail=1
fi
[ $fail -eq 0 ] && echo "tsukiyo: ok"
exit $fail
