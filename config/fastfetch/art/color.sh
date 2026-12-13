#!/usr/bin/env bash
# Prints the colour (#rrggbb) the fastfetch art <name> is drawn in. Used by tint.sh (logo.png) and the fish
# function (art shown as text), so both always agree.
#   default: the terminal's text colour, so the art reads like the text next to it in light and dark alike
#     - Caelestia profile (CAELESTIA_KITTY is a real file): the foreground Caelestia sends kitty
#       (OSC 10 in ~/.local/state/caelestia/sequences.txt)
#     - yomichi: matugen's kitty foreground (~/.config/kitty/matugen-colors.conf)
#   library/<name>.color overrides it for one art: "#rrggbb", or "accent" for the old rule (the theme's
#   primary colour, white in mono mode or when the primary is grey)
name=${1:-yoru}
art=~/.config/fastfetch/art
over=$([ -f "$art/library/$name.color" ] && tr -d ' \n' <"$art/library/$name.color")
if [[ $over =~ ^#[0-9a-fA-F]{6}$ ]]; then
    echo "$over"
    exit
fi
if [ "$over" = accent ]; then
    hex=$(grep -oE '"keys": "#[0-9a-fA-F]{6}"' ~/.config/fastfetch/config.jsonc | grep -oE '#[0-9a-fA-F]{6}')
    [ "$(cat ~/.cache/hypr-theme-mode 2>/dev/null)" = mono ] && hex=
    if [ -n "$hex" ]; then
        r=$((16#${hex:1:2})) g=$((16#${hex:3:2})) b=$((16#${hex:5:2}))
        mx=$((r > g ? (r > b ? r : b) : (g > b ? g : b))) mn=$((r < g ? (r < b ? r : b) : (g < b ? g : b)))
        # HLS saturation < 0.08 counts as grey
        d=$((mx - mn)) l2=$((mx + mn))
        den=$((l2 <= 255 ? l2 : 510 - l2))
        if [ "$den" -gt 0 ] && [ $((d * 100)) -ge $((den * 8)) ]; then echo "$hex"; exit; fi
    fi
    echo "#ffffff"
    exit
fi
# yoake (Noctalia profile) also points CAELESTIA_KITTY at a real file, its own kitty snippet
# (~/.config/noctalia/kitty.conf); kitty's colours there come from Noctalia, which renders them into
# ~/.local/state/yoake/kitty-colors.conf. Use that foreground, not Caelestia's.
noct=~/.local/state/yoake/kitty-colors.conf
if [[ $CAELESTIA_KITTY == */noctalia/kitty.conf ]] && [ -f "$noct" ]; then
    fg=$(grep -oE '^foreground[[:space:]]+#[0-9a-fA-F]{6}' "$noct" | grep -oE '#[0-9a-fA-F]{6}')
    if [ -n "$fg" ]; then
        echo "$fg"
        exit
    fi
fi
seq=~/.local/state/caelestia/sequences.txt
if [ -n "$CAELESTIA_KITTY" ] && [ "$CAELESTIA_KITTY" != /dev/null ] && [ -f "$seq" ]; then
    fg=$(grep -aoE ']10;rgb:[0-9a-fA-F]{2}/[0-9a-fA-F]{2}/[0-9a-fA-F]{2}' "$seq" | head -1)
    if [ -n "$fg" ]; then
        fg=${fg#*rgb:}
        echo "#${fg//\//}"
        exit
    fi
fi
fg=$(grep -oE '^foreground[[:space:]]+#[0-9a-fA-F]{6}' ~/.config/kitty/matugen-colors.conf 2>/dev/null | grep -oE '#[0-9a-fA-F]{6}')
echo "${fg:-#ffffff}"
