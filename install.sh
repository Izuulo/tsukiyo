#!/usr/bin/env bash
# tsukiyo installer: links this repo into ~/.config and ~/.local/bin, clones Caelestia's upstream dots (Hyprland,
# foot, starship), installs the user services and builds the private upstream Quickshell.
#
#   ./install.sh            do everything (safe to re-run: links that are already right are left alone)
#   ./install.sh --dry-run  print what would change, change nothing
#   ./install.sh --links    only the links (no clone, no build, no services)
#
# Nothing is ever deleted: whatever sits where a link goes is moved to ~/.local/state/tsukiyo/backup/<date>/.
set -euo pipefail
R=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
UP=${CAELESTIA_DOTS:-$HOME/.local/share/tsukiyo/caelestia-dots}   # upstream caelestia-dots/caelestia clone
BK=$HOME/.local/state/tsukiyo/backup/$(date +%Y%m%d-%H%M%S)
DRY=""; ONLY_LINKS=""
for a in "$@"; do case $a in
  --dry-run) DRY=1 ;; --links) ONLY_LINKS=1 ;;
  -h|--help) sed -n 2,9p "$0"; exit 0 ;;
  *) echo "unknown option: $a" >&2; exit 2 ;;
esac; done

say() { printf '  %s\n' "$*"; }
# link <dest under $HOME> <source>: point ~/<dest> at <source> in one rename; back up whatever was there
link() {
  local dest=$HOME/$1 src=$2
  [ -e "$src" ] || { say "skip ~/$1 (no $src)"; return; }
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then return; fi
  if [ -n "$DRY" ]; then say "link ~/$1 -> $src"; return; fi
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mkdir -p "$BK/$(dirname "$1")" && mv "$dest" "$BK/$1" && say "backed up ~/$1 -> $BK/$1"
  fi
  ln -sfn "$src" "$dest.tsukiyo-tmp" && mv -Tf "$dest.tsukiyo-tmp" "$dest"
  say "linked ~/$1"
}

if [ -z "$ONLY_LINKS" ]; then
  echo "Caelestia upstream dots"
  if [ -d "$UP/.git" ]; then [ -n "$DRY" ] || timeout 120 git -C "$UP" pull -q --ff-only || say "pull failed (local edits?), kept as is"
  elif [ -n "$DRY" ]; then say "clone caelestia-dots/caelestia -> $UP"
  else mkdir -p "$(dirname "$UP")" && timeout 120 git clone -q --depth 1 https://github.com/caelestia-dots/caelestia.git "$UP"; fi
fi
[ -f "$R/hypr/local.lua" ] || { [ -n "$DRY" ] || cp "$R/hypr/local.example.lua" "$R/hypr/local.lua"; say "created hypr/local.lua: put this machine's monitors there"; }

echo "Links"
# Caelestia's own config, from upstream (Hyprland base config, foot, starship)
link .config/hypr                    "$UP/hypr"
link .config/fish                    "$UP/fish"
link .config/foot                    "$UP/foot"
link .config/starship.toml           "$UP/starship.toml"
# tsukiyo's hooks into Caelestia (it loads ~/.config/caelestia/*)
link .config/caelestia/tsukiyo          "$R"   # the repo root, for hypr-user.lua
link .config/caelestia/hypr-user.lua    "$R/hypr/hypr-user.lua"
link .config/caelestia/hypr-vars.lua    "$R/hypr/hypr-vars.lua"
link .config/caelestia/hypr-local.lua   "$R/hypr/local.lua"
link .config/caelestia/bin              "$R/bin"
link .config/caelestia/kitty.conf       "$R/kitty/caelestia.conf"
link .config/caelestia/user-config.fish "$R/fish/user-config.fish"
link .config/caelestia/shell.json       "$R/config/shell.json"
link .config/caelestia/cli.json         "$R/config/cli.json"
link .config/caelestia/tsukiyo.json     "$R/config/tsukiyo.json"   # tsukiyo's own shell options (services/TsukiyoConfig.qml)
# the shells: Caelestia (forked), Spotlight, the lock screen + login greeter
link .config/quickshell/caelestia   "$R/shell"
link .config/quickshell/spotlight   "$R/spotlight"
link .config/quickshell/lockscreen  "$R/login/lockscreen"
link .config/quickshell/greeter     "$R/login/greeter"
# app configs and themes
for d in btop cava environment.d fastfetch fetch ghostty gtk-3.0 gtk-4.0 kitty luciole nvim qt6ct skwd skwd-wall \
         spicetify xdg-desktop-portal xsettingsd yazi; do link ".config/$d" "$R/config/$d"; done
