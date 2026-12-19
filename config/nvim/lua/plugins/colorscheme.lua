-- Match kitty: Catppuccin Mocha (= kitty's fixed ANSI colours) with the background, text and accent
-- swapped for the matugen wallpaper palette in lua/matugen_colors.lua. Transparent so kitty's own
-- background (and its 0.92 opacity) shows through, exactly like the shell.
-- Old theme (0x96f, to match cmux): re-add the "0x96f-org/0x96f.nvim" spec (lazy = false,
-- priority = 1000, config = require("0x96f").setup()) and set colorscheme = "0x96f" to go back.
-- Dashboard accent = the fastfetch art's accent (~/.config/fastfetch/art/tint.sh uses the same rule):
-- the wallpaper's primary colour, or white when theme-mode is mono / the primary is grey.
local WHITE = "#ffffff"
local accent = WHITE
local function pick_accent(primary)
  local f = io.open(vim.fn.expand("~/.cache/hypr-theme-mode"))
  local mode = f and vim.trim(f:read("*a")) or ""
  if f then f:close() end
  if mode == "mono" or type(primary) ~= "string" then return WHITE end
  local r, g, b = tonumber(primary:sub(2, 3), 16) / 255, tonumber(primary:sub(4, 5), 16) / 255, tonumber(primary:sub(6, 7), 16) / 255
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local l, d = (mx + mn) / 2, mx - mn
  local sat = d == 0 and 0 or d / (1 - math.abs(2 * l - 1))
  return sat < 0.08 and WHITE or primary
end

-- The desktop colour scheme is Caelestia's: ~/.local/state/caelestia/scheme.json (rewritten whenever the
-- wallpaper/scheme changes). Its "colours" table already uses Catppuccin's names (base, mantle, surface0, text...).
-- lua/matugen_colors.lua (the old lean-Hyprland matugen pipeline) is only the fallback when that file is missing.
local SCHEME_DIR = vim.fn.expand("~/.local/state/caelestia")
local SCHEME = SCHEME_DIR .. "/scheme.json"
local KEYS = { "base", "mantle", "crust", "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2", "subtext0", "subtext1", "text" }

-- Noctalia desktop (yoake profile: kitty's CAELESTIA_KITTY points into ~/.config/noctalia): Caelestia's scheme.json
-- is stale there (it can still hold a light scheme from an earlier session), so follow Noctalia's palette instead,
-- which yoake renders (matugen colour names) to ~/.local/state/yoake/skwd-colors.json.
local NOCTALIA_DIR = vim.fn.expand("~/.local/state/yoake")
local NOCTALIA = NOCTALIA_DIR .. "/skwd-colors.json"

local function in_noctalia()
  return (os.getenv("CAELESTIA_KITTY") or ""):find("noctalia", 1, true) ~= nil
end

local function noctalia_palette()
  if not in_noctalia() then return nil end
  local f = io.open(NOCTALIA, "r")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  local ok, m = pcall(vim.json.decode, raw)
  if not ok or type(m) ~= "table" or not m.surface or not m.on_surface or not m.primary then return nil end
  return {
    base = m.surface, mantle = m.surface_container or m.surface, crust = m.surface,
    surface0 = m.surface_container_high or m.surface_variant, surface1 = m.surface_variant, surface2 = m.outline,
    overlay0 = m.outline, overlay1 = m.outline, overlay2 = m.on_surface_variant,
    subtext0 = m.on_surface_variant, subtext1 = m.on_surface_variant, text = m.on_surface,
    primary = m.primary,
  }
end

local function caelestia_palette()
  local n = noctalia_palette()
  if n then return n end
  local f = io.open(SCHEME, "r")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, raw)
  local col = ok and type(data) == "table" and data.colours
  if type(col) ~= "table" or not col.base or not col.primary then return nil end
  local c = {}
  for _, k in ipairs(KEYS) do
    if col[k] then c[k] = "#" .. col[k] end
  end
  c.primary = "#" .. col.primary
  return c
end

