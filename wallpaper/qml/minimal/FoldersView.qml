pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell.Io
import ".."
import "MinimalLogic.js" as L
import "SmartFolders.js" as SF

// A sidebar of collections and folders beside a scrolling grid (minimalUi.view "folders",
// after end-4's illogical-impulse folder sidebar). The sidebar doesn't filter anything
// itself: each entry sets the service's own filters (type, favourites, folder), so the
// grid simply shows `model` and currentIndex is a plain model index.
//
// Keyboard: focus is in the grid or in the sidebar (`inSidebar`). In the grid the arrows
// move like WallGrid; ← on the first column steps into the sidebar. There ↑↓ walk the
// entries and apply each one at once (the grid follows live); → / ↵ / Esc go back to the
// grid (handleKey takes ↵ and Esc so they don't apply / close the picker).
//
// Smart folders (minimalUi.smartFolders, Settings → Picker): franchises, characters and themes
// worked out from the tags by SmartFolders.js. Picking one sets the service's smartFolder /
// smartKeys, which stand in for the folder filter. scripts/tag-categories learns which Wallhaven
// tags are characters and franchises (cached in <cache>/tag-categories.json) in the background.
WallView {
  id: fv

  readonly property int columns: Math.max(2, Math.min(8, Math.round(opt("columns", 4))))
  readonly property int sideWidth: 240
  readonly property int gap: 18
  readonly property int pad: 16
  property real fade: 56
  implicitWidth: Math.min(availWidth, 1760)
  implicitHeight: Math.min(availHeight, 940)
  framed: true
  busy: grid.moving || scrollAnim.running

  property bool inSidebar: false
  property int sideIndex: 0
  navHint: inSidebar ? "↑↓ folder · → or ↵ back to the grid" : "←↑↓→ browse · ← at the edge: folders"

  // ── sidebar entries ──
  // kind: "col" (collection: type + favourites), "folder" (selectedFolder), "header"
  readonly property var _cols: [
    { kind: "col", id: "all",    label: "All",        icon: "\u{f02f9}", type: "",       fav: false },
    { kind: "col", id: "fav",    label: "Favourites", icon: "\u{f02d1}", type: "",       fav: true  },
    { kind: "col", id: "we",     label: "Scenes",     icon: "\u{f04d3}", type: "we",     fav: false },
    { kind: "col", id: "video",  label: "Videos",     icon: "\u{f0567}", type: "video",  fav: false },
    { kind: "col", id: "static", label: "Pictures",   icon: "\u{f02e9}", type: "static", fav: false }
  ]
  readonly property var entries: {
    const out = [{ kind: "header", label: "Library" }].concat(_cols)
    const f = service ? (service.availableFolders || []) : []
    if (f.length === 0) return out.concat(_smartEntries)
    out.push({ kind: "header", label: "Folders" })
    out.push({ kind: "folder", id: "",  label: "Main",        icon: "\u{f10b5}" })
    out.push({ kind: "folder", id: "*", label: "All folders", icon: "\u{f0253}" })
    for (let i = 0; i < f.length; i++)
      out.push({ kind: "folder", id: f[i], label: f[i], icon: "\u{f0256}" })
    return out.concat(_smartEntries)
  }

  // ── smart folders ──
  readonly property bool smartOn: Config.minimalUi.smartFolders
  property var smart: []                 // SF.build() output
  readonly property var _smartEntries: {
    if (!smartOn || smart.length === 0) return []
    const out = []
    const groups = [["franchise", "Franchises"], ["character", "Characters"], ["theme", "Themes"]]
    for (let g = 0; g < groups.length; g++) {
      const these = smart.filter(function(x) { return x.kind === groups[g][0] })
      if (these.length === 0) continue
      out.push({ kind: "header", label: groups[g][1] })
      for (let i = 0; i < these.length; i++)
        out.push({ kind: "smart", id: these[i].id, label: these[i].label, sub: these[i].sub, icon: these[i].icon })
    }
    return out
  }
  function _esc(t) { return String(t || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  function _smartById(id) {
    for (let i = 0; i < smart.length; i++) if (smart[i].id === id) return smart[i]
    return null
  }
  readonly property string catsPath: Config.cacheDir + "/tag-categories.json"
  property var cats: ({})
  property var _catsDone: ({})
  FileView {
    id: catsFile
    path: fv.smartOn ? fv.catsPath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        const d = JSON.parse(text() || "{}")
        fv.cats = d.tags || {}
        const done = {}
        for (const w of (d.done || [])) done[w] = true
        fv._catsDone = done
      } catch (e) { fv.cats = ({}) }
      smartSoon.restart()
    }
    onLoadFailed: { fv.cats = ({}); fv._catsDone = ({}); smartSoon.restart(); catsSoon.restart() }
  }
  // Wallhaven pictures whose tag categories we don't know yet -> scripts/tag-categories
  Process {
    id: catsProc
    property bool tried: false
    onExited: smartSoon.restart()
  }
  Timer { id: catsSoon; interval: 1500; onTriggered: fv._fetchCategories() }
  function _fetchCategories() {
    if (!smartOn || catsProc.running || catsProc.tried || !service || !service._wallpaperData) return
    const ids = []
    const data = service._wallpaperData
    for (let i = 0; i < data.length; i++) {
      const m = /(?:^|\/)wallhaven-([a-z0-9]+)\.[a-z0-9]+$/i.exec(data[i].name || "")
      if (m && !_catsDone[m[1]] && ids.indexOf(m[1]) < 0) ids.push(m[1])
    }
    if (ids.length === 0) return
    catsProc.tried = true                      // once per picker session; failures retry next time
    catsProc.command = [Config.installDir + "/scripts/tag-categories", catsPath].concat(ids)
    catsProc.running = true
  }
  Timer { id: smartSoon; interval: 250; onTriggered: fv._rebuildSmart() }
  function _rebuildSmart() {
    const s = service
    if (!smartOn || !s || !s._wallpaperData) { smart = []; return }
    const data = s._wallpaperData
    const items = []
    for (let i = 0; i < data.length; i++) {
      const it = data[i]
      if (it.weId && s.weWebIds && s.weWebIds[it.weId]) continue
      items.push({
        key: s.itemKey(it),
        tags: s.getWallpaperTags(it.name, it.weId, it.thumb) || [],
        text: (it.name || "") + " " + (it.weId ? (s.weSearchText[it.weId] || "") : "")
          + " " + (it.videoFile ? it.videoFile.substring(it.videoFile.lastIndexOf("/") + 1) : "")
      })
    }
    smart = SF.build(items, cats, 2)
    // the open smart folder follows the new membership (or closes if it's gone)
    if (s.smartFolder !== "") {
      const cur = _smartById(s.smartFolder)
      if (!cur) s.smartFolder = ""
      else if (Object.keys(cur.keys).sort().join("\n") !== Object.keys(s.smartKeys || {}).sort().join("\n")) s.smartKeys = cur.keys
    }
    _recount()
    catsSoon.restart()
  }
  onSmartOnChanged: {
    if (!smartOn && service && service.smartFolder !== "") service.smartFolder = ""
    smartSoon.restart()
  }
  Connections {
    target: fv.service
    function onTagsDbChanged() { smartSoon.restart() }
    function onWeSearchTextChanged() { smartSoon.restart() }
  }

  function isActive(e) {
    if (!e || !service) return false
    if (e.kind === "smart") return service.smartFolder === e.id
    if (e.kind === "folder") return service.smartFolder === "" && service.selectedFolder === e.id
    if (e.kind !== "col") return false
    if (e.fav) return service.favouriteFilterActive
    return !service.favouriteFilterActive && service.selectedTypeFilter === e.type
  }
  function applyEntry(e) {
    if (!e || !service) return
    if (e.kind === "smart") {
      const sf = _smartById(e.id)
      if (!sf) return
      service.smartKeys = sf.keys
      if (service.smartFolder !== e.id) service.smartFolder = e.id
    } else if (e.kind === "folder") {
      if (service.smartFolder !== "") {
        // leaving a smart folder: one refilter, straight into the folder
        if (service.selectedFolder !== e.id) service.selectedFolder = e.id
        service.smartFolder = ""
      } else if (service.selectedFolder !== e.id) service.selectedFolder = e.id
    } else if (e.kind === "col") {
      if (service.selectedTypeFilter !== e.type) service.selectedTypeFilter = e.type
      if (service.favouriteFilterActive !== e.fav) service.favouriteFilterActive = e.fav
    }
  }
  function _selectable(i) { return i >= 0 && i < entries.length && entries[i].kind !== "header" }
  // the active collection entry (where ← from the grid lands)
  function _activeEntry() {
    for (let i = 0; i < entries.length; i++) if (entries[i].kind === "col" && isActive(entries[i])) return i
    for (let j = 0; j < entries.length; j++) if (_selectable(j)) return j
    return 0
  }
  // the next selectable entry from i in direction d (stays put at the ends)
  function _step(i, d) {
    let j = i + d
    while (j >= 0 && j < entries.length && !_selectable(j)) j += d
    return _selectable(j) ? j : i
  }

  // ── counts (one pass over the library each time the model is rebuilt) ──
  // collections count within the open folder; folders count the open collection
  property var counts: ({})
  function _recount() {
    const s = service
    if (!s || !s._wallpaperData) { counts = ({}); return }
    const data = s._wallpaperData
    const folder = s.selectedFolder
    const wantType = s.selectedTypeFilter
    const wantFav = s.favouriteFilterActive
    const smartFolder = s.smartFolder || ""
    const c = { "col:all": 0, "col:fav": 0, "col:we": 0, "col:video": 0, "col:static": 0, "folder:*": 0 }
    const sm = smartOn ? smart : []
    for (let k = 0; k < sm.length; k++) c["smart:" + sm[k].id] = 0
    const inOpen = function(it, f) {
      if (smartFolder !== "") return !!(s.smartKeys && s.smartKeys[s.itemKey(it)])
      return folder === "*" || f === folder
    }
    for (let i = 0; i < data.length; i++) {
      const it = data[i]
      if (it.weId && s.weWebIds && s.weWebIds[it.weId]) continue
      const f = s._folderOf(it)
      const t = (it.type === "we" && it.videoFile) ? "video" : it.type
      const fav = s.isFavourite(it.name, it.weId)
      if (inOpen(it, f)) {
        c["col:all"]++
        if (fav) c["col:fav"]++
        if (c["col:" + t] !== undefined) c["col:" + t]++
      }
      if ((wantType === "" || t === wantType) && (!wantFav || fav)) {
        c["folder:*"]++
        c["folder:" + f] = (c["folder:" + f] || 0) + 1
        if (sm.length) {
          const key = s.itemKey(it)
          for (let k = 0; k < sm.length; k++) if (sm[k].keys[key]) c["smart:" + sm[k].id]++
        }
      }
    }
    counts = c
  }
  function countOf(e) {
    if (!e || e.kind === "header") return -1
    const n = counts[e.kind + ":" + e.id]
    return n === undefined ? (Object.keys(counts).length ? 0 : -1) : n
  }
  Connections {
    target: fv.service
    function onModelUpdated() {
      Qt.callLater(fv._recount)
      if (fv.smartOn && fv.smart.length === 0) smartSoon.restart()   // the library arrived
      // the scene re-picks the selection after a rebuild: keep it on screen
      Qt.callLater(function() { if (fv.currentIndex >= 0) fv.positionAt(Math.min(fv.currentIndex, fv.count - 1)) })
    }
  }
  Component.onCompleted: { _recount(); smartSoon.restart() }

  // ── keyboard ──
  property var _gridKey: null      // the card selected when we went into the sidebar
  function _keyOf(m) { return m ? { weId: m.weId || "", path: m.path || "" } : null }
  function enterSidebar() {
    _gridKey = _keyOf(currentItem)
    sideIndex = _activeEntry()
    inSidebar = true
    side.positionViewAtIndex(sideIndex, ListView.Contain)
  }
  function leaveSidebar() {
    inSidebar = false
    if (count === 0) { currentIndex = -1; return }
    let idx = 0
    const k = _gridKey
    if (k) {
      for (let i = 0; i < count; i++) {
        const m = model.get(i)
        if ((k.weId && m.weId === k.weId) || (!k.weId && k.path && m.path === k.path)) { idx = i; break }
      }
    }
    currentIndex = idx
    ensureVisible(idx)
  }

  function navigate(key) {
    keyboardNav = true
    if (inSidebar) {
      let n = sideIndex
      switch (key) {
      case "up": n = _step(sideIndex, -1); break
      case "down": n = _step(sideIndex, 1); break
      case "home": n = _step(-1, 1); break
      case "end": n = _step(entries.length, -1); break
      case "pageup": for (let i = 0; i < 5; i++) n = _step(n, -1); break
      case "pagedown": for (let i = 0; i < 5; i++) n = _step(n, 1); break
      case "right": leaveSidebar(); return true
      case "left": return true
      }
      if (n !== sideIndex || !isActive(entries[n])) {
        sideIndex = n
        applyEntry(entries[n])
      }
      // the first entry also brings its section header back into view
      side.positionViewAtIndex(sideIndex === _step(-1, 1) ? 0 : sideIndex, ListView.Contain)
      return true
    }
    if (key === "left" && (count === 0 || currentIndex < 0 || currentIndex % columns === 0)) {
      enterSidebar()
      return true
    }
    const g = L.gridNav(currentIndex, key, columns, count)
    if (g >= 0) { currentIndex = g; ensureVisible(g) }
    return true
  }

  function handleKey(e) {
    if (!inSidebar) return false
    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space || e.key === Qt.Key_Escape) {
      leaveSidebar()
      return true
    }
    return false
  }

  // Scroll just enough that the selected row sits clear of the faded edges, from the
  // running animation's target so held keys don't stutter (as WallGrid).
  function ensureVisible(idx) {
    if (idx < 0) return
    const row = Math.floor(idx / columns)
    const top = grid.originY + row * grid.cellHeight
    const bottom = top + grid.cellHeight
    const p = fade * 0.8
    const cur = scrollAnim.running ? scrollAnim.to : grid.contentY
    let target = cur
    if (top - p < cur) target = top - p
    else if (bottom + p > cur + grid.height) target = bottom + p - grid.height
    target = Math.max(grid._minY, Math.min(grid._maxY, target))
    wheelAnim.stop()
    if (target !== cur) { scrollAnim.to = target; scrollAnim.restart() }
  }
  function positionAt(idx) {
    if (idx < 0 || idx >= count) return
    scrollAnim.stop()
    grid.positionViewAtIndex(idx, GridView.Contain)
    grid.contentY = Math.max(grid._minY, Math.min(grid._maxY, grid.contentY))
  }
  onColumnsChanged: if (currentIndex >= 0) Qt.callLater(function() { fv.positionAt(fv.currentIndex) })

  // ── sidebar ──
  Rectangle {
    id: sideBg
    x: fv.pad
    y: fv.pad
    width: fv.sideWidth
    height: fv.height - 2 * fv.pad
    radius: fv.colors ? fv.colors.radiusThumb + 4 : 16
    color: fv.colors ? fv.colors.alpha(fv.colors.surfaceText, 0.04) : "#10ffffff"
    border.width: 1
    border.color: !fv.colors ? "#333"
      : fv.inSidebar ? fv.colors.alpha(fv.colors.primary, 0.35) : fv.colors.alpha(fv.colors.outline, 0.18)
    Behavior on border.color { ColorAnimation { duration: 160 } }

    ListView {
      id: side
      anchors.fill: parent
      anchors.margins: 8
      clip: true
      model: fv.entries
      boundsBehavior: Flickable.StopAtBounds
      keyNavigationEnabled: false
      interactive: contentHeight > height
      spacing: 2

      delegate: Item {
        id: row
        required property int index
        required property var modelData
        readonly property bool header: modelData.kind === "header"
        readonly property bool active: fv.isActive(modelData)
        readonly property bool focused: fv.inSidebar && fv.sideIndex === index
        readonly property int n: fv.countOf(modelData)
        width: side.width
        height: header ? (index === 0 ? 28 : 40) : 40

        SectionLabel {
          visible: row.header
          colors: fv.colors
          text: row.modelData.label
          anchors.left: parent.left; anchors.leftMargin: 12
          anchors.bottom: parent.bottom; anchors.bottomMargin: 8
        }

        Rectangle {
          visible: !row.header
          anchors.fill: parent
          radius: 10
          color: !fv.colors ? "transparent"
            : row.active ? fv.colors.alpha(fv.colors.primary, 0.16)
            : rowMouse.containsMouse ? fv.colors.alpha(fv.colors.surfaceText, 0.06) : "transparent"
          border.width: row.focused ? 2 : 0
          border.color: fv.colors ? fv.colors.primary : "white"
          Behavior on color { ColorAnimation { duration: 120 } }

          Text {
            id: icon
            anchors.left: parent.left; anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            horizontalAlignment: Text.AlignHCenter
            text: row.modelData.icon || ""
            font.family: fv.colors ? fv.colors.iconFont : "Symbols Nerd Font"
            font.pixelSize: 16
            color: !fv.colors ? "#ccc" : row.active ? fv.colors.primary : fv.colors.alpha(fv.colors.surfaceText, 0.7)
          }
          Text {
            anchors.left: icon.right; anchors.leftMargin: 10
            anchors.right: countText.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.sub && fv.colors
              ? fv._esc(row.modelData.label) + "<font color=\"" + fv.colors.alpha(fv.colors.surfaceText, 0.45) + "\">  " + fv._esc(row.modelData.sub) + "</font>"
              : row.modelData.label
            textFormat: row.modelData.sub ? Text.StyledText : Text.PlainText
            elide: Text.ElideRight
            font.family: fv.colors ? fv.colors.font : "monospace"
            font.pixelSize: 14
            font.weight: row.active ? Font.DemiBold : Font.Normal
            color: !fv.colors ? "#ddd" : row.active ? fv.colors.primary : fv.colors.surfaceText
          }
          Text {
            id: countText
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            visible: row.n >= 0
            text: row.n
            font.family: fv.colors ? fv.colors.font : "monospace"
            font.pixelSize: 12
            color: fv.colors ? fv.colors.alpha(fv.colors.surfaceText, row.active ? 0.75 : 0.45) : "#999"
          }
          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              fv.keyboardNav = false
              if (!fv.inSidebar) fv._gridKey = fv._keyOf(fv.currentItem)
              fv.sideIndex = row.index
              fv.applyEntry(row.modelData)
            }
          }
        }
      }
    }
  }

  // ── grid ──
  Item {
    id: content
    x: fv.pad + fv.sideWidth + fv.gap
    y: fv.pad
    width: fv.width - x - fv.pad
    height: fv.height - 2 * fv.pad
    clip: !fv.fx
    layer.enabled: fv.fx
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

    GridView {
      id: grid
      anchors.fill: parent
      model: fv.model
      cellWidth: Math.floor(width / fv.columns)
      cellHeight: Math.round((cellWidth - 14) * 9 / 16) + 14
      topMargin: fv.fade * 0.5
      bottomMargin: fv.fade * 0.5
      cacheBuffer: cellHeight * 3
      boundsBehavior: Flickable.StopAtBounds
      flickDeceleration: 3000
      maximumFlickVelocity: 12000
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: false
      clip: false

      NumberAnimation { id: scrollAnim; target: grid; property: "contentY"; duration: 220; easing.type: Easing.OutCubic }

      readonly property real _minY: originY - topMargin
      readonly property real _maxY: Math.max(_minY, contentHeight - height + bottomMargin + originY)
      property real _wheelTarget: 0
      NumberAnimation { id: wheelAnim; target: grid; property: "contentY"; duration: 160; easing.type: Easing.OutQuad }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(ev) {
          if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
            wheelAnim.stop()
            grid.contentY = Math.max(grid._minY, Math.min(grid._maxY, grid.contentY - ev.pixelDelta.y * 2.5))
            return
          }
          const dy = -ev.angleDelta.y / 120 * grid.cellHeight * 2
          const from = wheelAnim.running ? grid._wheelTarget : grid.contentY
          grid._wheelTarget = Math.max(grid._minY, Math.min(grid._maxY, from + dy))
          scrollAnim.stop()
          wheelAnim.stop()
          wheelAnim.to = grid._wheelTarget
          wheelAnim.start()
        }
      }

      delegate: Item {
        id: cell
        required property int index
        required property var model
        width: grid.cellWidth
        height: grid.cellHeight

        readonly property bool selected: fv.currentIndex === index
        readonly property bool isCurrent: fv.isApplied(model)

        Item {
          id: card
          anchors.fill: parent
          anchors.margins: 7
          opacity: fv.liftedIndex === cell.index ? 0 : 1
          scale: cell.selected && !fv.inSidebar ? 1.04 : 1.0
          Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          z: cell.selected ? 2 : 1

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: fv.colors ? fv.colors.radiusThumb : 12
            color: fv.colors ? fv.colors.alpha(fv.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
          }
          WallThumb {
            id: img
            anchors.fill: parent
            item: cell.model
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: fv.columns <= 3 ? 640 : 480
            visible: !fv.fx
            layer.enabled: fv.fx
          }
          Rectangle {
            id: imgMask
            anchors.fill: parent
            radius: frame.radius
            visible: false
            layer.enabled: true
          }
          MultiEffect {
            visible: fv.fx
            anchors.fill: parent
            source: img
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // selected = primary (dimmed while the sidebar has the keyboard), applied = tertiary
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: frame.radius + 3
            color: "transparent"
            border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
            border.color: !fv.colors ? "#9499b2"
              : cell.selected ? fv.colors.alpha(fv.colors.primary, fv.inSidebar ? 0.35 : 1)
              : fv.colors.alpha(fv.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            colors: fv.colors
            kind: fv.kindOf(cell.model)
            favourite: fv.isFavourite(cell.model)
            applied: cell.isCurrent
          }
        }

        MouseArea {
          id: cellMouse
          objectName: "card-" + cell.index
          anchors.fill: parent
          anchors.margins: 7
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          function hover(mx, my) {
            fv.hoverSelect(cellMouse, mx, my, cell.index)
            if (!fv.keyboardNav) fv.inSidebar = false     // the mouse really moved onto the grid
          }
          onContainsMouseChanged: if (containsMouse) hover(mouseX, mouseY)
          onPositionChanged: function(mouse) { hover(mouse.x, mouse.y) }
          onClicked: function(mouse) { fv.inSidebar = false; fv.click(cellMouse, mouse, cell.index) }
        }
      }
    }
  }

  // vertical alpha mask for the grid: transparent -> opaque over `fade` px at both ends
  Item {
    id: fadeMask
    anchors.fill: content
    layer.enabled: true
    visible: false
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: Math.min(0.45, fv.fade / Math.max(1, content.height)); color: "white" }
        GradientStop { position: Math.max(0.55, 1 - fv.fade / Math.max(1, content.height)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }
}
