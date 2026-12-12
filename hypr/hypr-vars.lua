-- Caelestia variable overrides (loaded by Caelestia's hyprland.lua from ~/.config/caelestia/hypr-vars.lua,
-- which install.sh links here). Apps, keys moved out of the way of tsukiyo's shared binds, and the look.
-- The wallpaper's colours (caelestia scheme: dynamic, tonalspot, dark), rewritten on every wallpaper change.
local scheme = require("scheme.current")

return {
    -- Look: see-through, blurred windows with a 2px border in the wallpaper's colour on the focused one
    windowBorderSize           = 2,
    activeWindowBorderColour   = "rgba(" .. scheme.primary .. "ff)",
    inactiveWindowBorderColour = "rgba(" .. scheme.onSurfaceVariant .. "11)",
    windowOpacity              = 0.92,     -- apps without their own glass; kitty does its own (hypr-user.lua)
    blurSize                   = 6,
    blurPasses                 = 2,

    terminal     = "kitty",
    browser      = "brave --password-store=kwallet6",
    editor       = "zeditor",
    fileExplorer = "luciole",
    cursorTheme  = "WhiteSur-cursors",

    -- The shared keybinds (hypr/shared/binds-shared.lua, loaded by hypr-user.lua) win on every key they
    -- use. Caelestia's features that lived on those keys move here instead of disappearing:
    kbLauncher           = "SUPER + SHIFT + Space",        -- was Super tap (now Spotlight)
    kbShowSidebar        = "SUPER + ALT + N",              -- was Super+N (now nvim)
    kbWindowCycleNext    = "SUPER + GRAVE",                -- was Alt+Tab (now the page switcher)
    kbWindowCyclePrev    = "SHIFT + SUPER + GRAVE",
    kbScreenshot         = "CTRL + Print",                 -- was Print (now hypr/shared/scripts/screenshot.sh)
    kbScreenshotFreeze   = "SUPER + CTRL + SHIFT + S",     -- was Super+Shift+S (now the shared region shot)
    kbClipboard          = "SUPER + CTRL + V",             -- was Super+V (now Spotlight's clipboard)
    kbShowPanels         = "SUPER + ALT + K",              -- was Super+K (now link / unlink the monitors' workspaces)
    kbSpecialWs          = "CTRL + SUPER + S",             -- toggle-and-launch versions; Super+S/M/D/Ctrl+Shift+Esc
    kbMusicWs            = "CTRL + SUPER + M",             --   are the plain toggles now
    kbCommunicationWs    = "CTRL + SUPER + D",
    kbSystemMonitorWs    = "CTRL + SUPER + Escape",
    -- Same job as the shared key, so no second key: media and mute go through playerctl/wpctl (no Caelestia OSD).
    kbMediaToggle        = "",
    kbMediaNext          = "",
    kbMediaPrev          = "",
    kbVolumeMute         = "",
    kbColorPicker        = "",
}
