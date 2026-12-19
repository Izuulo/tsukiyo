.pragma library

// Pure helpers for the minimal picker UI. No QML/Quickshell dependencies so they
// can be unit-tested in tests/qs/shell.qml.

var DEFAULT_COLORS_FILE = "~/.config/quickshell/lockscreen/colors.json"
var ACCENTS = ["white", "matugen", "caelestia"]
var CAELESTIA_SCHEME_FILE = "~/.local/state/caelestia/scheme.json"

function _bool(v, def) { return typeof v === "boolean" ? v : def }

function _clampInt(v, lo, hi, def) {
  if (typeof v !== "number" || isNaN(v)) return def
  return Math.max(lo, Math.min(hi, Math.round(v)))
}

var DEFAULT_FONT = "Adwaita Sans"   // Inter-based UI sans (ships with GNOME / adwaita-fonts)

function _keys(v, dflt) {
  if (!Array.isArray(v)) return dflt
  return v.filter(function(k) { return typeof k === "string" && /^[A-Za-z0-9_ +]+$/.test(k) && k.trim() !== "" })
          .map(function(k) { return k.trim() })
}

// ── Views ────────────────────────────────────────────────────────────────────────────────
// Every picker layout is one entry here. To add a view: write a QML file that extends
// WallView (copy views/TEMPLATE.md's skeleton), then add an entry below. The view switcher,
// settings, Tab cycling, presets and the offscreen preview pick it up from this table alone.
//
//   id       saved as minimalUi.view
//   label    shown in the switcher / settings
//   file     the QML file (relative to qml/minimal/)
//   group    switcher section: "Strip", "Cards", "Walls", "Honeycomb"
//   desc     one line under the label in the switcher
//   options  fixed options this entry passes to the view (several entries can share one file)
//   params   tunable options the switcher shows for this view, saved in
//            minimalUi.viewOptions.<id>.<key>:
//              { key, label, type: "number"|"bool"|"choice", def, from, to, step, choices: [[value, label], ...] }
//   zoom     { key, dir }: the number param ctrl + wheel / ctrl +/- steps (dir -1: a bigger value
//            makes cards smaller, e.g. columns)
//   external true: not a QML view, the switcher hands off (only "caelestia": back to the shell's strip)
var VIEW_REGISTRY = [
  { id: "caelestia", label: "Caelestia", group: "Strip", external: true,
    desc: "The shell's wallpaper strip, with downloads and the Scene panel" },

  { id: "coverflow", label: "Coverflow", file: "CoverflowView.qml", group: "Strip",
    desc: "Slanted cards tucking in behind the centre one" },
  { id: "filmstrip", label: "Filmstrip", file: "FilmstripView.qml", group: "Strip",
    desc: "One row of cards, the selected one a little larger" },
  { id: "slices", label: "Slices", file: "SlicesView.qml", group: "Strip",
    desc: "Skewed slices, the selected one opens wide" },
  { id: "accordion", label: "Accordion", file: "AccordionView.qml", group: "Strip",
    desc: "An endless ring of cards that fold open around the selected one",
    params: [
      { key: "cards", label: "Cards on the ring", type: "number", def: 15, from: 7, to: 25, step: 2 },
      { key: "fold", label: "Fold", type: "number", def: 0.7, from: 0.2, to: 1, step: 0.05 }
    ] },
  { id: "cinema", label: "Cinema", file: "CinemaView.qml", group: "Strip", zoom: { key: "strip", dir: 1 },
    desc: "The selected wallpaper big, a filmstrip underneath",
    params: [{ key: "strip", label: "Strip size", type: "number", def: 110, from: 70, to: 180, step: 10 }] },
  { id: "river", label: "River", file: "RiverView.qml", group: "Strip", options: { flow: "horizontal" }, zoom: { key: "size", dir: 1 },
    desc: "A row of cards bobbing gently, the selected one swells",
    params: [{ key: "size", label: "Card size", type: "number", def: 240, from: 120, to: 420, step: 20 }] },
  { id: "riverv", label: "Vertical river", file: "RiverView.qml", group: "Strip", options: { flow: "vertical" }, zoom: { key: "size", dir: 1 },
    desc: "The river turned on its side: one column flowing down",
    params: [{ key: "size", label: "Card size", type: "number", def: 200, from: 120, to: 360, step: 20 }] },
  { id: "wave", label: "Wave", file: "RiverView.qml", group: "Strip", options: { flow: "wave" }, zoom: { key: "size", dir: 1 },
    desc: "Cards riding a slow travelling wave",
    params: [
      { key: "size", label: "Card size", type: "number", def: 220, from: 120, to: 380, step: 20 },
      { key: "amplitude", label: "Wave height", type: "number", def: 0.5, from: 0.1, to: 1, step: 0.05 }
    ] },
  { id: "sandy", label: "Sandy", file: "SandyView.qml", group: "Strip", zoom: { key: "slices", dir: -1 },
    desc: "Slices that crumble into sand as you move on",
    params: [
      { key: "slices", label: "Slices", type: "number", def: 9, from: 5, to: 15, step: 2 },
      { key: "grain", label: "Grain", type: "number", def: 1, from: 0.4, to: 2.5, step: 0.1 }
    ] },

  { id: "depth", label: "Depth", file: "DepthView.qml", group: "Cards",
    desc: "A stack of cards receding into the distance", zoom: { key: "cards", dir: -1 },
    params: [
      { key: "cards", label: "Cards in the stack", type: "number", def: 9, from: 3, to: 15, step: 1 },
      { key: "spread", label: "Spread", type: "number", def: 1, from: 0.4, to: 2, step: 0.1 }
    ] },
  { id: "hand", label: "Hand", file: "HandView.qml", group: "Cards",
    desc: "A fanned hand of cards; the selected one lifts out", zoom: { key: "cards", dir: -1 },
    params: [
      { key: "cards", label: "Cards in the hand", type: "number", def: 7, from: 3, to: 9, step: 1 },
      { key: "fan", label: "Fan angle", type: "number", def: 40, from: 10, to: 90, step: 5 }
    ] },
  { id: "collection", label: "Collection", file: "CollectionView.qml", group: "Cards",
    desc: "Tilted piles, one per group of wallpapers",
    params: [
      { key: "perPile", label: "Cards per pile", type: "number", def: 6, from: 3, to: 12, step: 1 },
      { key: "tilt", label: "Tilt", type: "number", def: 8, from: 0, to: 20, step: 1 },
      { key: "groupBy", label: "Piles by", type: "choice", def: "count",
        choices: [["count", "Count"], ["colour", "Colour"], ["type", "Type"]] }
    ] },
  { id: "spiral", label: "Spiral", file: "SpiralView.qml", group: "Cards", zoom: { key: "size", dir: 1 },
    desc: "A galaxy of cards winding in to the selected one",
    params: [
      { key: "size", label: "Centre card", type: "number", def: 360, from: 220, to: 520, step: 20 },
      { key: "turns", label: "Tightness", type: "number", def: 1, from: 0.5, to: 2, step: 0.1 }
    ] },

  { id: "grid", label: "Grid", file: "WallGrid.qml", group: "Walls",
    desc: "A plain scrolling grid" },
  { id: "brick", label: "Brick", file: "WallLayoutView.qml", group: "Walls", options: { layout: "brick" },
    desc: "Rows shifted by half a card, like a brick wall", zoom: { key: "rowHeight", dir: 1 },
    params: [{ key: "rowHeight", label: "Row height", type: "number", def: 170, from: 90, to: 320, step: 10 }] },
  { id: "masonry", label: "Masonry", file: "WallLayoutView.qml", group: "Walls", options: { layout: "masonry" },
    desc: "Columns of pictures at their own shape", zoom: { key: "columns", dir: -1 },
    params: [{ key: "columns", label: "Columns", type: "number", def: 5, from: 2, to: 9, step: 1 }] },
  { id: "justified", label: "Justified", file: "WallLayoutView.qml", group: "Walls", options: { layout: "justified" },
    desc: "Rows that fill the width, each picture at its own shape", zoom: { key: "rowHeight", dir: 1 },
    params: [{ key: "rowHeight", label: "Row height", type: "number", def: 170, from: 90, to: 320, step: 10 }] },
  { id: "cylinder", label: "Cylinder", file: "WallLayoutView.qml", group: "Walls", options: { layout: "cylinder" },
    desc: "The wall wrapped round a drum that turns as you browse", zoom: { key: "rows", dir: -1 },
    params: [
      { key: "rows", label: "Rows", type: "number", def: 3, from: 1, to: 5, step: 1 },
      { key: "curve", label: "Curve", type: "number", def: 1, from: 0.3, to: 1.6, step: 0.1 }
    ] },

  { id: "hex", label: "Hex", file: "HexView.qml", group: "Honeycomb",
    desc: "A honeycomb, flat or bent",
    params: [{ key: "curve", label: "Shape", type: "choice", def: "flat",
               choices: [["flat", "Flat"], ["bow", "Bow"], ["wave", "Wave"], ["s", "S"], ["cylinder", "Cylinder"]] }] },

  { id: "folders", label: "Folders", file: "FoldersView.qml", group: "Library", zoom: { key: "columns", dir: -1 },
    desc: "A sidebar of folders and collections beside a grid",
    params: [{ key: "columns", label: "Columns", type: "number", def: 4, from: 2, to: 8, step: 1 }] },
  { id: "shelves", label: "Shelves", file: "ShelvesView.qml", group: "Library", zoom: { key: "size", dir: 1 },
    desc: "One shelf per collection: recent, most used, favourites, scenes, colours",
    params: [{ key: "size", label: "Card size", type: "number", def: 170, from: 110, to: 280, step: 10 }] },
  { id: "timeline", label: "Timeline", file: "TimelineView.qml", group: "Library", zoom: { key: "size", dir: 1 },
    desc: "Your library by date added, month by month",
    params: [
      { key: "size", label: "Card size", type: "number", def: 150, from: 100, to: 260, step: 10 },
      { key: "bucket", label: "Group by", type: "choice", def: "month", choices: [["month", "Month"], ["year", "Year"]] }
    ] },
  { id: "spectrum", label: "Spectrum", file: "SpectrumView.qml", group: "Library", zoom: { key: "size", dir: 1 },
    desc: "A column per colour, red round to violet, then mono",
    params: [{ key: "size", label: "Card size", type: "number", def: 130, from: 90, to: 220, step: 10 }] }
]

