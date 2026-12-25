# Tab completion for `tm` (bin/theme-mode): every option with a short note, so you don't have to remember them.
# Press Tab after `tm ` (or after `tm mode `, `tm --wallpaper `, ...) and fish lists what's valid there.

# The words typed after the command, without the one being completed: `tm mode li<Tab>` -> "mode".
function __tm_words
    set -l t (commandline -opc)
    set -e t[1]
    string join ' ' -- $t
end
# True when the words so far match this regex (anchored). `__tm_at ''` = nothing typed yet.
function __tm_at
    set -l w (__tm_words)
    string match -rq -- "^($argv[1])\$" "$w"
end

for cmd in tm theme-mode
    complete -c $cmd -f

    # --- first word ---
    complete -c $cmd -n '__tm_at ""' -a mono       -d 'Colour: white/grey accents on dark, whatever the wallpaper'
    complete -c $cmd -n '__tm_at ""' -a wallpaper  -d 'Colour: accents follow the wallpaper (also: tm wallpaper auto …)'
    complete -c $cmd -n '__tm_at ""' -a toggle     -d 'Colour: flip between mono and wallpaper-coloured (Super+Shift+T)'
    complete -c $cmd -n '__tm_at ""' -a status     -d 'Colour: show which one is on (mono or wallpaper)'
    complete -c $cmd -n '__tm_at ""' -a light      -d 'Switch to light mode now (Caelestia)'
    complete -c $cmd -n '__tm_at ""' -a dark       -d 'Switch to dark mode now (Caelestia)'
    complete -c $cmd -n '__tm_at ""' -a flip       -d 'Light <-> dark, whichever it is not now'
    complete -c $cmd -n '__tm_at ""' -a mode       -d 'Light/dark: mode light|dark|toggle|status'
    complete -c $cmd -n '__tm_at ""' -a --wallpaper -d 'Wallpaper settings: status, auto on|off (also -w)'
    complete -c $cmd -n '__tm_at ""' -a auto       -d 'Shortcut for --wallpaper auto: should a wallpaper pick light/dark?'
    complete -c $cmd -n '__tm_at ""' -a wooting    -d 'Wooting keyboard RGB follows the accent: on|fn|off|cycle|toggle|status'

    # --- tm mode … ---
    complete -c $cmd -n '__tm_at "mode"' -a light  -d 'Light mode now'
    complete -c $cmd -n '__tm_at "mode"' -a dark   -d 'Dark mode now'
    complete -c $cmd -n '__tm_at "mode"' -a toggle -d 'Light <-> dark (the default)'
    complete -c $cmd -n '__tm_at "mode"' -a status -d 'Print the current mode'

    # --- tm --wallpaper … (also -w, and `wallpaper <cmd>`) ---
    complete -c $cmd -n '__tm_at "--wallpaper|-w|wallpaper"' -a status -d 'Show auto on/off, the mode and the wallpaper file'
    complete -c $cmd -n '__tm_at "--wallpaper|-w|wallpaper"' -a auto   -d 'Whether a wallpaper change picks light or dark by the picture'

    # --- tm auto … and tm --wallpaper auto … ---
    complete -c $cmd -n '__tm_at "auto|(--wallpaper|-w|wallpaper) auto"' -a on     -d 'A wallpaper change picks light/dark (from the next change)'
    complete -c $cmd -n '__tm_at "auto|(--wallpaper|-w|wallpaper) auto"' -a off    -d 'Keep the current mode whatever the wallpaper'
    complete -c $cmd -n '__tm_at "auto|(--wallpaper|-w|wallpaper) auto"' -a toggle -d 'Flip auto on <-> off'
    complete -c $cmd -n '__tm_at "auto|(--wallpaper|-w|wallpaper) auto"' -a status -d 'Print whether auto is on or off'

    # --- tm wooting … ---
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a on     -d 'Keyboard RGB follows the theme accent'
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a fn     -d "Follows it, but holding Fn shows the Fn layer's colours"
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a off    -d "Back to the keyboard's own profile"
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a cycle  -d 'on -> fn -> off -> on'
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a toggle -d 'Flip on <-> off'
    complete -c $cmd -n '__tm_at "(wooting|kb|keyboard)"' -a status -d 'Print on, fn or off'
end
