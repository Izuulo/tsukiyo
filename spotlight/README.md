# Spotlight

A Spotlight-style search (Quickshell, `qs -c spotlight -d`) that results, previews and **faces** unfold out of.
In tsukiyo it runs inside Caelestia's launcher drawer (Super tap / Super+Space); standalone it is `qs -c spotlight -d`.

## Usage
Type to search apps, windows, actions, files and the web at once. Start the text with a prefix to search one thing only:

| prefix | searches | Enter |
|---|---|---|
| `=` | calculator (`qalc`) | copies the answer |
| `@` | open windows | focuses the window |
| `>` | desktop actions (`>` alone lists them all) | runs it |
| `/` | files in `$HOME` | opens the file |
| `!` | the web (Brave Search), or a URL (`! github.com`) | opens the search or site in Brave |
| `?` | Lumen (if the plugin is installed) | |
| `:` | the Pokémon party (`plugins/party/README.md`) | opens the face on it; Ctrl+Enter adds a Pokémon |
| `~` | Tankobon (`plugins/tankobon/README.md`): your library, `~mal …` MyAnimeList, `~>` commands; `~` alone opens the Tankobon panel | opens it in Tankobon; Ctrl+Enter resumes |
| `#` | clipboard history (cliphist), newest first; Super+V opens it. Shift+Delete removes the selected entry; the last row clears it all (Enter twice) | copies it back |

