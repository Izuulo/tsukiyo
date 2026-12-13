-- tsukiyo's additions to Caelestia's Hyprland config (Caelestia loads ~/.config/caelestia/hypr-user.lua last;
-- install.sh links it here).
local home = os.getenv("HOME")
-- The repo root, through the link install.sh makes (~/.config/caelestia/tsukiyo -> the checkout).
local root = home .. "/.config/caelestia/tsukiyo"
hl.env("TSUKIYO", root)

-- Caelestia's shell needs upstream Quickshell; bin/qs sends `qs -c caelestia` there and everything else to the
-- system qs (noctalia-qs). First on PATH for everything this Hyprland starts. Guarded: reloads re-run this file.
local qsbin = home .. "/.config/caelestia/bin"
local path = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
if not (":" .. path .. ":"):find(":" .. qsbin .. ":", 1, true) then hl.env("PATH", qsbin .. ":" .. path) end

-- This machine's monitors and other local lines (hypr/local.lua, gitignored; see local.example.lua)
pcall(dofile, home .. "/.config/caelestia/hypr-local.lua")

-- Caelestia's execs.lua starts gnome-keyring and polkit-gnome. Both outlive Hyprland, and gnome-keyring takes
-- org.freedesktop.secrets from KWallet: Electron apps then can't read their saved logins, in Caelestia and
-- after logout. Skip them and start KWallet's unlock and the KDE polkit agent instead.
local skip = { "^gnome%-keyring%-daemon", "polkit%-gnome%-authentication%-agent" }
local exec_cmd = hl.exec_cmd
hl.exec_cmd = function(cmd, ...)
    for _, pat in ipairs(skip) do
        if type(cmd) == "string" and cmd:find(pat) then return end
    end
    return exec_cmd(cmd, ...)
end