local function palette()
  local c = caelestia_palette()
  if c then
    accent = c.primary
    c.primary = nil
  else
    package.loaded["matugen_colors"] = nil
    local ok, m = pcall(require, "matugen_colors")
    c = ok and m or {}
    accent = pick_accent(c.blue)
  end
  -- Catppuccin's UI accents (blue = statusline, borders, functions, lavender = line number, rosewater = cursor,
  -- sapphire) take the theme accent, same as the dashboard icons. Syntax colours (mauve, peach, green, teal, ...)
  -- stay Catppuccin Mocha's own.
  for _, k in ipairs({ "blue", "lavender", "rosewater", "sapphire" }) do c[k] = accent end
  c.on_primary = nil
  return c
end

local function opts()
  return {
    flavour = "mocha",
    transparent_background = true,
    float = { transparent = false, solid = false },
    color_overrides = { mocha = palette() },
    custom_highlights = function(c)
      return {
        SnacksDashboardHeader = { fg = accent },
        SnacksDashboardIcon = { fg = accent },
        SnacksDashboardKey = { fg = c.subtext0 },
        SnacksDashboardDesc = { fg = c.text },
        SnacksDashboardFooter = { fg = c.overlay1, italic = true },
        SnacksDashboardSpecial = { fg = accent },
        CursorLine = { bg = c.surface0 },
        Visual = { bg = c.surface1 },
        NormalFloat = { bg = c.mantle },
        FloatBorder = { fg = c.blue, bg = c.mantle },
      }
    end,
  }
end

-- Caelestia profile: kitty only gets Caelestia's background/text colours from fish, which cats sequences.txt at
-- startup. nvim opened straight in kitty (Super+N = `kitty nvim`) skipped that, so kitty kept its dark matugen
-- background under a light scheme and the light theme's dark text sat on dark grey. Send the terminal's
-- foreground, background and cursor (OSC 10/11/12 only: fish resets the ANSI palette in mono mode) from here.
local function caelestia_term_colors()
  local k = os.getenv("CAELESTIA_KITTY")
  if not k or k == "" or k == "/dev/null" or #vim.api.nvim_list_uis() == 0 then return end
  if in_noctalia() then return end -- kitty renders Noctalia's colours itself; sequences.txt is Caelestia's (stale)
  local f = io.open(SCHEME_DIR .. "/sequences.txt", "r")
  if not f then return end
  local raw = f:read("*a")
  f:close()
  local out = {}
  for seq in raw:gmatch("\27%]1[012];[^\27\7]*\27\\") do out[#out + 1] = seq end
  if #out > 0 then pcall(vim.api.nvim_ui_send, table.concat(out)) end
end

-- called by the scheme.json watcher below, and by ~/.config/nvim/matugen-reload.sh (matugen post_hook)
function _G.MatugenReload()
  caelestia_term_colors()
  require("catppuccin").setup(opts())
  vim.cmd.colorscheme("catppuccin")
  return true
end

return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    lazy = false,
    priority = 1000,
    opts = opts,
    -- LazyVim can apply the colorscheme before this setup runs; re-apply so the overrides always win
    config = function(_, o)
      require("catppuccin").setup(o)
      vim.cmd.colorscheme("catppuccin")
      caelestia_term_colors()
      vim.api.nvim_create_autocmd("UIEnter", { callback = caelestia_term_colors })
      -- re-theme live when Caelestia rewrites scheme.json (watch the directory: the file is replaced, not edited)
      local timer = vim.uv.new_timer()
      local function watch(dir, file)
        local watcher = vim.uv.new_fs_event()
        if watcher then
          watcher:start(dir, {}, function(_, name)
            if name ~= file then return end
            timer:stop()
            timer:start(150, 0, vim.schedule_wrap(function() _G.MatugenReload() end))
          end)
        end
      end
      watch(in_noctalia() and NOCTALIA_DIR or SCHEME_DIR, in_noctalia() and "skwd-colors.json" or "scheme.json")
    end,
  },
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin" } },
}
