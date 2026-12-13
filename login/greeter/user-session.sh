#!/bin/sh
# The command the login screen hands greetd (sync.sh copies it to /var/lib/qs-greeter). One word on purpose:
# greetd 0.10 joins the command with plain spaces before running it through sh, so a quoted `sh -c '<script>'`
# falls apart (sh runs just "if" and the login dies at once). Runs as you, with $HOME set by greetd.
# Tested by tests/greeter.test.sh, which runs it the way greetd does.
# The dots session loop (~/.local/bin/yomichi-session, from the dots switcher) runs Hyprland in a loop so
# `dots switch <profile>` can restart Hyprland with another desktop without logging out. If it is missing, or
# fails within 5 s, this starts plain Hyprland instead, so a broken loop can never lock you out.
LOG=${XDG_STATE_HOME:-$HOME/.local/state}/yomichi/dots/session.log
S=$HOME/.local/bin/yomichi-session
if [ -x "$S" ]; then
    t0=$(date +%s)
    "$S" && exit 0
    rc=$?
    [ $(( $(date +%s) - t0 )) -ge 5 ] && exit "$rc"   # it ran: a real session that ended badly
    mkdir -p "$(dirname "$LOG")"
    echo "$(date '+%F %T') user-session: yomichi-session failed at once ($rc), starting plain Hyprland" >> "$LOG"
fi
exec start-hyprland
