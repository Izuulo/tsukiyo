# Caelestia's fish sources ~/.config/caelestia/user-config.fish (install.sh links it here). tsukiyo's fastfetch:
# the `fastfetch art|inv|reg|flip` wrapper and its completions (this folder), the `ff` abbreviation, and a
# plain-fastfetch greeting instead of Caelestia's banner + `fastfetch --key-padding-left 5` (misaligns the art).
set -l yfish (path dirname (path resolve (status filename)))
if test -d "$yfish"
    test -f $yfish/functions/fastfetch.fish; and source $yfish/functions/fastfetch.fish
    test -f $yfish/conf.d/fastfetch-art.fish; and source $yfish/conf.d/fastfetch-art.fish
    # Tab completions of tsukiyo's own tools (`tm`): Caelestia's ~/.config/fish isn't ours, so add the folder to the path
    test -d $yfish/completions; and not contains $yfish/completions $fish_complete_path; and set -a fish_complete_path $yfish/completions
    # tsukiyo's own fish functions (cachyupdate, ...)
    not contains $yfish/functions $fish_function_path; and set -a fish_function_path $yfish/functions
end
abbr -a ff fastfetch

function fish_greeting
    fastfetch
end

# zoxide: Caelestia's config.fish inits it as `cd` only (`--cmd cd`), so `z`/`zi` didn't exist. Add them on top.
if functions -q __zoxide_z
    function z --wraps=__zoxide_z --description 'zoxide jump'
        __zoxide_z $argv
    end
    function zi --wraps=__zoxide_zi --description 'zoxide interactive jump'
        __zoxide_zi $argv
    end
end

# Colour in the terminal: under the monochrome scheme (theme-mode) Caelestia's sequences.txt (cat'ed just before
# this file) sets ANSI colours 0-15 to greys, so fish highlighting/starship/ls all went monochrome. Reset just the
# 16-colour palette (OSC 104) back to the terminal's own (kitty: matugen-colors.conf) and keep the grey bg/fg.
if string match -q '*"variant": "monochrome"*' < ~/.local/state/caelestia/scheme.json 2>/dev/null
    printf '\e]104\e\\'
end

# yoake (Noctalia profile, CAELESTIA_KITTY is its own kitty snippet): Noctalia gives kitty its colours through that
# snippet, so undo all of Caelestia's sequences.txt (foreground, background, cursor, selection, 16-colour palette)
# and let kitty show the colours from its config. Under tsukiyo this does nothing.
if string match -q '*/noctalia/kitty.conf' -- "$CAELESTIA_KITTY"
    printf '\e]110\e\\\e]111\e\\\e]112\e\\\e]117\e\\\e]119\e\\\e]104\e\\'
end