// Ready-made combinations of a view and its options (skwd-wall v2's premades). The user's
// own presets (minimalUi.presets) are saved from the switcher in the same shape.
var PRESETS = [
  { label: "Classic slices", view: "slices", options: {} },
  { label: "Compact geometric", view: "hex", options: { curve: "flat" } },
  { label: "Honey wave", view: "hex", options: { curve: "wave" } },
  { label: "Gallery wall", view: "justified", options: { rowHeight: 200 } },
  { label: "Card hand fan", view: "hand", options: { cards: 7, fan: 50 } },
  { label: "Depth stack", view: "depth", options: { cards: 9, spread: 1 } },
  { label: "Drum", view: "cylinder", options: { rows: 3, curve: 1 } },
  { label: "Big screen", view: "cinema", options: { strip: 110 } },
  { label: "Rolling sea", view: "wave", options: { size: 220, amplitude: 0.8 } },
  { label: "Galaxy", view: "spiral", options: { size: 360, turns: 1.4 } }
]

var VIEW_GROUPS = ["Strip", "Cards", "Walls", "Honeycomb", "Library"]

function viewEntry(id) {
  for (var i = 0; i < VIEW_REGISTRY.length; i++) if (VIEW_REGISTRY[i].id === id) return VIEW_REGISTRY[i]
  return null
}
// views the picker itself can draw (no external hand-offs), in registry order
var VIEWS = VIEW_REGISTRY.filter(function(v) { return !v.external }).map(function(v) { return v.id })
var VIEW_LABELS = {}
for (var _vi = 0; _vi < VIEW_REGISTRY.length; _vi++) VIEW_LABELS[VIEW_REGISTRY[_vi].id] = VIEW_REGISTRY[_vi].label
function viewFile(view) {
  var e = viewEntry(view)
  return (e && e.file) ? e.file : "WallGrid.qml"
}
// The options a view gets: each param's default, then the entry's fixed options, then what
// the user saved (minimalUi.viewOptions.<id>), clamped to the param's range.
function viewOptions(id, saved) {
  var e = viewEntry(id)
  var out = {}
  if (!e) return out
  var ps = e.params || []
  for (var i = 0; i < ps.length; i++) out[ps[i].key] = ps[i].def
  var fixed = e.options || {}
  for (var k in fixed) out[k] = fixed[k]
  var s = (saved && typeof saved === "object") ? saved : {}
  for (var j = 0; j < ps.length; j++) {
    var p = ps[j], v = s[p.key]
    if (v === undefined) continue
    if (p.type === "number" && typeof v === "number" && !isNaN(v)) out[p.key] = Math.max(p.from, Math.min(p.to, v))
    else if (p.type === "bool" && typeof v === "boolean") out[p.key] = v
    else if (p.type === "choice" && p.choices.some(function(c) { return c[0] === v })) out[p.key] = v
  }
  return out
}
// Tab / shift Tab: the next view the picker draws, wrapping
function nextView(id, step) {
  var i = VIEWS.indexOf(id)
  if (i < 0) return VIEWS[0]
  return VIEWS[(i + (step || 1) + VIEWS.length) % VIEWS.length]
}
function _presets(v) {
  if (!Array.isArray(v)) return []
  return v.filter(function(p) { return p && typeof p.label === "string" && p.label.trim() !== "" && VIEWS.indexOf(p.view) >= 0 })
          .map(function(p) { return { label: p.label.trim(), view: p.view, options: (p.options && typeof p.options === "object") ? p.options : {} } })
}

