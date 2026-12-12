-- tsukiyo's keybinds, loaded by hypr/hypr-user.lua:
--   dofile(<repo>/hypr/shared/binds-shared.lua)(opts)
-- Spotlight's guide (Ctrl+/) reads this file too, so every bind keeps a `-- ## <Group>` header above it and a
-- trailing `-- what it does` comment.
-- Each bind first drops whatever the profile bound to the same keys (hl.unbind), so a profile's own version of a key
-- never fires next to ours. Caelestia's displaced features get other keys in hypr/hypr-vars.lua.
--
-- opts (all optional):
--   scripts   folder of the hypr scripts (default: scripts/ next to this file)
--   terminal, browser, editor, files   commands
--   ws(n)     workspace for Super+n (yomichi: linked monitor pairs)
--   step(dir) Ctrl+Super+←/→ and Super+scroll: next (1) / previous (-1) workspace (yomichi: no wrap, edge bounce)
--   side      monitor for Super+B (the LG)
--   launcher  command for tap Super / Super+Space (default: Spotlight's spotlight.sh; Caelestia opens its own drawer)
--   clipboard command for Super+V (default: clipboard.sh, Spotlight's # prefix)
return function(o)
    o = o or {}
    local here = (debug.getinfo(1, "S").source or ""):match("^@(.*)/[^/]+$") or (os.getenv("HOME") .. "/.config/hypr")
    local scripts  = o.scripts  or (here .. "/scripts/")
    local terminal = o.terminal or "kitty"
    local browser  = o.browser  or "brave --password-store=kwallet6"
    local editor   = o.editor   or "zeditor"
    local files    = o.files    or "luciole"
    local ws       = o.ws       or function(n) return n end
    local step     = o.step     or function(dir) hl.dispatch(hl.dsp.focus({ workspace = dir > 0 and "m+1" or "m-1" })) end
    local SIDE     = o.side     or "DP-1"
    local launcher  = o.launcher
    local clipboard = o.clipboard or (scripts .. "clipboard.sh")
    local exec = hl.dsp.exec_cmd
    local locked, rep = { locked = true }, { repeating = true }
    local function bind(keys, action, flags) pcall(hl.unbind, keys); hl.bind(keys, action, flags) end

    -- ## Apps
    -- Spotlight: its keys come from Settings → Keybinds (spotlight-binds.lua next to this file, written by Spotlight)
    local sb = here .. "/spotlight-binds.lua"
    local f = io.open(sb, "r")
    if f then
        local text = f:read("*a"); f:close()
        for keys in text:gmatch('hl%.bind%("([^"]+)"') do pcall(hl.unbind, keys) end
    end
    if launcher then
        bind("SUPER + SUPER_L", exec(launcher), { release = true })   -- tap Super: the launcher
        bind("SUPER + Space",   exec(launcher))   -- launcher
    elseif not (f and pcall(dofile, sb)) then
        bind("SUPER + SUPER_L", exec(scripts .. "spotlight.sh"), { release = true })   -- tap Super: Spotlight (rofi if its daemon is down)
        bind("SUPER + Space",   exec(scripts .. "spotlight.sh"))   -- Spotlight
    end
    bind("SUPER + V", exec(clipboard))   -- clipboard history in Spotlight (fuzzel if its daemon is down)
    bind("SUPER + T", exec(terminal))   -- terminal (kitty)
    bind("SUPER + N", exec(terminal .. " nvim"))   -- Neovim (LazyVim)
    bind("SUPER + A", exec("pkill -x cava || kitty --class cava -e cava"))  -- music visualiser, toggle
    bind("SUPER + ALT + A", exec("kitty --class termfx -e termfx"))  -- terminal animations menu (~/.local/bin/termfx)
    bind("SUPER + W", exec(browser))   -- browser
    bind("SUPER + C", exec(editor))   -- editor
    bind("SUPER + E", exec(files))   -- files
    bind("CTRL + SHIFT + Escape", exec("kitty --class sysmon -e btop"))   -- system monitor (btop)
    bind("CTRL + ALT + V", exec("pwvucontrol"))   -- audio mixer (pwvucontrol)

    -- ## Windows
    bind("SUPER + Q", hl.dsp.window.close())   -- close window
    bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))   -- fullscreen
    bind("SUPER + ALT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))   -- maximise
    bind("SUPER + ALT + Space", hl.dsp.window.float())   -- float / tile
    bind("SUPER + P", hl.dsp.window.pin())   -- pin to every workspace
    bind("CTRL + SUPER + Backslash", hl.dsp.window.center())   -- centre window

    -- Super+B: float the focused window into the bottom half of the LG (eye level for videos).
    -- Press again on a window that's already there to tile it back.
    local function lg_bottom_rect()
        local m = hl.get_monitor(SIDE)
        if not m then return nil end
        local W, H = m.width, m.height
        if m.transform % 2 == 1 then W, H = H, W end   -- portrait: logical size is swapped
        local g = 8
        return m, m.x + g, m.y + math.floor(H / 2) + g / 2, W - 2 * g, math.floor(H / 2) - g - g / 2
    end
    function toggle_lg_bottom(w)   -- global so it can be tested via hyprctl repl
        w = w or hl.get_active_window()
        if not w then return end
        local m, x, y, cw, ch = lg_bottom_rect()
        if not m then return end
        local sel = "address:" .. w.address
        local at = w.at or {}
        if w.floating and math.abs((at[1] or at.x or 0) - x) < 4 and math.abs((at[2] or at.y or 0) - y) < 4 then
            hl.dispatch(hl.dsp.window.float({ action = "disable", window = sel }))
            return
        end
        if not (w.monitor and w.monitor.name == SIDE) and m.active_workspace then
            hl.dispatch(hl.dsp.window.move({ workspace = m.active_workspace.id, window = sel, follow = false }))
        end
        hl.dispatch(hl.dsp.window.float({ action = "enable", window = sel }))
        hl.dispatch(hl.dsp.window.resize({ x = cw, y = ch, window = sel }))
        hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = sel }))
    end
    bind("SUPER + B", function() toggle_lg_bottom() end)   -- float into the LG's bottom half (again: tile)
    bind("SUPER + J", hl.dsp.layout("togglesplit"))   -- flip the split
    for _, d in ipairs({ "left", "right", "up", "down" }) do
        bind("SUPER + " .. d, hl.dsp.focus({ direction = d }))   -- focus that way
        bind("SUPER + SHIFT + " .. d, hl.dsp.window.move({ direction = d }))   -- move window that way
    end
    bind("SUPER + Minus",         hl.dsp.window.resize({ x = -40, y = 0, relative = true }), rep)   -- narrower
    bind("SUPER + Equal",         hl.dsp.window.resize({ x = 40,  y = 0, relative = true }), rep)   -- wider
    bind("SUPER + SHIFT + Minus", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), rep)   -- shorter
    bind("SUPER + SHIFT + Equal", hl.dsp.window.resize({ x = 0, y = 40,  relative = true }), rep)   -- taller
    bind("SUPER + mouse:272", hl.dsp.window.drag(),   { mouse = true })   -- drag a window
    bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })   -- resize a window

    -- ## Workspaces
    -- Super+1-0 go to a workspace; in yomichi 1-5 switch both monitors (linked pairs), focus stays where it is.
    for i = 1, 10 do
        local k = i % 10
        bind("SUPER + " .. k,         function() hl.dispatch(hl.dsp.focus({ workspace = ws(i) })) end)   -- go to workspace (1-5: both monitors)
        bind("SUPER + ALT + " .. k,   function() hl.dispatch(hl.dsp.window.move({ workspace = ws(i) })) end)   -- move window to workspace
        bind("SUPER + SHIFT + " .. k, function() hl.dispatch(hl.dsp.window.move({ workspace = ws(i), follow = false })) end)   -- move window there, stay here
    end
    bind("SUPER + Page_Down",  hl.dsp.focus({ workspace = "m+1" }))   -- next workspace
    bind("SUPER + Page_Up",    hl.dsp.focus({ workspace = "m-1" }))   -- previous workspace
    bind("ALT + TAB", hl.dsp.global("caelestia:pagesNext"), rep)   -- page switcher: hold Alt, Tab steps, release goes there
    bind("SHIFT + ALT + TAB", hl.dsp.global("caelestia:pagesPrev"), rep)   -- page switcher: step back
    bind("ALT + ALT_L", hl.dsp.global("caelestia:pagesCommit"), { release = true, transparent = true })   -- page switcher: releasing Alt picks the page
    bind("SHIFT + ALT + ALT_L", hl.dsp.global("caelestia:pagesCommit"), { release = true, transparent = true })   -- page switcher: same, Shift still held
    bind("ALT + ALT_R", hl.dsp.global("caelestia:pagesCommit"), { release = true, transparent = true })   -- page switcher: releasing right Alt picks the page
    bind("SHIFT + ALT + ALT_R", hl.dsp.global("caelestia:pagesCommit"), { release = true, transparent = true })   -- page switcher: same, Shift still held
    bind("SUPER + TAB", hl.dsp.global("caelestia:pagesToggle"))   -- page switcher: stay open, drag windows between pages
    bind("CTRL + SUPER + Right", function() step(1) end)   -- next workspace (bounces at the end)
    bind("CTRL + SUPER + Left",  function() step(-1) end)   -- previous workspace (bounces at the end)
    bind("SUPER + mouse_down", function() step(1) end)   -- next workspace
    bind("SUPER + mouse_up",   function() step(-1) end)   -- previous workspace
    bind("SUPER + S",       hl.dsp.workspace.toggle_special("special"))   -- scratchpad
    bind("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:special" }))   -- move window to the scratchpad
    bind("SUPER + M",       hl.dsp.workspace.toggle_special("music"))   -- music workspace
    bind("SUPER + D",       hl.dsp.workspace.toggle_special("communication"))   -- chat workspace

    -- ## Screenshots
    bind("Print",             exec(scripts .. "screenshot.sh screen"), locked)   -- screenshot: screen
    bind("SUPER + SHIFT + S", exec(scripts .. "screenshot.sh region"))   -- screenshot: region
    bind("ALT + Print",       exec(scripts .. "screenshot.sh window"))   -- screenshot: focused window
    bind("SUPER + SHIFT + A", exec(scripts .. "screenshot.sh edit"))     -- screenshot: region -> Satty annotate
    bind("SUPER + SHIFT + P", exec(scripts .. "screenshot.sh screen"))   -- screenshot: whole monitor (keyboard has no Print key)
    bind("SUPER + SHIFT + O", exec(scripts .. "screenshot.sh window"))   -- screenshot: focused window
    bind("SUPER + SHIFT + C", exec("hyprpicker -a"))   -- colour picker

    -- ## Media
    bind("CTRL + SUPER + Space",  exec("playerctl play-pause"), locked)   -- play / pause
    bind("CTRL + SUPER + Equal",  exec("playerctl next"), locked)   -- next track
    bind("CTRL + SUPER + Minus",  exec("playerctl previous"), locked)   -- previous track
    bind("SUPER + SHIFT + M",     exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)   -- mute
    bind("XF86AudioPlay",  exec("playerctl play-pause"), locked)   -- play / pause
    bind("XF86AudioPause", exec("playerctl play-pause"), locked)   -- play / pause
    bind("XF86AudioNext",  exec("playerctl next"), locked)   -- next track
    bind("XF86AudioPrev",  exec("playerctl previous"), locked)   -- previous track
    bind("XF86AudioMute",  exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)   -- mute
    bind("XF86AudioMicMute", exec("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked)   -- mute the mic
    bind("XF86AudioRaiseVolume", exec("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })   -- volume up
    bind("XF86AudioLowerVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })   -- volume down
end
