import QtQuick

// Base for the picker's layouts (minimalUi.view; the list is MinimalLogic.js VIEW_REGISTRY).
// MinimalScene loads one with a Loader and only talks to it through this interface:
//
//   in   options       this view's options (VIEW_REGISTRY entry options + params, merged with
//                      what the user saved); read them with opt("key", fallback)
//   in   host          the scene: colors, model, service, currentPath, currentWeId, cfg,
//                      viewAvailWidth / viewAvailHeight (room the view may use)
//   r/w  currentIndex  the selected card (-1 = none); the view draws it, the scene reads it
//   out  currentItem, count
//   out  implicitWidth / implicitHeight   the size the view wants, within the available room
//   out  framed        true: draw on the frosted card; false: float over the backdrop
//   out  navHint       short key hint for the hint line ("←→ browse")
//   fn   positionAt(i) jump (no animation) so card i is in view
//   fn   navigate(key) key: left right up down home end pageup pagedown;
//                      move currentIndex, scroll it into view, return true if handled
//   sig  activated(item, pickMonitors), contextRequested(item, x, y)  (x, y in view coords)
//   out  contextIndex / contextRect, cardShape, cardRadius, cardSlant   (what CardFlip lifts out)
//   in   liftedIndex   (host.liftedIndex) the card CardFlip has lifted out: draw it hidden
//   fn   handleKey(e)  optional: the scene offers every key event here first (before its own
//                      keys: Enter applies, Tab cycles views ...); return true to take it.
//                      For views with a second place to be, e.g. a sidebar
//
// Each view declares positionAt and navigate itself.
Item {
  id: wv

  property var host
  property var options: ({})
  function opt(key, def) { return (options && options[key] !== undefined) ? options[key] : def }
  readonly property var colors: host ? host.colors : null
  readonly property var model: host ? host.model : null
  readonly property var service: host ? host.service : null
  readonly property var cfg: host ? host.cfg : null
  readonly property string currentPath: host ? host.currentPath : ""
  readonly property string currentWeId: host ? host.currentWeId : ""
  readonly property real availWidth: host ? host.viewAvailWidth : 800
  readonly property real availHeight: host ? host.viewAvailHeight : 600

  property int currentIndex: -1
  readonly property var currentItem: (currentIndex >= 0 && model && currentIndex < model.count)
    ? model.get(currentIndex) : null
  readonly property int count: model ? model.count : 0
  property bool framed: true
  property string navHint: "←→ browse"

  // shader masks need a GPU scene graph; the software renderer (offscreen preview) gets plain images
  readonly property bool fx: GraphicsInfo.api !== GraphicsInfo.Software

  function handleKey(e) { return false }

  signal activated(var item, bool pickMonitors)
  signal contextRequested(var item, real x, real y)

  // Right click turns the card over (CardFlip). click() records which card and where it is
  // (view coords) before contextRequested; while it is lifted out, the view hides it.
  property int contextIndex: -1
  property rect contextRect: Qt.rect(0, 0, 0, 0)
  property string cardShape: "rect"          // "rect" | "hex" | "slant"
  // slant: the card is a "/" parallelogram inside the rect cardRect() returns; the top
  // edge starts cardSlant * height in from the left, the bottom edge ends as far from the right
  property real cardSlant: 0
  property real cardRadius: colors ? colors.radiusThumb : 12
  readonly property int liftedIndex: host && host.liftedIndex !== undefined ? host.liftedIndex : -1

  function isApplied(m) {
    if (!m) return false
    return (!!m.weId && m.weId === currentWeId) || (!!m.path && m.path === currentPath)
  }
  function kindOf(m) {
    if (!m) return ""
    return m.type === "we" ? "WE" : (m.type === "video" || m.videoFile) ? "VID" : ""
  }
  function isFavourite(m) {
    return !!m && !!service && !!service.favouritesDb && service.isFavourite(m.name, m.weId)
  }

  // Keyboard moved the selection: while true, hover only re-selects after the mouse
  // really moves (the view scrolling under a still cursor must not steal the selection).
  // `busy` (the view is scrolling/flicking) also blocks hover-select.
  property bool keyboardNav: false
  property bool busy: false
  property real _mx: -1
  property real _my: -1
  function hoverSelect(area, mx, my, idx) {
    const p = area.mapToItem(wv, mx, my)
    const moved = Math.abs(p.x - _mx) + Math.abs(p.y - _my) > 3
    _mx = p.x; _my = p.y
    if (keyboardNav && !moved) return
    keyboardNav = false
    if (currentIndex !== idx && !busy) currentIndex = idx
  }
  // Where card idx is, in our coordinates (null when its delegate isn't built). Views tag
  // the card's MouseArea with objectName "card-<idx>": the same item click() measures.
  function cardRect(idx) {
    const name = "card-" + idx
    const find = function(it) {
      if (it.objectName === name) return it
      const kids = it.children
      for (let i = 0; i < kids.length; i++) {
        const r = find(kids[i])
        if (r) return r
      }
      return null
    }
    const a = find(wv)
    return a ? a.mapToItem(wv, 0, 0, a.width, a.height) : null
  }
  // Left click applies (ctrl = pick monitors), right click turns the card over.
  function click(area, mouse, idx) {
    keyboardNav = false
    currentIndex = idx
    const it = model.get(idx)
    if (mouse.button === Qt.RightButton) {
      const p = area.mapToItem(wv, mouse.x, mouse.y)
      contextIndex = idx
      contextRect = area.mapToItem(wv, 0, 0, area.width, area.height)
      contextRequested(it, p.x, p.y)
    } else {
      activated(it, !!(mouse.modifiers & Qt.ControlModifier))
    }
  }

  // Empty state
  Text {
    anchors.centerIn: parent
    visible: wv.count === 0
    z: 10
    text: "No wallpapers match"
    font.family: wv.colors ? wv.colors.font : "monospace"
    font.pixelSize: 14
    color: wv.colors ? wv.colors.alpha(wv.colors.surfaceText, 0.6) : "#999"
  }
}
