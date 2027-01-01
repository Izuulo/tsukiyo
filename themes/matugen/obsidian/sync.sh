#!/bin/sh
# matugen post_hook for the Obsidian "Kitty" theme: copies the generated theme.css (and manifest.json)
# into .obsidian/themes/Kitty/ of every vault Obsidian knows about (~/.config/obsidian/obsidian.json).
# Obsidian reloads the active theme when its file changes. Pick it once: Settings > Appearance > Themes > Kitty.
dir="$(dirname "$(readlink -f "$0")")"
css="$HOME/.cache/tsukiyo/obsidian-kitty.css"
vaults="$HOME/.config/obsidian/obsidian.json"
[ -f "$css" ] && [ -f "$vaults" ] || exit 0
python3 -c 'import json,sys; [print(v["path"]) for v in json.load(open(sys.argv[1]))["vaults"].values()]' "$vaults" |
while IFS= read -r vault; do
    [ -d "$vault/.obsidian" ] || continue
    mkdir -p "$vault/.obsidian/themes/Kitty"
    cp "$dir/manifest.json" "$vault/.obsidian/themes/Kitty/manifest.json"
    cp "$css" "$vault/.obsidian/themes/Kitty/theme.css"
done