for d in matugen Kvantum brave-theme; do link ".config/$d" "$R/themes/$d"; done
# tools
for b in theme-mode tm wooting-sync termfx anime-picker finals-launch fleasion-launch palesp-launch we-unsubscribe; do
  link ".local/bin/$b" "$R/bin/$b"
done

[ -n "$ONLY_LINKS" ] && exit 0

echo "User services"
U=$HOME/.config/systemd/user
for f in "$R"/systemd/*.service "$R"/systemd/*.socket "$R"/systemd/*.timer "$R"/systemd/*.path "$R"/systemd/*.d/*.conf; do
  [ -e "$f" ] || continue
  rel=${f#"$R/systemd/"}
  if cmp -s "$f" "$U/$rel"; then continue; fi
  if [ -n "$DRY" ]; then say "install $rel"; continue; fi
  mkdir -p "$(dirname "$U/$rel")"
  [ -e "$U/$rel" ] && { mkdir -p "$BK/.config/systemd/user/$(dirname "$rel")"; cp -a "$U/$rel" "$BK/.config/systemd/user/$rel"; }
  cp "$f" "$U/$rel" && say "installed $rel"
done
[ -n "$DRY" ] || systemctl --user daemon-reload 2>/dev/null || true
# login screen follows Caelestia's wallpaper/scheme (runs login/greeter/sync.sh)
[ -n "$DRY" ] || systemctl --user is-enabled -q tsukiyo-greeter-sync.path 2>/dev/null || systemctl --user enable --now tsukiyo-greeter-sync.path 2>/dev/null && say "greeter auto-sync on" || true
# Workshop items deleted while Steam was closed get unsubscribed when it starts (bin/we-unsubscribe)
[ -n "$DRY" ] || systemctl --user is-enabled -q tsukiyo-we-unsubscribe.path 2>/dev/null || systemctl --user enable --now tsukiyo-we-unsubscribe.path 2>/dev/null && say "Workshop unsubscribe watcher on" || true
# Notifications belong to Caelestia's NotificationServer. mako ships a D-Bus activation file for
# org.freedesktop.Notifications, so any notify-send before the shell is up (login, wallfx) spawns mako
# and it keeps the name for the session. Masking its unit blocks that activation.
if [ -e /usr/lib/systemd/user/mako.service ] && [ "$(systemctl --user is-enabled mako.service 2>/dev/null)" != masked ]; then
  if [ -n "$DRY" ]; then say "would mask mako.service"; else
    systemctl --user mask mako.service >/dev/null 2>&1 && systemctl --user stop mako.service 2>/dev/null; say "masked mako (Caelestia handles notifications)"
  fi
fi

echo "Login screen"
if [ -w /var/lib/qs-greeter ]; then if [ -n "$DRY" ]; then say "would sync the greeter"; else "$R/login/greeter/sync.sh" && say "synced the greeter"; fi
else say "greeter not installed: pkexec env HOME=\$HOME bash $R/login/greeter/install.sh \$USER"; fi

echo "Upstream Quickshell"
if [ -n "$DRY" ]; then say "would run scripts/build-quickshell.sh"; else "$R/scripts/build-quickshell.sh" || true; fi

missing=()
for p in caelestia-shell caelestia-cli foot kitty fish starship direnv app2unit matugen; do pacman -Q "$p" >/dev/null 2>&1 || missing+=("$p"); done
[ ${#missing[@]} -eq 0 ] || { echo "Missing packages:"; say "paru -S --needed ${missing[*]}"; }
echo "Done. Log out and back in (or restart Hyprland) to pick everything up."