-- hypr/shared: the keybinds (binds-shared.lua) and the scripts they run. Spotlight reads TSUKIYO_HYPR to find its
-- spotlight-binds.lua and the binds for its guide (~/.config/hypr is Caelestia's own).
local yhypr = root .. "/hypr/shared"
hl.env("TSUKIYO_HYPR", yhypr)
hl.env("TSUKIYO_SPOTLIGHT", root .. "/spotlight")   -- Spotlight's folder: its engine and plugins are hosted by Caelestia's launcher

hl.on("hyprland.start", function()
    hl.exec_cmd("/usr/lib/pam_kwallet_init")      -- unlock KWallet with the login password
    hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
end)

-- tsukiyo's keys (hypr/shared/binds-shared.lua). They replace Caelestia's binds on the same keys;
-- Caelestia's own features on those keys moved to other keys in hypr-vars.lua.
-- ## Linked workspaces (as in yomichi)
-- Each monitor has its own five: the main screen 1-5, the side screen 6-10, pairs 1+6 ... 5+10. While linked
-- (default; Super+K toggles, a toast says which) switching either monitor switches the other to the pair, without
-- moving focus. Super+1-5 go to that pair on the focused monitor, Super+6-0 to the side screen's own ones.
-- Workspaces above 10 aren't linked. Monitors: TSUKIYO_MAIN / TSUKIYO_SIDE (env, e.g. from hypr-local.lua) or
-- DP-3 / DP-1. The shell reads the monitor of each workspace from these rules (Super+Tab's strip, the bar).
local MAIN = os.getenv("TSUKIYO_MAIN") or "DP-3"
local SIDE = os.getenv("TSUKIYO_SIDE") or "DP-1"
local LINK = 5
for i = 1, LINK do
    hl.workspace_rule({ workspace = tostring(i),        monitor = MAIN, persistent = true, default = (i == 1) })
    hl.workspace_rule({ workspace = tostring(i + LINK), monitor = SIDE, persistent = true, default = (i == 1) })
end
local function off_of(mon) return (mon == SIDE) and LINK or 0 end

-- Windows left on the other monitor's numbers (from before the link): keep them on the screen they're on, in
-- that screen's half of the pair (1-5 on the side screen -> 6-10, 6-10 on the main screen -> 1-5).
local function settle_windows()
    for _, w in ipairs(hl.get_windows() or {}) do
        local id = w.workspace and w.workspace.id
        local mon = w.workspace and w.workspace.monitor and w.workspace.monitor.name
        if type(id) ~= "number" or type(mon) ~= "string" then break end   -- not a real Hyprland (checks' fake hl)
        local to
        if id and id >= 1 and id <= LINK and mon == SIDE then to = id + LINK end
        if id and id > LINK and id <= 2 * LINK and mon == MAIN then to = id - LINK end
        if to then hl.dispatch(hl.dsp.window.move({ workspace = to, window = "address:" .. w.address, follow = false })) end
    end
end
settle_windows()

local UNLINKED_FLAG = home .. "/.cache/tsukiyo-workspaces-unlinked"
local function file_exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end
local linked, syncing = not file_exists(UNLINKED_FLAG), false

local function sync_linked(from_main)
    if syncing or not linked then return end
    local a, b, f = hl.get_monitor(MAIN), hl.get_monitor(SIDE), hl.get_active_monitor()
    if from_main == true then f = a end   -- relinking: the main screen leads
    if not (a and b and a.active_workspace and b.active_workspace) then return end
    local wa, wb = a.active_workspace.id, b.active_workspace.id
    syncing = true
    if f and f.name == SIDE then
        if wb and wb > LINK and wb <= 2 * LINK and wa ~= wb - LINK then a:set_workspace(wb - LINK) end
    else
        if wa and wa >= 1 and wa <= LINK and wb ~= wa + LINK then b:set_workspace(wa + LINK) end
    end
    syncing = false
end
hl.on("workspace.active", function() sync_linked() end)

local function toggle_link()
    linked = not linked
    if linked then os.remove(UNLINKED_FLAG) else local f = io.open(UNLINKED_FLAG, "w"); if f then f:close() end end
    if linked then sync_linked(true) end   -- snap the side screen to the main screen's pair right away
    -- no -i: the shell picks a Material link / link_off icon from the summary (Icons.qml notifIconRules)
    hl.exec_cmd(linked
        and "notify-send -a workspaces -r 4242 -t 1600 'Workspaces linked' 'Both monitors switch together'"
        or  "notify-send -a workspaces -r 4242 -t 1600 'Workspaces unlinked' 'Each monitor switches on its own'")
    hl.exec_cmd("qs -c caelestia ipc call workspaceLink refresh")   -- the bar's link icon and the quick toggle
end
toggle_workspace_link = toggle_link   -- global: hyprctl eval "toggle_workspace_link()"

-- Super+Tab's strip, a card dragged to another spot: page `from` moves to `to` (1-5) and the ones between shift
-- over, on both monitors while linked, else only on `mon`. Windows move; the numbers stay with their spot.
-- Global, for the shell: hyprctl eval "tsukiyo_pages_move(1, 3, 'DP-3')"
function tsukiyo_pages_move(from, to, mon)
    if from == to or from < 1 or to < 1 or from > LINK or to > LINK then return false end
    local function dest(k)
        if k == from then return to end
        if from < to and k > from and k <= to then return k - 1 end
        if to < from and k >= to and k < from then return k + 1 end
        return k
    end
    local offs = (linked or mon == nil) and { 0, LINK } or { off_of(mon) }
    local moves = {}
    for _, w in ipairs(hl.get_windows()) do
        local id = w.workspace and w.workspace.id
        for _, off in ipairs(offs) do
            if id and id > off and id <= off + LINK and dest(id - off) ~= id - off then
                moves[#moves + 1] = { w.address, off + dest(id - off) }
            end
        end
    end
    for _, m in ipairs(moves) do
        hl.dispatch(hl.dsp.window.move({ workspace = m[2], window = "address:" .. m[1], follow = false }))
    end
    syncing = true   -- whoever was looking at a moved page keeps looking at it
    for _, off in ipairs(offs) do
        local m = hl.get_monitor(off == 0 and MAIN or SIDE)
        local cur = m and m.active_workspace and m.active_workspace.id
        if cur and cur > off and cur <= off + LINK and dest(cur - off) ~= cur - off then m:set_workspace(off + dest(cur - off)) end
    end
    syncing = false
    return true
end

-- Super+1-5: that pair's workspace on the focused monitor; Super+6-0: the side screen's 6-10
local function pair_ws(n)
    local m = hl.get_active_monitor()
    return (n <= LINK and m and m.name == SIDE) and n + LINK or n
end
-- Ctrl+Super+Left/Right, Super+scroll: the next / previous of this monitor's five, empty ones included, no wrap
local function step_workspace(dir)
    local m = hl.get_active_monitor()
    local cur = m and m.active_workspace and m.active_workspace.id
    if not cur or cur < 1 then return end
    local off = off_of(m.name)
    local target = cur + dir
    if target > off and target <= off + LINK then hl.dispatch(hl.dsp.focus({ workspace = target })) end
end
-- Tap Super / Super+Space / Super+V open Caelestia's own launcher (Spotlight's search is hosted inside it), so no
-- separate Spotlight daemon runs here.
dofile(yhypr .. "/binds-shared.lua")({
    scripts = yhypr .. "/scripts/", step = step_workspace, ws = pair_ws, side = SIDE,
    launcher = "qs -c caelestia ipc call drawers toggle launcher",
    clipboard = "qs -c caelestia ipc call launcher open '#'",
})
pcall(hl.unbind, "SUPER + K"); hl.bind("SUPER + K", toggle_link)   -- link / unlink the two monitors' workspaces (toast says which)

-- wallfx's transition layer animates itself: Hyprland's layer slide-in/out moved the whole wallpaper (the "jump")
hl.layer_rule({ match = { namespace = "quickshell:wallfx" }, no_anim = true })
-- the same for the video player / scene renderer: a closing one slid out OVER the transition (a ghost of the old wallpaper)
hl.layer_rule({ match = { namespace = "skwd-paper.*" }, no_anim = true })
hl.layer_rule({ match = { namespace = "linux-wallpaperengine" }, no_anim = true })

-- ## Mouse
-- Cursor: flat acceleration (same speed at any hand speed), sensitivity 0 (-1..1; lower = slower).
hl.config({ input = { accel_profile = "flat", sensitivity = 0 } })

-- ## Music
-- Spotifast (class "spotifast") isn't in Caelestia's music_player tag, so send it to the Super+M workspace like Spotify.
hl.window_rule({ match = { class = "^([Ss]potify|spotifast)$" }, workspace = "special:music" })

-- ## Theme
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(home .. "/.local/bin/theme-mode toggle"))   -- monochrome <-> wallpaper-coloured theme (tm)

-- ## Wallpaper
hl.bind("ALT + X", hl.dsp.exec_cmd("qs -c caelestia ipc call launcher wallpaper"))   -- wallpaper strip (>wallpaper: pictures, videos, Engine scenes, Wallhaven, Workshop); again closes it
hl.bind("SUPER + ALT + X", hl.dsp.exec_cmd("skwd wall toggle"))   -- full-screen views (coverflow, depth, hand, walls ...; the strip's Views chip): frame, bar and windows step aside; c goes back to the strip

-- ## Desktops
-- kigae (~/.local/bin/kigae, github.com/Izuulo/kigae) swaps the whole desktop; tsukiyo is its base, every recovery lands here.
-- "Switching to ..." overlay right after a switch, until Caelestia's layers are up (does nothing otherwise).
hl.on("hyprland.start", function()
    hl.exec_cmd(home .. "/.local/bin/kigae splash in")
end)
hl.layer_rule({ match = { namespace = "kigae-switch" }, blur = true, animation = "fade" })   -- the overlay: glass over the wallpaper
hl.bind("SUPER + CTRL + ALT + Y", hl.dsp.exec_cmd(home .. "/.local/bin/kigae switch yomichi"))   -- switch to the yomichi desktop (kigae; Super+Ctrl+Alt+T there comes back)

-- ## Look
-- kitty draws its own see-through background, so Hyprland keeps it opaque and its text stays crisp.
hl.window_rule({ match = { class = "kitty" }, opacity = "1.0 override" })
-- Brave tabs with video or thumbnails stay fully solid; every other tab keeps Caelestia's windowOpacity glass. Opacity is per
-- window and Hyprland only sees the title (not the URL), so media sites are matched by name. Titles look like "(548) YouTube - Brave"
-- (home), "<video> - YouTube - Brave", "Reddit - The heart of the internet - Brave", "<post> / X - Brave". Add a site = add a
-- regex fragment to brave_media_sites. "override" is needed: without it the 1.0 is multiplied by the global windowOpacity rule.
local brave_media_sites = { "YouTube", "Twitch", "Netflix", "Crunchyroll", "Disney\\+", "Prime Video", "MyAnimeList(\\.net)?", "AniList",
                            "pixiv", "Pinterest", "Reddit", "Imgur[^-]*" }
local brave_media_title = "^(\\(\\d+\\) )?(.+ - )?(" .. table.concat(brave_media_sites, "|") .. ")( - .+)? - Brave$"
                          .. "|^.+ / X - Brave$"
hl.window_rule({ name = "brave-media-opaque", match = { class = "^(brave-browser)$", title = brave_media_title }, opacity = "1.0 override" })
hl.window_rule({ name = "pip-opaque", match = { title = "Picture(-| )in(-| )[Pp]icture" }, opacity = "1.0 override" })
-- Tankobon (anime/manga viewer) is all video and pages: no glass at all, or the wallpaper shows through the picture.
hl.window_rule({ name = "tankobon-opaque", match = { class = "^tankobon$" }, opacity = "1.0 override" })
-- wallfx renders a Wallpaper Engine scene to a still (`linux-wallpaperengine --window ... --screenshot`, wallpaper/wallfx/wallfx)
-- before the outline plays over it. The window it needs is a throwaway: invisible (it still renders, opacity 0), no focus, no animation.
-- "override" is needed here too, and "0.0 0.0" does not work .
hl.window_rule({ name = "wallfx-render", match = { initial_title = "^wallpaperengine$" }, float = true, opacity = "0.0 override", no_focus = true, no_anim = true })
hl.env("CAELESTIA_KITTY", home .. "/.config/caelestia/kitty.conf")   -- the main kitty.conf includes it: 0.65 glass
-- Colours follow the wallpaper: Caelestia's dynamic scheme, pastel (tonalspot), light or dark by the wallpaper (bin/caelestia-look-init;
-- the shell's smart scheme flips it to light on a light wallpaper; caelestia-tankobon-sync feeds the Tankobon app).
hl.on("hyprland.start", function()
    hl.exec_cmd(qsbin .. "/caelestia-look-init")
end)