function normalizeConfig(data) {
  var d = (data && typeof data === "object") ? data : {}
  var m = (d.minimalUi && typeof d.minimalUi === "object") ? d.minimalUi : {}
  var r = (m.rail && typeof m.rail === "object") ? m.rail : {}
  var g = (m.grid && typeof m.grid === "object") ? m.grid : {}
  return {
    selectorUi: d.selectorUi === "minimal" ? "minimal" : "classic",
    colorsFile: (typeof m.colorsFile === "string" && m.colorsFile) ? m.colorsFile : DEFAULT_COLORS_FILE,
    rail: {
      side: r.side === "right" ? "right" : "left",
      // slide off the edge; hovering that screen edge brings it back
      autoHide: _bool(r.autoHide, false),
      filter: _bool(r.filter, true),
      wallhaven: _bool(r.wallhaven, true),
      steam: _bool(r.steam, true),
      random: _bool(r.random, true),
      lightDark: _bool(r.lightDark, true),
      effects: _bool(r.effects, true),
      audio: _bool(r.audio, true),
      settings: true,         // always reachable, otherwise there is no way back
      views: true             // the view switcher (and the way back to the Caelestia strip)
    },
    // hide all windows while open (Hyprland: switch to empty workspaces; elsewhere: cover the screens)
    // the search / filter dock on the bottom edge hides until / or the cursor reaches the edge
    dockAutoHide: _bool(m.dockAutoHide, true),
    // applying a wallpaper sends a ripple out from the card you picked
    rippleApply: _bool(m.rippleApply, true),
    hideWindows: _bool(m.hideWindows, _bool(m.coverOtherMonitors, true)),
    previewOnSelect: _bool(m.previewOnSelect, true),
    // after applying, keep the windows hidden until the wallfx transition has played
    waitForTransition: _bool(m.waitForTransition, false),
    // "white": fixed neutral palette, translucent white highlights (default)
    // "matugen": follow the wallpaper's matugen palette (colorsFile)
    // "caelestia": follow the Caelestia shell's current scheme (what the Alt+X strip uses)
    accent: ACCENTS.indexOf(m.accent) >= 0 ? m.accent : "white",
    // the Folders view adds smart folders (characters, franchises, scenery) built from the tags
    smartFolders: _bool(m.smartFolders, true),
    // big cards load the full picture (or a full-size still of a video / scene) instead of the 640×360 thumbnail
    hiresPreviews: _bool(m.hiresPreviews, true),
    // Hyprland: while open, switch to a "skwd-wall" submap that only holds the picker's
    // toggle keys, so workspace and other compositor keybinds can't act behind it
    blockKeybinds: _bool(m.blockKeybinds, true),
    toggleKeys: _keys(m.toggleKeys, ["ALT + X", "SUPER + ALT + X"]),
    font: (typeof m.font === "string" && m.font.trim()) ? m.font.trim() : DEFAULT_FONT,
    view: VIEWS.indexOf(m.view) >= 0 ? m.view : "grid",
    // per-view options the switcher saves (see VIEW_REGISTRY params; viewOptions() merges and clamps)
    viewOptions: (m.viewOptions && typeof m.viewOptions === "object") ? m.viewOptions : {},
    presets: _presets(m.presets),
    grid: {
      columns: _clampInt(g.columns, 2, 10, 5),
      thumbHeight: _clampInt(g.thumbHeight, 80, 400, 180)
    }
  }
}

