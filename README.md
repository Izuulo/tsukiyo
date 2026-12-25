<div align="center">

# 月夜 &nbsp;tsukiyo

**A moonlit Hyprland rice built on [Caelestia](https://github.com/caelestia-dots/caelestia)**<br>
<sub>see-through glass · colours that follow the wallpaper · a Spotlight-style launcher · animated wallpaper transitions</sub>

<br>

![last commit](https://img.shields.io/github/last-commit/Izuulo/tsukiyo?style=for-the-badge&logo=git&logoColor=cdd6f4&labelColor=11111b&color=8aa9f9)
![stars](https://img.shields.io/github/stars/Izuulo/tsukiyo?style=for-the-badge&logo=starship&logoColor=cdd6f4&labelColor=11111b&color=b4a4f7)
![repo size](https://img.shields.io/github/repo-size/Izuulo/tsukiyo?style=for-the-badge&logo=files&logoColor=cdd6f4&label=size&labelColor=11111b&color=94c8e8)
![license](https://img.shields.io/badge/license-GPL--3.0-c6a0f6?style=for-the-badge&labelColor=11111b)

<br>

<a href="#features"><kbd> <br> &nbsp;Features&nbsp; <br> </kbd></a>&ensp;
<a href="#gallery"><kbd> <br> &nbsp;Gallery&nbsp; <br> </kbd></a>&ensp;
<a href="#install"><kbd> <br> &nbsp;Install&nbsp; <br> </kbd></a>&ensp;
<a href="#keys"><kbd> <br> &nbsp;Keys&nbsp; <br> </kbd></a>&ensp;
<a href="#credits"><kbd> <br> &nbsp;Credits&nbsp; <br> </kbd></a>

<br><br>

<img src="docs/screenshots/lockscreen.webp" alt="tsukiyo lock screen: weather, clock, system stats and media" width="100%">

</div>

<br>

## The setup

tsukiyo (月夜, "moonlit night") is my daily desktop: Caelestia's shell, forked and made glassier, plus a few things of my
own on top: a Spotlight that lives in the launcher, a wallpaper strip with downloads, wallpaper transitions and a
greeter that matches the lock screen. It started inside [yomichi](https://github.com/Izuulo/yomichi), my earlier
from-scratch desktop, and is its own repo now.

<table>
<tr><td><b>OS</b></td><td><a href="https://cachyos.org">CachyOS</a> (Arch)</td>
    <td><b>Compositor</b></td><td><a href="https://hyprland.org">Hyprland</a>, Lua config</td></tr>
<tr><td><b>Shell</b></td><td><a href="https://github.com/caelestia-dots/shell">Caelestia</a> on <a href="https://quickshell.org">Quickshell</a></td>
    <td><b>Launcher</b></td><td>Spotlight (in this repo)</td></tr>
<tr><td><b>Terminal</b></td><td><a href="https://sw.kovidgoyal.net/kitty">kitty</a> (and foot)</td>
    <td><b>Shell</b></td><td><a href="https://fishshell.com">fish</a> + <a href="https://starship.rs">starship</a></td></tr>
<tr><td><b>Editor</b></td><td><a href="https://neovim.io">Neovim</a> (<a href="https://lazyvim.org">LazyVim</a>)</td>
    <td><b>Colours</b></td><td><a href="https://github.com/InioX/matugen">matugen</a> + Caelestia's scheme</td></tr>
<tr><td><b>Wallpapers</b></td><td><a href="https://github.com/liixini/skwd-wall">skwd-wall</a>, wallfx, linux-wallpaperengine</td>
    <td><b>Login</b></td><td><a href="https://sr.ht/~kennylevinsen/greetd">greetd</a> + a Quickshell greeter</td></tr>
<tr><td><b>Files</b></td><td><a href="https://yazi-rs.github.io">yazi</a></td>
    <td><b>Extras</b></td><td>fastfetch · btop · cava · spicetify</td></tr>
</table>

## Features

### Glass look
Caelestia's shell, forked: see-through panels, lighter blur, borders in the wallpaper's colours, and a light mode that is
actually readable (kitty lifts low-contrast text, the glass gets more opaque) and crossfades when it flips.

### Spotlight
A Spotlight-style search inside Caelestia's launcher (tap `Super`). Type to search apps, windows, actions, files and the
web at once, or start with a prefix to search one thing. `Ctrl+/` opens a guide with every prefix and key.

<details>
<summary><b>Prefixes</b></summary>
<br>

| Prefix | Searches | Enter |
|---|---|---|
| `=` | calculator (`qalc`) | copies the answer |
| `@` | open windows | focuses it |
| `>` | desktop actions (`>` alone lists them) | runs it |
| `/` | files in `$HOME` | opens it |
| `!` | the web, or a URL (`! github.com`) | opens it in the browser |
| `#` | clipboard history (also `Super+V`) | copies it back |
| `~` | Tankobon: your library, `~mal …` MyAnimeList | opens it in Tankobon |
| `:` | the Pokémon party | opens its face |

Plugins live in [`spotlight/plugins/`](spotlight/plugins): apps, windows, files, calc, web, emoji, clipboard, actions,
power, settings, shortcuts, Tankobon and more. Details in [`spotlight/README.md`](spotlight/README.md).

</details>

### Wallpaper strip
`Alt+X` opens a strip of your wallpapers: pictures, videos and Wallpaper Engine scenes. Download more from
[Wallhaven](https://wallhaven.cc) or the Steam Workshop without leaving it (filters, ratings, a big preview with stats),
and the **Recent** tab keeps what you've used in the last day.

Right-click a wallpaper for its panel: favourite, delete, and a Wallpaper Engine scene's own options (clock, weather,
colours, …) as Wallpaper Engine's app shows them. The **Scene** chip opens it for what's playing, with pause and sound.

### wallfx
Wallpaper changes are animated: a line draws the new wallpaper's subject, fills it in, and the rest of the picture grows
out of it. Crops follow the subject on each screen, so it stays in view on every monitor.

### Theming
One colour scheme for everything, taken from the wallpaper or monochrome, light or dark. `tm` (`theme-mode`) switches it,
or `Super+Shift+T`.

<details>
<summary><b>What follows the theme</b></summary>
<br>

Hyprland borders · Caelestia's shell · kitty · Neovim · GTK 3/4 · Qt (Kvantum, qt6ct) · fastfetch · btop · cava ·
starship · Spotify (spicetify) · Brave · Obsidian · Luciole · Tankobon · the lock screen and greeter · the Wooting
keyboard's RGB (`tm wooting on`, or `tm wooting fn` to see the Fn layer's own colours while Fn is held).

Templates are in [`themes/matugen/templates/`](themes/matugen/templates).

</details>

### Login
A Quickshell greetd greeter that looks like Caelestia's lock: same colours, wallpaper, avatar and clock, kept in sync by
a user service. There is a plain-text fallback, so you can always get in.

## Gallery

<div align="center">

| | |
|:---:|:---:|
| ![Desktop](docs/screenshots/desktop.webp) | ![Launcher with Spotlight](docs/screenshots/launcher.webp) |
| <sub>Desktop</sub> | <sub>Launcher with Spotlight</sub> |
| ![Dashboard](docs/screenshots/dashboard.webp) | ![Wallpaper strip](docs/screenshots/wallpapers.webp) |
| <sub>Dashboard</sub> | <sub>Wallpaper strip</sub> |
| ![Sidebar](docs/screenshots/sidebar.webp) | ![Lock screen](docs/screenshots/lockscreen.webp) |
| <sub>Sidebar</sub> | <sub>Lock screen</sub> |

</div>

### Every wallpaper, its own theme
The same dashboard on five more wallpapers. Each one brings its own colours, and a bright one switches to light mode.

<div align="center">

| | | |
|:---:|:---:|:---:|
| ![Coral](docs/screenshots/theme-1.webp) | ![Cream, light mode](docs/screenshots/theme-2.webp) | ![Ocean blue](docs/screenshots/theme-3.webp) |
| <sub>Coral</sub> | <sub>Cream, light mode</sub> | <sub>Ocean blue</sub> |
| ![Dusk](docs/screenshots/theme-4.webp) | ![Periwinkle](docs/screenshots/theme-5.webp) | ![Crimson](docs/screenshots/dashboard.webp) |
| <sub>Dusk</sub> | <sub>Periwinkle</sub> | <sub>Crimson</sub> |

</div>

## Install

> [!IMPORTANT]
> This is for **Arch / CachyOS with Hyprland**. It's my own desktop, so expect a few things tuned to my machine
> (monitors go in `hypr/local.lua`, game launchers in `bin/`).

<details open>
<summary><b>1. Packages</b></summary>
<br>

```sh
paru -S --needed caelestia-shell caelestia-cli foot kitty fish starship direnv app2unit matugen skwd-daemon
```

The `caelestia-shell` version must match [`shell/.upstream-version`](shell/.upstream-version). The installer lists
whatever is still missing at the end.

</details>

<details open>
<summary><b>2. Clone and install</b></summary>
<br>

```sh
git clone https://github.com/Izuulo/tsukiyo.git ~/tsukiyo
cd ~/tsukiyo
./install.sh --dry-run    # see what would change
./install.sh              # link configs, clone Caelestia's dots, install services, build upstream Quickshell
```

> [!TIP]
> `install.sh` never deletes anything. A real file or folder where a link goes is moved to
> `~/.local/state/tsukiyo/backup/<date>/`. Re-running it is safe, and `--links` does only the links.

</details>

<details>
<summary><b>3. Monitors</b></summary>
<br>

The first run copies `hypr/local.example.lua` to `hypr/local.lua`. Put this machine's monitors there; it isn't committed.

</details>

<details>
<summary><b>4. Login screen (optional)</b></summary>
<br>

```sh
pkexec env HOME=$HOME bash ~/tsukiyo/login/greeter/install.sh $USER
```

After that, `tsukiyo-greeter-sync.path` keeps it matched to your wallpaper and colours.

</details>

<details>
<summary><b>Why two Quickshells?</b></summary>
<br>

Caelestia's shell needs **upstream** Quickshell, while skwd-wall needs the system `qs` (noctalia-qs).
[`scripts/build-quickshell.sh`](scripts/build-quickshell.sh) builds upstream into `~/.local/opt/quickshell-upstream`,
and [`bin/qs`](bin/qs) sends `qs -c caelestia` there and everything else to `/usr/bin/qs`.
Rebuild after a Qt update: `scripts/build-quickshell.sh --rebuild`.

</details>

Log out and back in (or restart Hyprland) when it's done.

## Keys

| Keys | Does |
|---|---|
| <kbd>Super</kbd> (tap) / <kbd>Super</kbd>+<kbd>Space</kbd> | launcher with Spotlight |
| <kbd>Ctrl</kbd>+<kbd>/</kbd> (in Spotlight) | every key and prefix |
| <kbd>Super</kbd>+<kbd>V</kbd> | clipboard history |
| <kbd>Alt</kbd>+<kbd>X</kbd> | wallpaper strip |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd> | monochrome ⇄ wallpaper colours |
| <kbd>Super</kbd>+<kbd>T</kbd> / <kbd>N</kbd> / <kbd>W</kbd> / <kbd>E</kbd> | kitty / Neovim / browser / files |
| <kbd>Super</kbd>+<kbd>Q</kbd> · <kbd>F</kbd> · <kbd>Alt</kbd>+<kbd>Space</kbd> | close · fullscreen · float |
| <kbd>Super</kbd>+<kbd>1…0</kbd> · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>1…0</kbd> | go to · move to workspace |
| <kbd>Super</kbd>+<kbd>S</kbd> / <kbd>M</kbd> / <kbd>D</kbd> | scratchpad / music / chat workspace |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>S</kbd> · <kbd>Print</kbd> · <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>A</kbd> | region shot · screen shot · annotate |
| <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd> · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> | Caelestia's own launcher · sidebar |

The wallpaper panel can be bound too: `qs -c caelestia ipc call scene togglePause` (also `pause`, `resume`, `panel`,
`list`, `set <name> <value>`, `defaults`).

The full list is in [`hypr/shared/binds-shared.lua`](hypr/shared/binds-shared.lua); Spotlight's guide reads the same file.

## Layout

<details>
<summary><b>What's where</b></summary>
<br>

```
tsukiyo/
├── shell/           Caelestia's shell QML (forked from caelestia-dots/shell, version in shell/.upstream-version)
├── spotlight/       Spotlight: search engine + plugins, hosted by the launcher drawer
├── wallpaper/       wallpaper picker (skwd-wall based) and wallfx/ transitions
├── wallpapers/      a few wallpapers of my own (sources in wallpapers/SOURCES.md)
├── hypr/            hypr-user.lua + hypr-vars.lua (Caelestia's hooks), local.lua (this machine's monitors, not committed)
│   └── shared/      keybinds (binds-shared.lua) and the scripts they run (screenshots, clipboard, …)
├── login/           greetd greeter and the lock screen it reuses
├── config/          app configs: kitty, nvim, fastfetch, gtk, ghostty, luciole, btop, cava, yazi, spicetify, …
├── themes/          matugen templates, Kvantum, Brave theme
├── bin/             qs wrapper (upstream Quickshell for Caelestia), tm/theme-mode, wooting-sync, game launchers
├── fish/            fish additions (fastfetch wrapper, completions, cachyupdate)
├── kitty/           Caelestia's kitty glass
├── systemd/         user services: wallfx, skwd-daemon drop-in, Spotlight index, auto-tagging, greeter sync
├── checks/ tests/   preflight checks and tests (tests/run.sh)
└── install.sh       links all of the above into place
```

</details>

<details>
<summary><b>Working on it</b></summary>
<br>

```sh
cd ~/tsukiyo
tests/run.sh                     # shell loads, no stray keyring/polkit agent, JS tests, no personal details
caelestia shell -r               # restart the shell after QML changes
hyprctl reload                   # after hypr/ changes
scripts/screenshots.sh           # retake the README screenshots
```

Updating Caelestia's shell when `caelestia-shell` moves to a new tag:

```sh
git subtree pull --prefix shell https://github.com/caelestia-dots/shell.git <tag> --squash
echo <tag> > shell/.upstream-version
```

</details>

## Credits

- [caelestia-dots](https://github.com/caelestia-dots) for Caelestia's shell and Hyprland dots, which this is built on (GPL-3.0).
- [skwd-wall](https://github.com/liixini/skwd-wall) by liixini, the base of the wallpaper picker (MIT, `wallpaper/LICENSE`).
- [pocket-dots](https://github.com/diegoMalagrida/pocket-dots) by diegoMalagrida, where wallfx comes from (GPL-3.0).
- [Quickshell](https://quickshell.org), [Hyprland](https://hyprland.org), [matugen](https://github.com/InioX/matugen).
- README layout borrowed from [end-4](https://github.com/end-4/dots-hyprland), [gh0stzk](https://github.com/gh0stzk/dotfiles) and [elenapan](https://github.com/elenapan/dotfiles).

<br>

<div align="center">

<sub>GPL-3.0, see <a href="LICENSE">LICENSE</a> · made under a 月 by <a href="https://github.com/Izuulo">Izuulo</a></sub>

</div>