## Guide
**Ctrl+/** (rebindable in Settings → Keybinds) opens a card under the bar: the prefixes, Spotlight's own keys, the faces
and shortcut keywords, then the desktop's Hyprland keys. Typing filters it (`vol`, `screenshot`, `super shift`); Esc or
Ctrl+/ again closes it. Rows are hints, not buttons. Built by `lib/guide.js`; `ipc call spotlight guide` toggles it and
`guideDump` prints what it shows.

- **Desktop keys** come from `~/.config/hypr/hyprland.lua`: every `bind("KEYS", …)` line, grouped under the last
  `-- ## Name` header and described by its trailing `-- comment` (without one: a guess from the action). A new bind
  should get both.
- **A face's own keys**: give `Face.qml` a `guideKeys` property (`[{ keys: ["Ctrl", "Tab"], text: "Next tab" }]`) and
  they are shown first while the face is open (see `plugins/settings/Face.qml`).

## Settings
Type `settings` (or bind `qs -c spotlight ipc call spotlight face settings`; `faceWith settings shortcuts` opens a tab).
Ctrl+Tab switches tabs (rebindable in Keybinds), ↑ ↓ move, ← → change, Esc goes back to the search. Every change is saved at once to
`~/.config/spotlight/settings.json`, which you can also edit by hand (it reloads live; a broken edit keeps the last
good settings).

**Keybinds** (Settings → Keybinds): the key that opens Spotlight and the keys inside it. The open key is written to
`~/.config/hypr/spotlight-binds.lua` (generated, then `hyprctl reload`); `hyprland.lua` loads it with
`pcall(dofile, home .. "/.config/hypr/spotlight-binds.lua")` and falls back to Super tap / Super+Space without it.
`$SPOTLIGHT_HYPR_BINDS` writes it somewhere else and skips the reload (testing).

- **Appearance**: dim the screen behind Spotlight (0–90%), blur it, the panel's opacity, and its position. **Fonts**:
  the font (Enter opens a picker of the installed fonts, each shown in itself; type to filter) and the text size of
  the search bar and results (85–130%). `faceWith settings fonts` opens the picker directly.
- **Shortcuts**: keywords of your own. `gh` → "Open GitHub" as the Top Hit; with a Search URL
  (`https://github.com/search?q={query}`), `gh tokio` searches GitHub for tokio. A shortcut can also launch an app
  (`ff` → `firefox`, by desktop id) or run a command (`top` → `kitty -e btop`; `{query}` there is the typed text, shell-quoted).
- **Plugins**: turn any plugin off; its results, prefix and panel keywords go away until you turn it back on.
- **Web**: the browser (Brave, Firefox, Chromium or a command) and the search engine (Brave, DuckDuckGo, Google, Kagi or a `{query}` URL).

```json
{
  "appearance": { "dim": 0.35, "blur": false, "panelOpacity": 0.86, "position": "upper", "font": "", "textSize": 1 },
  "web": { "browser": "brave", "engine": "https://search.brave.com/search?q={query}" },
  "plugins": { "disabled": [] },
  "shortcuts": [
    { "keyword": "gh", "name": "GitHub", "type": "url", "target": "https://github.com",
      "search": "https://github.com/search?q={query}" }
  ]
}
```

**Blur** needs Hyprland to blur the backdrop's layer. Add to `~/.config/hypr/hyprland.lua` (Settings → Appearance copies it):
```lua
hl.layer_rule({ match = { namespace = "quickshell-spotlight-backdrop" }, blur = true, ignore_alpha = 0, no_anim = true })
hl.layer_rule({ match = { namespace = "quickshell-spotlight-dim" }, no_anim = true })
```
The dim is its own layer (`Backdrop.qml`) because the panel's layer already has a blur rule with `ignore_alpha = 0.3`:
a dim drawn there would blur the whole screen whenever it was darker than 30%.

## Requirements
- [Quickshell](https://quickshell.org) on Hyprland
- `qalc` (libqalculate) for the calculator
- `plocate`, with `scripts/index-home.sh` building `~/.cache/spotlight/home.db` (run by `spotlight-index.timer`)
- `wl-copy` (wl-clipboard) for copying results
- `brave` for web searches (or another browser, chosen in Settings)
- the actions plugin runs scripts from `~/.config/hypr/scripts/`, so edit `plugins/actions/Provider.qml` to match your setup
- for the tests: `node`, `jq`

## Install
Part of tsukiyo: Caelestia's launcher hosts it, so nothing to start. To run it on its own, link this folder to
`~/.config/quickshell/spotlight` and run `scripts/start.sh` (the daemon).

Two plugins live in other repos and are relative symlinks; without that checkout Spotlight just skips the plugin:
- `plugins/lumen` → `~/yoake/apps/lumen/integrations/spotlight/lumen` ([yoake](https://github.com/Izuulo/yoake));
  `~/yoake/apps/lumen/scripts/lumen-install` builds the app.
- `plugins/tallgrass` → `vendor/tallgrass` → `~/Documents/projects/tallgrass`. It imports `../../../../shell/launcher/core`,
  which is what the link in `shell/launcher/` is for.

## Adding a plugin
Make a folder `plugins/<id>/`. The daemon picks it up on its next start (`qs kill -c spotlight; qs -c spotlight -d -n`).

`plugin.json`:
| field | default | meaning |
|---|---|---|
| `id` | required | `[a-z][a-z0-9-]*`, the folder's name |
| `name` | id | shown name |
| `section` | name | header above this plugin's results |
| `prefix` | none | one character that sends the query to this plugin only (taken: `= @ / > ! ? : ~ #`) |
| `keywords` | [] | for faces: typing one offers "Open <faceTitle>" |
| `order` | 50 | section order (apps 10, shortcuts 12, panels 15, calc 20, windows 25, actions 30, files 40, web 99) |
| `weight` | 1 | multiplies scores (Top Hit competition) |
| `provider` | true | has `Provider.qml` |
| `preview` | false | has `Preview.qml` |
| `face` | false | has `Face.qml` |
| `prefixFace` | false | with `face`: typing the bare prefix into an empty bar opens `Face.qml` instead of the list (Tankobon's `~`); Esc goes back to an empty bar |
| `bar` | false | has `Bar.qml`: shown around the search field while this plugin's prefix is typed |
| `icon` / `glyph` / `faceTitle` | | for the face's result row and bar placeholder |
| `sections` | [] | for faces: parts you can search for directly, shown as a path: `[{ "title": "Appearance/Fonts", "arg": "fonts", "glyph"?, "keywords"? }]` gives "Settings/Appearance/Fonts", which opens the face with that `arg` |
| `hint` | none | grey text shown after the bare prefix (`! Search or enter a URL`) |

`Provider.qml`:
```qml
import QtQuick
import "../../core"
import "../../lib/match.js" as Match

ProviderBase {
    function search(term, prefixed) {          // term is never "" unless prefixed
        publish(term, [{ id: "mine:1", title: "Hello", subtitle: "demo", icon: "dialog-information",
                         score: Match.score(term, "hello") }])
    }
    function activate(item) { api.run(["notify-send", item.title]) }
}
```
Result fields: `id` (unique), `title`, `score` 0..1, plus optionally `subtitle` (shown on the selected row), `icon` (icon name or absolute path), `glyph`
(Nerd Font text), `noTop`, `face` (opening it unfolds that face), `keepOpen`, and anything your
`activate` needs. For commands, use `core/LatestJob.qml`: `job.request(term, argv)` → `onResult: (term, output) => publish(term, ...)`.

`Preview.qml`: an Item with `property var entry` and `property var api`.
`Bar.qml`: an Item with `property var api`; set `leftW` / `rightW` (room beside the text field) and `wantH` (bar height,
≥ 56) and paint those areas yourself; the panel widens to make room. Optional `barKey(event)` → true takes a key first.
`Face.qml`: an Item/FocusScope with `property var api`; set `implicitWidth` (≥ 680) and `implicitHeight`. Esc folds it back.
A face that sets `barHint` makes the bar editable: `barText(text)` (optional) sees each edit, `barKey(event)` → true takes a key, `barSubmit(text)` gets Enter with text (true clears the bar).
`activate(item, mods)` gets `{ ctrl }`, and an item with `face` plus `faceArg` opens that face with the face's `arg` property set; Ctrl+Enter on it calls `activate` instead.
Open it from a keybind with `qs -c spotlight ipc call spotlight face <id>`.

`api`: `home`, `colors` (matugen), `font`, `close()`, `openFace(id, arg)`, `closeFace()`, `run(argv)`, `openUrl(url)` (a new tab in the browser's
window on this workspace, or a new window if it has none here), `copy(text)`,
`hypr(lua)`, `usageBoost(key)`, `bumpUsage(key)`, `icon(name)`, `settings` (see Settings; `settings.web` has the browser
and engine), `saveSettings(next)`, `manifests`, `provider(id)` (another plugin's provider, or null), `selectedItem` (the highlighted row), `font` (the user's font), `monoFont` (the Nerd Font: use it for icon
glyphs and code), `textScale`.

Clickable things use `core/Press.qml` instead of a bare `MouseArea` (`import "../../core"`): it grows a little on
hover, squeezes while pressed and springs back, and `pulse()` plays the same bounce for a keyboard change.
`Press { id: p; hoverScale: 1; pressScale: 0.97; onClicked: ... }`, with `p.containsMouse` for a hover colour.

**Icons:** an `Image` whose source is `api.icon(...)` (an `image://icon/` URL) must NOT set
`asynchronous: true`. The icon provider builds a QPixmap, and doing that off the GUI thread aborts the
whole daemon (`__cxa_pure_virtual` in `QPixmap::load`). Async is fine for `file://` images.

## Testing
- `node --test tests/`: the lib/ unit tests
- `SPOTLIGHT_NOFOCUS=1 qs -c spotlight -d -n`, then `tests/ipc-check.sh "<text>" '<jq>'` and `tests/shot.sh "<text>" <name>`
  (`tests/shot.sh face:settings:web web` shots a face's tab). `SPOTLIGHT_SETTINGS=<copy of tests/fixtures/settings.json>`
  runs it with test settings instead of yours: `gh`, `gh tokio`, `ff`, `top`.
