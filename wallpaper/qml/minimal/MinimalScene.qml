pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import ".."
import "../services"
import "../wallpaper"
import "MinimalLogic.js" as L

// The whole minimal picker for one screen: backdrop, icon rail, slide-out panels,
// the wallpaper view (grid / coverflow / filmstrip / slices / hex), sheets for the big
// tools and the card flip (right click).
// MinimalSelector owns the window and services; this item owns the interaction.
FocusScope {
  id: scene

  property var colors
  property var service
  property var whService
  property var swService
  property var cfg: Config.minimalUi
  property bool coverMode: false          // no compositor help: paint the wallpaper over the windows
  property bool externalBackdrop: false   // the selector draws the preview on its own layer (under bars)
  property bool previewMode: false        // offscreen preview: never apply anything
  signal closeRequested()

  // what's open: "" | "filter" | "audio" | "settings"
  property string panel: ""
  // "" | "views" | "wallhaven" | "steam" | "effects" | "advanced"
  property string sheet: ""
  property var previewItem: null
  // p: the selected wallpaper full screen, the picker hidden, slowly panning (Ken Burns)
  property bool peek: false
  readonly property var backdropItem: (cfg.previewOnSelect && previewItem) ? previewItem
    : (currentPath ? { type: currentType, path: currentPath, thumb: "" } : null)
  property string toastText: ""
  // a sheet (download menus, effects, settings) or the monitor picker owns all input
  readonly property bool modal: sheet !== "" || picker.visible || flip.open
  // the card CardFlip has lifted out of the view (the view hides it)
  readonly property int liftedIndex: flip.liftIndex
  // the flip's scrim, and a way to turn it back, for windows outside this one (bar strip)
  readonly property real flipScrim: flip.scrim
  function closeFlip() { flip.hide() }
  // overlay mode: only paint a backdrop while previewing something other than the current wallpaper
  readonly property bool previewDiffers: !!(cfg.previewOnSelect && previewItem
    && (previewItem.path !== currentPath || (previewItem.weId || "") !== (currentWeId || "")))

  readonly property bool railRight: cfg.rail.side === "right"
  readonly property var model: service ? service.filteredModel : null

  // ── current wallpaper (for the ring + backdrop fallback) ──
  property string currentPath: ""
  property string currentType: ""
  FileView {
    path: Config.cacheDir + "/last-wallpaper.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try {
        var j = JSON.parse(text())
        scene.currentPath = j.path || ""
        scene.currentType = j.type || ""
      } catch (e) {}
    }
  }
  readonly property string currentWeId: currentType === "we" ? currentPath.replace(/\/+$/, "").split("/").pop() : ""

  function plain(it) {
    if (!it) return null
    return { name: it.name, type: it.type, thumb: it.thumb, path: it.path, weId: it.weId, videoFile: it.videoFile }
  }

  function toast(msg) { toastText = msg; toastTimer.restart() }

  // ── apply ──
  function applyItem(it, pickMonitors, source) {
    if (!it) return
    // every apply asks for the picker's log: what, from where, with which sheet open
    console.log("[APPLY] " + (source || "?") + " -> " + (it.name || it.weId) + " (" + it.type + ") sheet='" + sheet
      + "' panel='" + panel + "' modal=" + modal + " view.current=" + (view ? view.currentIndex : -1))
    if (previewMode) { toast("Preview mode: would apply " + it.name); return }
    // Enter / Space on the wallpaper that is already on screen would only replay its
    // transition: just close
    if (source === "key" && !pickMonitors && isCurrentItem(it)) { closeRequested(); return }
    if (pickMonitors || Config.wallpaperPerMonitor) { picker.open(it); return }
    doApply(it, null, null, null)
  }
  function isCurrentItem(it) {
    return !!it && ((!!it.weId && it.weId === currentWeId) || (!!it.path && it.path === currentPath))
  }
  function openMonitorSheet(it) { if (it) picker.open(it) }   // used by the preview harness
  // a double click / key repeat would start a second transition over the first one
  property double _lastApplyMs: 0
  function doApply(it, outputs, audioMap, volumeMap) {
    var now = Date.now()
    if (now - _lastApplyMs < 1500) { console.log("[APPLY] ignored: another apply started " + (now - _lastApplyMs) + " ms ago"); return }
    _lastApplyMs = now
    if (cfg.rippleApply !== false) rippleFromSelection()
    if (it.type === "we") service.applyWE(it.weId, outputs, audioMap, volumeMap, it.thumb || "")
    else if (it.type === "video") service.applyVideo(it.path, outputs, audioMap, volumeMap)
    else service.applyStatic(it.path, outputs)
  }

  // ── rail actions ──
  function trigger(id) {
    if (id === "filter" || id === "audio" || id === "settings") {
      sheet = ""
      panel = (panel === id) ? "" : id
      return
    }
    if (id === "wallhaven" || id === "steam" || id === "effects" || id === "views") {
      panel = ""
      sheet = (sheet === id) ? "" : id
      return
    }
    if (id === "random") return toggleRandom()
    if (id === "lightDark") return toggleLightDark()
  }

  function toggleRandom() {
    if (previewMode) { toast("Preview mode: random disabled"); return }
    if (DaemonClient.randomRunning) { DaemonClient.randomStop(); toast("Random rotation stopped"); return }
    var types = []
    if (Config.randomIncludeStatic) types.push("static")
    if (Config.randomIncludeVideo) types.push("video")
    if (Config.randomIncludeWE) types.push("we")
    if (types.length === 0) { toast("Pick at least one random source in settings"); return }
    DaemonClient.randomStart(Config.randomInterval, { types: types, favouritesOnly: Config.randomIncludeFavourites })
    toast("Random wallpaper every " + Config.randomInterval + "s")
  }

  function toggleLightDark() {
    var mode = Config.matugenMode === "light" ? "dark" : "light"
    if (previewMode) { toast("Preview mode: would switch to " + mode); return }
    Config.saveKey("matugen.mode", mode)
    DaemonClient.retheme(Config.matugenScheme, mode, Config.matugenColorIndex)
    toast(mode === "light" ? "Light theme" : "Dark theme")
  }

  // ── turn a card over (right click, or i for the selected one) ──
  function cardData(idx) {
    if (!model || idx < 0 || idx >= model.count) return null
    var it = model.get(idx)
    var d = plain(it)
    d.mtime = it.mtime || 0
    d.applyCount = it.applyCount || 0
    return d
  }
  function flipCard(idx, r) {
    var d = cardData(idx)
    if (!d || !view) return
    var p = view.mapToItem(scene, r.x, r.y, r.width, r.height)
    flip.show(d, idx, p, view.cardShape, view.cardRadius, view.cardSlant)
  }
  // keyboard: lifts the selected card out of its slot (scrolled into view first when it
  // has no delegate yet)
  function flipCurrent() {
    if (!view || view.currentIndex < 0) return
    let r = view.cardRect(view.currentIndex)
    if (!r) {
      view.positionAt(view.currentIndex)
      r = view.cardRect(view.currentIndex)
    }
    if (!r) {
      const w = Math.min(320, viewLoader.width / 3)
      const h = view.cardShape === "hex" ? w * 1.06 : w * 9 / 16
      r = Qt.rect((viewLoader.width - w) / 2, (viewLoader.height - h) / 2, w, h)
    }
    flipCard(view.currentIndex, r)
  }
  function cardAction(what, it) {
    if (what === "focus") { scene.forceActiveFocus(); return }
    if (what === "toast") { toast(it.text); return }
    if (!it) return
    if (what === "favourite") { service.toggleFavourite(it.name, it.weId); return }
    if (what === "upscale-check") { upscaler.check(it.path); return }
    // widen / upscale run for a while in the background (the bar shows their progress, a notification says when
    // they're done): close the picker, which hides every window behind empty workspaces and takes the keys
    if (what === "close") { flip.hide(); closeRequested(); return }
    if (what === "upscale") { flip.hide(); upscaler.runDetached(it); closeRequested(); return }
    flip.hide()
    scene.forceActiveFocus()
    if (what === "apply") applyItem(it, false, "card-flip")
    else if (what === "monitors") applyItem(it, true, "card-flip-monitors")
    else if (what === "effects") { previewItem = it; panel = ""; sheet = "effects" }
    else if (what === "steam") service.openSteamPage(it.weId)
    else if (what === "folder") openFolder(it)
    else if (what === "delete") deleteItem(it)
    else if (what === "front" || what === "back") moveItem(it, what)
  }

  // ── custom order (sort "custom", see wallpaper/CustomOrder.qml): shift ←/→ moves the selected
  //    wallpaper past its neighbour, shift Home/End and the card's buttons to the front / back ──
  function moveItem(it, how) {
    if (!it || !view || !model) return
    if (service.sortMode !== "custom") {
      toast("Sort by Custom (in the bar below) to arrange the wallpapers")
      peekDock(2400)
      return
    }
    var co = service.customOrder, key = co.keyOf(it), i = -1
    for (var n = 0; n < model.count; n++) if (co.keyOf(model.get(n)) === key) { i = n; break }
    if (i < 0) return
    var anchor = "", after = how === "back" || how === "right"
    if (how === "left" || how === "right") {
      var j = how === "left" ? i - 1 : i + 1
      if (j < 0 || j >= model.count) return
      anchor = co.keyOf(model.get(j))
    }
    // the list is rebuilt at once; onModelUpdated keeps previewItem selected
    previewTimer.stop()
    previewItem = plain(model.get(i))
    if (service.moveCustom(key, anchor, after) && view.currentIndex >= 0) {
      _keepIndex = view.currentIndex
      view.positionAt(view.currentIndex)
    }
  }
  function moveSelected(how) { if (view && view.currentIndex >= 0) moveItem(plain(view.currentItem), how) }

  // ── upscale a picture in place (the card's back; scripts/upscale) ──
  Upscaler {
    id: upscaler
    previewMode: scene.previewMode
    onToast: function(text) { scene.toast(text) }
  }

  // ── views (MinimalLogic.js VIEW_REGISTRY) ──
  function pickView(id) {
    sheet = ""
    scene.forceActiveFocus()
    if (id === "caelestia") { backToCaelestia(); return }
    if (L.VIEWS.indexOf(id) < 0) return
    if (id !== cfg.view) Config.saveKey("minimalUi.view", id)
  }
  // ctrl + wheel / ctrl +/-: bigger or smaller cards (the view's zoom param; grid: columns)
  function zoomView(dir) {
    const id = cfg.view
    if (id === "grid") {
      const c = Math.max(2, Math.min(10, cfg.grid.columns - dir))
      if (c !== cfg.grid.columns) { Config.saveKey("minimalUi.grid.columns", c); toast(c + " columns") }
      return
    }
    const z = L.zoomStep(id, (cfg.viewOptions || {})[id], dir)
    if (!z) { toast(L.viewEntry(id) && L.viewEntry(id).zoom ? (dir > 0 ? "Biggest" : "Smallest") : "This view has no size to change"); return }
    const all = JSON.parse(JSON.stringify(cfg.viewOptions || {}))
    const mine = all[id] || {}
    mine[z.key] = z.value
    all[id] = mine
    Config.saveKey("minimalUi.viewOptions", all)
    toast(z.label + " " + z.value)
  }
  // ? : every key, in one card
  property bool help: false
  function cycleView(step) {
    const id = L.nextView(cfg.view, step)
    Config.saveKey("minimalUi.view", id)
    toast(L.VIEW_LABELS[id])
  }
  // Close, then open the Caelestia shell's wallpaper strip once our window is gone: the shell
  // brings its frame back when the picker's layer closes and drops any drawer opened before.
  function backToCaelestia() {
    if (previewMode) { toast("Preview mode: would open the Caelestia strip"); return }
    Quickshell.execDetached(["sh", "-c",
      'for i in $(seq 40); do hyprctl layers -j 2>/dev/null | grep -q \'"namespace": *"skwd-wall-minimal"\' || break; sleep 0.1; done; '
      + 'sleep 0.15; qs -c caelestia ipc call launcher wallpaper'])
    closeRequested()
  }

  function closeTop() {
    if (help) { help = false; return true }
    if (peek) { peek = false; return true }
    if (picker.visible) { picker._cancel(); return true }
    if (flip.open) { flip.hide(); scene.forceActiveFocus(); return true }
    if (sheet !== "") { sheet = ""; scene.forceActiveFocus(); return true }
    if (panel !== "") { panel = ""; scene.forceActiveFocus(); return true }
    return false
  }

  // initial / refreshed selection: the applied wallpaper if visible, else the first
  function selectInitial() {
    if (!model || model.count === 0) return
    var idx = 0
    for (var i = 0; i < model.count; i++) {
      var it = model.get(i)
      if ((currentWeId && it.weId === currentWeId) || (it.path && it.path === currentPath)) { idx = i; break }
    }
    _keepIndex = idx
    if (view) { view.currentIndex = idx; view.positionAt(idx) }
  }
  property bool _initialDone: false
  Component.onCompleted: if (model && model.count > 0) { _initialDone = true; selectInitial() }
  Connections {
    target: scene.service
    function onModelUpdated() {
      if (!scene._initialDone) { scene._initialDone = true; scene.selectInitial(); return }
      // typing a search: the top match is selected, so ↵ right away applies it
      if (scene.searching && scene.view && scene.model && scene.model.count > 0 && scene.service.nameQuery !== "") {
        scene.view.currentIndex = 0
        scene.view.positionAt(0)
        return
      }
      // keep the same wallpaper selected when files are added or removed (e.g. a Wallhaven
      // save), instead of keeping the index and letting the preview jump to a neighbour
      var keep = scene.previewItem
      if (keep && scene.model) {
        for (var i = 0; i < scene.model.count; i++) {
          var it = scene.model.get(i)
          if ((keep.weId && it.weId === keep.weId) || (!keep.weId && it.path && it.path === keep.path)) {
            if (scene.view && scene.view.currentIndex !== i) scene.view.currentIndex = i
            return
          }
        }
      }
      if (scene.view && (scene.view.currentIndex >= scene.model.count || scene.view.currentIndex < 0))
        scene.view.currentIndex = scene.model.count > 0 ? 0 : -1
    }
    function onWallpaperApplyFailed(message) { scene.toast("Couldn't apply: " + message) }
    // a download (or new file) while a sheet covers the list: select it once the sheet closes
    function onItemAdded(item) {
      if (scene.sheet !== "" && item && item.path) scene._newPath = item.path
      scene._keepSelectionAfterInsert(item)
    }
  }
  // A download adds its card to the list while the picker is open. The view only keeps an
  // index, so a card inserted before the selection would silently make the selection its
  // neighbour: the card the user is looking at stays selected.
  function _keepSelectionAfterInsert(item) {
    if (!_initialDone || !item || !view || !model || view.currentIndex < 0) return
    var at = -1
    for (var i = 0; i < model.count; i++) {
      var it = model.get(i)
      if (it.name === item.name && (it.weId || "") === (item.weId || "")) { at = i; break }
    }
    if (at >= 0 && at <= view.currentIndex && view.currentIndex + 1 < model.count) {
      view.currentIndex = view.currentIndex + 1
      _keepIndex = view.currentIndex
    }
  }
  property string _newPath: ""
  onSheetChanged: {
    if (sheet !== "" || !_newPath || !model) return
    var p = _newPath
    _newPath = ""
    for (var i = 0; i < model.count; i++) {
      if (model.get(i).path === p) {
        _keepIndex = i
        if (view) { view.currentIndex = i; view.positionAt(i) }
        return
      }
    }
  }

  // debounce backdrop decoding while the selection moves
  Timer {
    id: previewTimer
    interval: 140
    onTriggered: scene.previewItem = scene.plain(scene.view ? scene.view.currentItem : null)
  }
  Timer { id: toastTimer; interval: 2600; onTriggered: scene.toastText = "" }

  // ── keyboard ──
  focus: true
  Keys.onPressed: function(e) {
    if (filterBody.searchFocused || filterBar.searchFocused) return
    var ctrl = (e.modifiers & Qt.ControlModifier)
    var k = ""
    switch (e.key) {
    case Qt.Key_Left: k = "left"; break
    case Qt.Key_Right: k = "right"; break
    case Qt.Key_Up: k = "up"; break
    case Qt.Key_Down: k = "down"; break
    case Qt.Key_Home: k = "home"; break
    case Qt.Key_End: k = "end"; break
    case Qt.Key_PageUp: k = "pageup"; break
    case Qt.Key_PageDown: k = "pagedown"; break
    case Qt.Key_H: if (!ctrl) k = "left"; break
    case Qt.Key_L: if (!ctrl) k = "right"; break
    case Qt.Key_K: if (!ctrl) k = "up"; break
    case Qt.Key_J: if (!ctrl) k = "down"; break
    }
    if (help) { help = false; e.accepted = true; return }
    if (peek) {
      if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (view) applyItem(plain(view.currentItem), !!ctrl, "peek") }
      peek = false
      e.accepted = true
      return
    }
    if (sheet !== "" || picker.visible || flip.open) {
      if (e.key === Qt.Key_Escape || (flip.open && !picker.visible && e.key === Qt.Key_I)) { closeTop(); e.accepted = true }
      return
    }
    // the view goes first (e.g. Folders' sidebar takes ↵ and esc while it has the keyboard)
    if (view && view.handleKey(e)) { e.accepted = true; return }
    if (e.key === Qt.Key_Question || e.key === Qt.Key_F1) { help = true; e.accepted = true; return }
    if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) { zoomView(1); e.accepted = true; return }
    if (ctrl && e.key === Qt.Key_Minus) { zoomView(-1); e.accepted = true; return }
    // rail tools from the keyboard
    if (!ctrl) {
      const tool = e.key === Qt.Key_F ? "filter" : e.key === Qt.Key_W ? "wallhaven" : e.key === Qt.Key_S ? "steam"
        : e.key === Qt.Key_E ? "effects" : e.key === Qt.Key_A ? "audio" : e.key === Qt.Key_Comma ? "settings" : ""
      if (tool !== "") { trigger(tool); e.accepted = true; return }
    }
    if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
      cycleView((e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier)) ? -1 : 1)
      e.accepted = true
      return
    }
    if (!ctrl && e.key === Qt.Key_V) { trigger("views"); e.accepted = true; return }
    if (!ctrl && e.key === Qt.Key_C) { backToCaelestia(); e.accepted = true; return }
    if (!ctrl && e.key === Qt.Key_P) { if (view && view.currentItem) peek = true; e.accepted = true; return }
    if ((e.key === Qt.Key_I && !ctrl) || e.key === Qt.Key_Menu) {
      flipCurrent()
      e.accepted = true
      return
    }
    if ((e.modifiers & Qt.ShiftModifier) && (k === "left" || k === "right" || k === "home" || k === "end")) {
      moveSelected(k === "home" ? "front" : k === "end" ? "back" : k)
      e.accepted = true
      return
    }
    if (k !== "") {
      if (view) view.navigate(k)
      e.accepted = true
      return
    }
    if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
      if (view) applyItem(plain(view.currentItem), !!ctrl, "key")
      e.accepted = true
    } else if (e.key === Qt.Key_Escape) {
      if (!closeTop()) closeRequested()
      e.accepted = true
    } else if (e.key === Qt.Key_Slash || (ctrl && e.key === Qt.Key_F)) {
      filterBar.focusSearch()
      e.accepted = true
    } else if (ctrl && e.key === Qt.Key_X) {
      service.selectedTypeFilter = ""; service.selectedColorFilter = -1
      service.favouriteFilterActive = false; service.nameQuery = ""
      peekDock()
      e.accepted = true
    }
  }

  // ── browsing from a search field (dock or Library panel): the field keeps the keyboard ──
  readonly property bool searching: filterBody.searchFocused || filterBar.searchFocused
  function searchNav(k) { if (view) { view.keyboardNav = true; view.navigate(k) } }
  function searchApply(pick) { if (view && view.currentItem) applyItem(plain(view.currentItem), pick, "search") }

  // ── layers ──
  Backdrop {
    id: backdrop
    anchors.fill: parent
    colors: scene.colors
    item: scene.backdropItem
    solid: scene.coverMode
    tint: scene.coverMode ? 0.28 : 0
    visible: !scene.externalBackdrop
    opacity: (scene.coverMode || scene.previewDiffers) ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
  }

  // clicking empty space closes whatever is open, then the picker
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: { scene.forceActiveFocus(); if (!scene.closeTop()) scene.closeRequested() }
  }

  IconRail {
    id: rail
    z: 5
    enabled: !scene.modal
    colors: scene.colors
    railCfg: scene.cfg.rail
    // auto-hide: parked just past the screen edge until revealed
    x: scene.railShown ? (scene.railRight ? scene.width - width - 24 : 24)
      : (scene.railRight ? scene.width + 8 : -width - 8)
    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    opacity: scene.railShown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180 } }
    anchors.verticalCenter: parent.verticalCenter
    activeId: scene.panel !== "" ? scene.panel : scene.sheet
    onIds: DaemonClient.randomRunning ? ["random"] : []
    iconOverrides: ({
      lightDark: Config.matugenMode === "light" ? "\u{f0599}" : "\u{f0594}",
      audio: Config.wallpaperMute ? "\u{f075f}" : "\u{f057e}"
    })
    onTriggered: function(id, kind) { scene.trigger(id) }
    HoverHandler { id: railHover }
  }

  // ── auto-hiding rail (minimalUi.rail.autoHide) ──
  // Shown while the cursor is on the screen edge or the rail, or a panel/sheet is open
  // (also when opened from the keyboard, e.g. / for search); hides 400 ms after leaving.
  readonly property bool railAutoHide: !!cfg.rail.autoHide
  property bool _railPeek: false
  readonly property bool _railHeld: edgeHover.hovered || railHover.hovered || panel !== "" || sheet !== ""
  readonly property bool railShown: !railAutoHide || _railPeek || _railHeld
  on_RailHeldChanged: {
    if (_railHeld) { railHideTimer.stop(); _railPeek = true }
    else railHideTimer.restart()
  }
  Timer { id: railHideTimer; interval: 400; onTriggered: scene._railPeek = false }
  Item {
    id: edgeStrip
    z: 6
    visible: scene.railAutoHide
    width: 6
    height: parent.height
    x: scene.railRight ? parent.width - width : 0
    HoverHandler { id: edgeHover }
  }

  // side panels share one slot; x mirrors for a right-hand rail
  component Slot: SidePanel {
    z: 4
    colors: scene.colors
    anchorX: scene.railRight ? rail.x : rail.x + rail.width
    x: scene.railRight
      ? (open ? anchorX - 12 - width : anchorX - width * 0.65)
      : (open ? anchorX + 12 : anchorX - width * 0.35)
    anchors.verticalCenter: parent.verticalCenter
    height: Math.min(scene.height - 120, 760)
    onCloseRequested: { scene.panel = ""; scene.forceActiveFocus() }
  }

  Slot {
    enabled: !scene.modal
    title: "Library"
    open: scene.panel === "filter"
    height: Math.min(scene.height - 120, filterBody.contentHeight + 52 + 20)
    FilterPanel {
      id: filterBody
      anchors.fill: parent
      colors: scene.colors
      service: scene.service
      onEscapePressed: scene.forceActiveFocus()
      onNavKey: function(k) { scene.searchNav(k) }
      onApplyRequested: function(pick) { scene.searchApply(pick) }
    }
  }
  Slot {
    enabled: !scene.modal
    title: "Audio"
    open: scene.panel === "audio"
    height: 260
    AudioPanel { anchors.fill: parent; colors: scene.colors }
  }
  Slot {
    enabled: !scene.modal
    title: "Settings"
    open: scene.panel === "settings"
    height: Math.min(scene.height - 120, settingsBody.contentHeight + 52 + 20)
    SettingsBody {
      id: settingsBody
      anchors.fill: parent
      colors: scene.colors
      cfg: scene.cfg
      onAdvancedRequested: { scene.panel = ""; scene.sheet = "advanced" }
    }
  }

  // ── wallpaper view ──
  readonly property real _panelShift: panel !== "" ? 332 : 0
  // an auto-hidden rail only makes room while a panel is open beside it
  readonly property real _sideInset: (railAutoHide && panel === "") ? 64 : 24 + rail.width + 32
  property real _leftInset: (railRight ? 64 : _sideInset + _panelShift)
  property real _rightInset: (railRight ? _sideInset + _panelShift : 64)
  Behavior on _leftInset { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
  Behavior on _rightInset { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
  // room the view may use (see WallView)
  readonly property real viewAvailWidth: Math.max(200, width - _leftInset - _rightInset - 28)
  readonly property real viewAvailHeight: Math.max(200, height - 250)
  readonly property var view: viewLoader.item
  readonly property bool _framed: !!view && view.framed
  property int _keepIndex: -1

  // frosted card the view floats on, so it reads over any wallpaper
  Rectangle {
    id: gridCard
    z: 1
    visible: scene._framed
    x: viewLoader.x - 14
    y: viewLoader.y - 14
    width: viewLoader.width + 28
    height: viewLoader.height + 28
    radius: 18
    color: scene.colors ? scene.colors.alpha(scene.colors.surface, 0.78) : "#c8131315"
    border.width: 1
    border.color: scene.colors ? scene.colors.alpha(scene.colors.outline, 0.18) : "#33ffffff"
    opacity: viewLoader.opacity
  }

  // Clicks on the card, between thumbnails, around the search bar or just past
  // the card's edge are "inside": they only take keyboard focus back, never
  // close the picker. Padded so a near miss still counts.
  MouseArea {
    z: 1
    readonly property real pad: 40
    x: viewLoader.x - pad
    y: viewLoader.y - pad
    width: viewLoader.width + pad * 2
    height: viewLoader.height + pad * 2
    enabled: !scene.modal
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: scene.forceActiveFocus()
    onWheel: function(w) { w.accepted = false }
  }

  Loader {
    id: viewLoader
    z: 2
    enabled: !scene.modal      // no hover-select / clicks behind a sheet or the monitor picker
    source: L.viewFile(scene.cfg.view)
    width: scene.view ? Math.min(scene.viewAvailWidth, scene.view.implicitWidth) : 0
    height: scene.view ? Math.min(scene.viewAvailHeight, scene.view.implicitHeight) : 0
    x: scene._leftInset + 14 + (scene.viewAvailWidth - width) / 2
    y: Math.round((scene.height - height) / 2 - (scene.dockShown && !scene.dockAutoHide ? 50 : 0))
    opacity: scene.sheet !== "" ? 0.2 : 1
    Behavior on opacity { NumberAnimation { duration: 200 } }
    onLoaded: {
      const v = scene.view
      v.host = scene
      v.options = Qt.binding(function() { return L.viewOptions(scene.cfg.view, scene.cfg.viewOptions[scene.cfg.view]) })
      // switching views keeps the selection
      if (scene._keepIndex >= 0 && scene.model && scene._keepIndex < scene.model.count) {
        v.currentIndex = scene._keepIndex
        v.positionAt(scene._keepIndex)
      }
    }
  }
  // ctrl + wheel over the view: card size. Takes only ctrl-wheel; plain wheel, hover and
  // clicks go through to the view.
  Item {
    z: 3
    anchors.fill: viewLoader
    enabled: !scene.modal
    WheelHandler {
      acceptedModifiers: Qt.ControlModifier
      property real _acc: 0
      onWheel: function(ev) {
        _acc += ev.angleDelta.y / 120
        while (_acc >= 1) { _acc -= 1; scene.zoomView(1) }
        while (_acc <= -1) { _acc += 1; scene.zoomView(-1) }
      }
    }
  }
  Connections {
    target: scene.view
    function onCurrentIndexChanged() {
      if (scene.view.currentIndex >= 0) scene._keepIndex = scene.view.currentIndex
      previewTimer.restart()
    }
    function onActivated(it, pick) { scene.applyItem(scene.plain(it), pick, "click") }
    function onContextRequested(it, px, py) {
      scene.flipCard(scene.view.contextIndex, scene.view.contextRect)
    }
  }

  // ── the dock: search + filters, colour scrubber and key hints, on the bottom edge ──
  // minimalUi.dockAutoHide (default on): parked below the screen like the auto-hiding rail.
  // Comes up while the cursor is on the bottom edge or the dock, while the search field has
  // the keyboard (/ or ctrl F), and for a moment after a key that changes the filters (ctrl X);
  // goes 500 ms after none of those hold. A small handle marks where it is.
  readonly property bool dockAutoHide: cfg.dockAutoHide !== false
  property bool _dockPeek: false
  readonly property bool _dockHeld: bottomEdgeHover.hovered || dockHover.hovered || filterBar.searchFocused
    || filterBar.menuOpen
  readonly property bool dockShown: !dockAutoHide || _dockPeek || _dockHeld
  on_DockHeldChanged: {
    if (_dockHeld) { dockHideTimer.stop(); _dockPeek = true }
    else dockHideTimer.restart()
  }
  function peekDock(ms) { _dockPeek = true; dockHideTimer.interval = ms || 1600; dockHideTimer.restart() }
  Timer { id: dockHideTimer; interval: 500; onTriggered: { scene._dockPeek = false; interval = 500 } }

  Item {
    id: bottomEdge
    z: 6
    visible: scene.dockAutoHide
    enabled: !scene.modal
    width: parent.width
    height: 6
    y: parent.height - height
    HoverHandler { id: bottomEdgeHover }
  }
  // where the hidden dock is
  Rectangle {
    z: 6
    visible: scene.dockAutoHide && !scene.modal
    opacity: scene.dockShown ? 0 : 0.55
    Behavior on opacity { NumberAnimation { duration: 180 } }
    width: 56; height: 4; radius: 2
    anchors.horizontalCenter: parent.horizontalCenter
    y: parent.height - 9
    color: scene.colors ? scene.colors.surfaceText : "white"
  }

  Item {
    id: dock
    z: 7
    enabled: !scene.modal
    width: Math.max(filterBar.width, Math.min(scene.width * 0.5, 900)) + 32
    height: dockCol.implicitHeight + 24
    anchors.horizontalCenter: parent.horizontalCenter
    y: scene.dockShown ? parent.height - height - 14 : parent.height + 8
    Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    opacity: (scene.dockShown ? 1 : 0) * (scene.sheet !== "" ? 0.2 : 1)
    Behavior on opacity { NumberAnimation { duration: 200 } }
    HoverHandler { id: dockHover }

    Rectangle {
      anchors.fill: parent
      radius: 18
      color: scene.colors ? scene.colors.alpha(scene.colors.surface, 0.82) : "#d0131315"
      border.width: 1
      border.color: scene.colors ? scene.colors.alpha(scene.colors.outline, 0.2) : "#33ffffff"
      // clicks on the dock keep the picker open and hand the keyboard back
      MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: scene.forceActiveFocus() }
    }

    Column {
      id: dockCol
      anchors.horizontalCenter: parent.horizontalCenter
      y: 12
      spacing: 8
      width: parent.width - 32

      ViewFilterBar {
        id: filterBar
        anchors.horizontalCenter: parent.horizontalCenter
        colors: scene.colors
        service: scene.service
        backed: false
        width: implicitWidth
        height: implicitHeight
        onSearchDone: { scene.forceActiveFocus(); scene.peekDock(900) }
        onNavKey: function(k) { scene.searchNav(k) }
        onApplyRequested: function(pick) { scene.searchApply(pick) }
      }

      // colour of every wallpaper in list order; click / drag jumps (any view)
      ColourScrubber {
        id: scrubber
        width: parent.width
        colors: scene.colors
        model: scene.model
        currentIndex: scene.view ? scene.view.currentIndex : -1
        onJump: function(i) {
          if (!scene.view) return
          scene.view.keyboardNav = true
          scene.view.currentIndex = i
          scene.view.positionAt(i)
        }
      }

      // count + key hints
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, parent.width)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: (scene.model ? scene.model.count : 0) + " wallpapers   ·   "
          + (WallpaperAnalysisService.running && WallpaperAnalysisService.total > 0
             ? "tagging " + WallpaperAnalysisService.progress + "/" + WallpaperAnalysisService.total + "   ·   " : "")
          + (scene.view && scene.view.navHint ? scene.view.navHint + "   ·   " : "")
          + "↵ apply   ·   / search   ·   v views   ·   tab next view   ·   ctrl ± size   ·   ? all keys   ·   esc close"
        font.family: scene.colors ? scene.colors.font : "monospace"
        font.pixelSize: 11
        color: scene.colors ? scene.colors.alpha(scene.colors.surfaceText, 0.5) : "#888"
      }
    }
  }

  // ── sheets ──
  Sheet {
    id: sheetLayer
    anchors.fill: parent
    z: 20
    colors: scene.colors
    open: scene.sheet !== ""
    contentWidth: (scene.sheet === "wallhaven" || scene.sheet === "steam") ? Math.min(1400, scene.width - 160)
      : scene.sheet === "effects" ? Math.min(1240, scene.width - 160)
      : scene.sheet === "advanced" ? Math.min(1100, scene.width - 160) : -1
    content: scene.sheet === "views" ? viewsC
      : scene.sheet === "wallhaven" ? whC
      : scene.sheet === "steam" ? swC
      : scene.sheet === "effects" ? fxC
      : scene.sheet === "advanced" ? advC : null
    onCloseRequested: { scene.sheet = ""; scene.forceActiveFocus() }
  }
  Component {
    id: viewsC
    ViewSwitcher {
      colors: scene.colors
      scene: scene
      onPicked: function(id) { scene.pickView(id) }
      onCloseRequested: { scene.sheet = ""; scene.forceActiveFocus() }
    }
  }
  Component {
    id: whC
    MinimalWallhaven {
      colors: scene.colors
      whService: scene.whService
      browserVisible: true
      onEscapePressed: { scene.sheet = ""; scene.forceActiveFocus() }
    }
  }
  Component {
    id: swC
    MinimalSteam {
      colors: scene.colors
      swService: scene.swService
      browserVisible: true
      onEscapePressed: { scene.sheet = ""; scene.forceActiveFocus() }
    }
  }
  Component {
    id: fxC
    MinimalEffects {
      colors: scene.colors
      selectedPath: (scene.previewItem && scene.previewItem.type === "static") ? scene.previewItem.path
        : (scene.currentType === "static" ? scene.currentPath : "")
      onCloseRequested: { scene.sheet = ""; scene.forceActiveFocus() }
    }
  }
  Component {
    id: advC
    MinimalSettings {
      colors: scene.colors
      service: scene.service
      previewMode: scene.previewMode
      onCloseRequested: { scene.sheet = ""; scene.forceActiveFocus() }
      onThemeChanged: function(scheme, mode, colorIndex) {
        if (scene.previewMode) return
        DaemonClient.retheme(scheme, mode, (typeof colorIndex === "number") ? colorIndex : Config.matugenColorIndex)
      }
    }
  }

  // ── peek: the selected wallpaper full screen with a slow pan and zoom; any key or click
  //    comes back (↵ applies it) ──
  Item {
    id: peekLayer
    anchors.fill: parent
    z: 40
    visible: opacity > 0.01
    opacity: scene.peek ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    readonly property var it: scene.peek && scene.view ? scene.view.currentItem : null
    Rectangle { anchors.fill: parent; color: "black" }
    Image {
      id: peekImg
      anchors.centerIn: parent
      width: parent.width; height: parent.height
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      // the full picture; a video / scene: its full-size still (HiRes), the thumbnail until it comes
      source: !peekLayer.it ? ""
        : (String(HiRes.source(peekLayer.it))
           || ImageService.fileUrl(peekLayer.it.type === "static" ? peekLayer.it.path : peekLayer.it.thumb))
      sourceSize.width: Math.min(7680, Math.round(scene.width * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1) * 1.16))
      scale: 1.04
      SequentialAnimation on scale {
        running: scene.peek
        loops: Animation.Infinite
        NumberAnimation { from: 1.04; to: 1.16; duration: 14000; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.16; to: 1.04; duration: 14000; easing.type: Easing.InOutSine }
      }
      SequentialAnimation on anchors.horizontalCenterOffset {
        running: scene.peek
        loops: Animation.Infinite
        NumberAnimation { from: -scene.width * 0.025; to: scene.width * 0.025; duration: 17000; easing.type: Easing.InOutSine }
        NumberAnimation { from: scene.width * 0.025; to: -scene.width * 0.025; duration: 17000; easing.type: Easing.InOutSine }
      }
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 28
      text: (peekLayer.it ? peekLayer.it.name + "   ·   " : "") + "↵ apply   ·   any key back"
      font.family: scene.colors ? scene.colors.font : "monospace"
      font.pixelSize: 12
      color: "#e8ffffff"
      style: Text.Raised
      styleColor: "#a0000000"
    }
    MouseArea {
      anchors.fill: parent
      enabled: scene.peek
      acceptedButtons: Qt.AllButtons
      onClicked: scene.peek = false
      onWheel: function(w) { w.accepted = true }
    }
  }

  CardFlip {
    id: flip
    anchors.fill: parent
    z: 30
    colors: scene.colors
    service: scene.service
    upscaler: upscaler
    onAction: function(what, it) { scene.cardAction(what, it) }
    onTagSearch: function(tag) {
      flip.hide()
      scene.service.nameQuery = tag
      scene.forceActiveFocus()
      scene.toast("Showing wallpapers tagged " + tag)
    }
  }

  // ── delete / open folder ──
  // Where the wallpaper lives on disk: the file for static/video items, the Workshop
  // item's folder for scenes and Workshop videos. "" if it can't be worked out.
  function itemTarget(it) {
    if (!it) return ""
    if (it.type === "we") {
      var id = it.weId ? String(it.weId) : ""
      return (Config.weDir && /^[0-9]+$/.test(id)) ? Config.weDir.replace(/\/+$/, "") + "/" + id : ""
    }
    return it.path || ""
  }

  function openFolder(it) {
    if (previewMode) { toast("Preview mode: would open the folder of " + it.name); return }
    var target = itemTarget(it)
    if (!target) { toast("Can't find the folder for " + it.name); return }
    // a Workshop item is itself a folder; a plain wallpaper opens its parent folder
    var dir = it.type === "we" ? target : target.replace(/\/[^\/]*$/, "")
    openProc.command = ["xdg-open", dir || "/"]
    openProc.running = true
  }
  Process { id: openProc }

  // Permanently deletes the file (or the Workshop item's folder), then asks the daemon to
  // forget it. By then the file is already gone, so the daemon's wall.delete only clears
  // the database row and broadcasts skwd.wall.file_removed.
  function deleteItem(it) {
    if (!it || trashProc.running) return
    if (previewMode) { toast("Preview mode: would delete " + it.name); return }
    var target = itemTarget(it)
    // never rm -r anything that isn't clearly one wallpaper
    if (!target || target === "/" || target.indexOf("/") !== 0) { toast("Can't find the file for " + it.name); return }
    trashProc.item = { name: it.name, type: it.type, weId: it.weId || "" }
    trashProc.command = it.type === "we" ? ["rm", "-rf", "--", target] : ["rm", "-f", "--", target]
    trashProc.running = true
  }

  Process {
    id: trashProc
    property var item: null
    stderr: StdioCollector { id: trashErr }
    onExited: function(code) {
      var it = trashProc.item
      trashProc.item = null
      if (!it) return
      if (code !== 0) {
        scene.toast("Couldn't delete: " + (trashErr.text.trim() || ("exit " + code)))
        return
      }
      scene.service.deleteWallpaperItem(it.type, it.name, it.weId)
      scene.toast(it.type === "we"
        ? "Deleted. Unsubscribe on Steam too, or it will download again"
        : "Deleted " + it.name)
    }
  }

  MonitorSheet {
    id: picker
    anchors.fill: parent
    z: 40
    colors: scene.colors
    wallpaperService: scene.service
    onAccepted: function(it, outputs, audioMap, volumeMap) { scene.doApply(it, outputs, audioMap, volumeMap) }
    onThemeApplied: function(scheme, mode, colorIndex) {
      if (scene.previewMode) return
      Config.saveKey("matugen.schemeType", scheme)
      Config.saveKey("matugen.mode", mode)
      Config.saveKey("matugen.colorIndex", colorIndex)
      DaemonClient.retheme(scheme, mode, colorIndex)
    }
  }

  // ── ripple: applying sends rings out from the card you picked (minimalUi.rippleApply) ──
  function rippleFromSelection() {
    let cx = width / 2, cy = height / 2
    const r = view && view.currentIndex >= 0 ? view.cardRect(view.currentIndex) : null
    if (r) {
      const p = view.mapToItem(scene, r.x + r.width / 2, r.y + r.height / 2)
      cx = p.x; cy = p.y
    }
    ripple.cx = cx; ripple.cy = cy
    ripple.reach = Math.max(Math.hypot(cx, cy), Math.hypot(width - cx, cy), Math.hypot(cx, height - cy), Math.hypot(width - cx, height - cy))
    rippleAnim.restart()
  }
  Item {
    id: ripple
    anchors.fill: parent
    z: 45
    visible: rippleAnim.running
    property real cx: 0
    property real cy: 0
    property real reach: 1000
    property real t: 0
    NumberAnimation { id: rippleAnim; target: ripple; property: "t"; from: 0; to: 1; duration: 900; easing.type: Easing.Linear }
    // a soft disc of light, then three rings, each a little behind the one before
    Rectangle {
      readonly property real k: 1 - Math.pow(1 - Math.min(1, ripple.t * 1.6), 3)
      width: ripple.reach * 2 * k; height: width; radius: width / 2
      x: ripple.cx - width / 2; y: ripple.cy - height / 2
      color: scene.colors ? scene.colors.alpha(scene.colors.primary, 0.16 * (1 - ripple.t)) : "#20ffffff"
    }
    Repeater {
      model: 3
      Rectangle {
        required property int index
        readonly property real u: Math.max(0, Math.min(1, (ripple.t - index * 0.14) / 0.72))
        readonly property real k: 1 - Math.pow(1 - u, 3)
        visible: u > 0 && u < 1
        width: Math.max(1, ripple.reach * 2 * k); height: width; radius: width / 2
        x: ripple.cx - width / 2; y: ripple.cy - height / 2
        color: "transparent"
        border.width: Math.max(1, 6 * (1 - u))
        border.color: scene.colors ? scene.colors.alpha(scene.colors.primary, 0.85 * (1 - u)) : "#c0ffffff"
      }
    }
  }

  // ── ? : every key ──
  Item {
    id: helpLayer
    anchors.fill: parent
    z: 48
    visible: opacity > 0.01
    opacity: scene.help ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5) }
    MouseArea { anchors.fill: parent; enabled: scene.help; acceptedButtons: Qt.AllButtons; onClicked: scene.help = false; onWheel: function(w) { w.accepted = true } }
    readonly property var groups: [
      ["Browse", [["← → ↑ ↓  /  h j k l", "move"], ["PgUp PgDn", "jump a screenful"], ["Home End", "first / last"],
                  ["↵  /  space", "apply"], ["ctrl ↵", "apply on chosen monitors"], ["p", "peek full screen"],
                  ["i  /  menu", "turn the card over"], ["shift ← →", "move it (sort: Custom)"],
                  ["shift Home End", "move it to the front / back"]]],
      ["Search", [["/  /  ctrl F", "search names and tags"], ["arrows (while typing)", "keep browsing"],
                  ["↵ (while typing)", "apply the selection"], ["tab  /  esc", "leave the field"], ["ctrl X", "clear all filters"]]],
      ["Views", [["v", "views menu"], ["tab  /  shift tab", "next / previous view"], ["ctrl +  ctrl −", "bigger / smaller cards"],
                 ["ctrl wheel", "bigger / smaller cards"], ["c", "back to the Caelestia strip"]]],
      ["Tools", [["f", "library filters"], ["w", "Wallhaven"], ["s", "Steam Workshop"], ["e", "effects"],
                 ["a", "audio"], [",", "settings"], ["esc", "close what's open, then the picker"]]]
    ]
    Rectangle {
      anchors.centerIn: parent
      width: helpGrid.implicitWidth + 64
      height: helpGrid.implicitHeight + 64
      radius: 18
      color: scene.colors ? scene.colors.alpha(scene.colors.surfaceContainer, 0.96) : "#f0201f21"
      border.width: 1
      border.color: scene.colors ? scene.colors.alpha(scene.colors.outline, 0.25) : "#40777777"
      Grid {
        id: helpGrid
        anchors.centerIn: parent
        columns: 2
        columnSpacing: 56
        rowSpacing: 28
        Repeater {
          model: helpLayer.groups
          Column {
            id: hg
            required property var modelData
            spacing: 6
            Text {
              text: hg.modelData[0].toUpperCase()
              font.family: scene.colors ? scene.colors.font : "monospace"
              font.pixelSize: 11; font.letterSpacing: 1.2; font.weight: Font.DemiBold
              color: scene.colors ? scene.colors.alpha(scene.colors.surfaceText, 0.45) : "#888"
            }
            Repeater {
              model: hg.modelData[1]
              Row {
                id: hr
                required property var modelData
                spacing: 16
                Text {
                  width: 190
                  text: hr.modelData[0]
                  font.family: scene.colors ? scene.colors.font : "monospace"
                  font.pixelSize: 13; font.weight: Font.DemiBold
                  color: scene.colors ? scene.colors.primary : "#ddd"
                }
                Text {
                  text: hr.modelData[1]
                  font.family: scene.colors ? scene.colors.font : "monospace"
                  font.pixelSize: 13
                  color: scene.colors ? scene.colors.surfaceText : "#ddd"
                }
              }
            }
          }
        }
      }
    }
  }

  // toast
  Rectangle {
    z: 50
    anchors.horizontalCenter: viewLoader.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 44
    width: toastLabel.implicitWidth + 32
    height: 36
    radius: 18
    opacity: scene.toastText !== "" ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 180 } }
    color: scene.colors ? scene.colors.alpha(scene.colors.surfaceContainerHigh, 0.95) : "#2a2a2b"
    border.width: 1
    border.color: scene.colors ? scene.colors.alpha(scene.colors.outline, 0.3) : "#555"
    Text {
      id: toastLabel
      anchors.centerIn: parent
      text: scene.toastText
      font.family: scene.colors ? scene.colors.font : "monospace"
      font.pixelSize: 12
      color: scene.colors ? scene.colors.surfaceText : "#ddd"
    }
  }
}