// matugen (snake_case Material keys) -> skwd Colors.qml property names.
var _COLOR_MAP = [
  ["primary", ["primary"]],
  ["primaryText", ["on_primary"]],
  ["primaryContainer", ["primary_container"]],
  ["primaryContainerText", ["on_primary_container"]],
  ["secondary", ["secondary"]],
  ["secondaryContainer", ["secondary_container"]],
  ["tertiary", ["tertiary"]],
  ["surface", ["surface"]],
  ["surfaceText", ["on_surface"]],
  ["surfaceVariant", ["surface_variant", "surface_container_high"]],
  ["surfaceVariantText", ["on_surface_variant"]],
  ["surfaceContainer", ["surface_container"]],
  ["surfaceContainerHigh", ["surface_container_high"]],
  ["outline", ["outline"]],
  ["error", ["error"]],
  ["background", ["background", "surface"]],
  ["backgroundText", ["on_background", "on_surface"]],
  ["shadow", ["shadow"]]
]

// Caelestia's scheme.json ({colours: {primary: "8aa9f9", onPrimary: ...}}, camelCase, no #)
// -> the same property names. Also takes the colours object itself.
var _CAELESTIA_MAP = [
  ["primary", "primary"], ["primaryText", "onPrimary"], ["primaryForeground", "onPrimary"],
  ["primaryContainer", "primaryContainer"], ["primaryContainerText", "onPrimaryContainer"],
  ["secondary", "secondary"], ["secondaryText", "onSecondary"],
  ["secondaryContainer", "secondaryContainer"], ["secondaryContainerText", "onSecondaryContainer"],
  ["tertiary", "tertiary"], ["tertiaryText", "onTertiary"],
  ["tertiaryContainer", "tertiaryContainer"], ["tertiaryContainerText", "onTertiaryContainer"],
  ["surface", "surface"], ["surfaceText", "onSurface"],
  ["surfaceVariant", "surfaceVariant"], ["surfaceVariantText", "onSurfaceVariant"],
  ["surfaceContainer", "surfaceContainer"], ["surfaceContainerHigh", "surfaceContainerHigh"],
  ["background", "background"], ["backgroundText", "onBackground"],
  ["error", "error"], ["errorText", "onError"],
  ["errorContainer", "errorContainer"], ["errorContainerText", "onErrorContainer"],
  ["outline", "outline"], ["shadow", "shadow"],
  ["inverseSurface", "inverseSurface"], ["inverseSurfaceText", "inverseOnSurface"],
  ["inversePrimary", "inversePrimary"]
]

function mapCaelestia(json) {
  var out = {}
  if (!json || typeof json !== "object") return out
  var c = (json.colours && typeof json.colours === "object") ? json.colours : json
  for (var i = 0; i < _CAELESTIA_MAP.length; i++) {
    var v = c[_CAELESTIA_MAP[i][1]]
    if (typeof v !== "string" || !/^#?[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(v)) continue
    out[_CAELESTIA_MAP[i][0]] = v.charAt(0) === "#" ? v : "#" + v
  }
  return out
}

function mapMatugen(json) {
  var out = {}
  if (!json || typeof json !== "object") return out
  for (var i = 0; i < _COLOR_MAP.length; i++) {
    var srcs = _COLOR_MAP[i][1]
    for (var j = 0; j < srcs.length; j++) {
      var v = json[srcs[j]]
      if (typeof v === "string" && v.length > 0) { out[_COLOR_MAP[i][0]] = v; break }
    }
  }
  return out
}

var PAGE_ROWS = 3

function gridNav(index, key, columns, count) {
  if (count <= 0) return -1
  var cols = Math.max(1, columns | 0)
  if (index < 0 || index >= count) return 0
  var n = index
  switch (key) {
  case "left": n = index - 1; break
  case "right": n = index + 1; break
  case "up": n = index - cols >= 0 ? index - cols : index; break
  case "down":
    // a partial last row below → its last card; already on the last row → stay
    n = index + cols < count ? index + cols
      : (Math.floor(index / cols) < Math.floor((count - 1) / cols) ? count - 1 : index)
    break
  case "home": n = 0; break
  case "end": n = count - 1; break
  case "pageup": n = index - cols * PAGE_ROWS; break
  case "pagedown": n = index + cols * PAGE_ROWS; break
  }
  return Math.max(0, Math.min(count - 1, n))
}

// One-row views (coverflow, filmstrip, slices): every arrow steps one card,
// page keys jump PAGE_STEP cards. Same contract as gridNav.
var PAGE_STEP = 5
function rowNav(index, key, count) {
  if (count <= 0) return -1
  if (index < 0 || index >= count) return 0
  var n = index
  switch (key) {
  case "left": case "up": n = index - 1; break
  case "right": case "down": n = index + 1; break
  case "home": n = 0; break
  case "end": n = count - 1; break
  case "pageup": n = index - PAGE_STEP; break
  case "pagedown": n = index + PAGE_STEP; break
  }
  return Math.max(0, Math.min(count - 1, n))
}

// Rail definition. kind: "panel" slides out beside the rail, "sheet" opens a centred
// card, "action" fires immediately.
var _RAIL = [
  { id: "views",     icon: "\u{f056c}", label: "Views",          kind: "sheet"  },
  { id: "filter",    icon: "\u{f0349}", label: "Library",        kind: "panel"  },
  { id: "wallhaven", icon: "\u{f01da}", label: "Wallhaven",      kind: "sheet"  },
  { id: "steam",     icon: "\u{f04d3}", label: "Steam Workshop", kind: "sheet"  },
  { id: "random",    icon: "\u{f049d}", label: "Random",         kind: "action" },
  { id: "lightDark", icon: "\u{f0594}", label: "Light / dark",   kind: "action" },
  { id: "effects",   icon: "\u{f0a0e}", label: "Effects",        kind: "sheet"  },
  { id: "audio",     icon: "\u{f057e}", label: "Audio",          kind: "panel"  }
]

function railItems(rail) {
  var r = rail || {}
  var out = []
  for (var i = 0; i < _RAIL.length; i++)
    if (r[_RAIL[i].id] !== false) out.push(_RAIL[i])
  out.push({ id: "spacer", icon: "", label: "", kind: "spacer" })
  out.push({ id: "settings", icon: "\u{f0493}", label: "Settings", kind: "sheet" })
  return out
}

// ctrl + wheel / ctrl +/-: the next value of the view's zoom param (VIEW_REGISTRY zoom), or
// null when the view has none or it is already at the end. dir +1 = bigger cards.
function zoomStep(id, saved, dir) {
  var e = viewEntry(id)
  if (!e || !e.zoom) return null
  var p = null
  for (var i = 0; i < (e.params || []).length; i++) if (e.params[i].key === e.zoom.key) p = e.params[i]
  if (!p || p.type !== "number") return null
  var cur = viewOptions(id, saved)[p.key]
  var st = p.step || 1
  var v = Math.max(p.from, Math.min(p.to, cur + dir * e.zoom.dir * st))
  v = Number(v.toFixed(4))
  return v === cur ? null : { key: p.key, value: v, label: p.label }
}
