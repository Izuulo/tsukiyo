pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import ".."
import "../services"
import "../wallpaper"

// Minimal picker. Same outward API as wallpaper/WallpaperSelector.qml so shell.qml can
// load either: colors, showing, selectorService, swService, wallpaperChanged(), uiReady().
Scope {
  id: sel

  property var colors                        // classic palette (unused; we follow matugen)
  property bool showing: false
  property alias selectorService: svc
  property alias swService: sw
  property alias _whService: wh
  property string mainMonitor: Config.mainMonitor
  readonly property var cfg: Config.minimalUi
  signal wallpaperChanged()
  signal uiReady()

  MatugenColors {
    id: mc
    filePath: Config.resolvePath(sel.cfg.colorsFile)
  }

  WallhavenService {
    id: wh
    wallpaperDir: Config.wallpaperDir
    apiKey: Config.wallhavenApiKey
    // tag it with its Wallhaven tags + the words it was found with (see tagWallhaven)
    onDownloadFinished: (wallhavenId, localPath) => { if (localPath !== "") svc.tagWallhaven([wallhavenId], wh.query) }
  }
  SteamWorkshopService {
    id: sw
    weDir: Config.weDir
    apiKey: Config.steamApiKey
  }
  WallpaperSelectorService {
    id: svc
    scriptsDir: Config.scriptsDir
    homeDir: Config.homeDir
    wallpaperDir: Config.wallpaperDir
    videoDir: Config.videoDir
    cacheBaseDir: Config.cacheDir
    weDir: Config.weDir
    weAssetsDir: Config.weAssetsDir
    showing: sel.showing
    onRequestFilterUpdate: commitFilteredModel()
    onModelUpdated: if (!sel._ready) { sel._ready = true; sel.uiReady() }
    onWallpaperApplied: {
      sel.wallpaperChanged()
      sel._applied = true          // keep the preview up: don't fade back to the old wallpaper
      sel.requestClose()
    }
  }
  property bool _ready: false

  // ── open / close choreography (Hyprland) ──
  // open:  windows slide away (Hyprland, user's specialWorkspace animation), picker fades in
  // close: picker fades out while the windows slide back, then quit
  property bool _hideNow: false    // HyprWindowHider active
  property bool _uiIn: false       // picker faded in
  property bool _closing: false
  property bool _applied: false

  HyprWindowHider {
    id: hider
    active: sel.showing && sel._hideNow && sel.cfg.hideWindows
    blockKeybinds: sel.cfg.blockKeybinds
    toggleKeys: sel.cfg.toggleKeys
    // Hyprland runs the slide back on its own; we only wait for the picker's fade-out
    onRestored: if (sel._closing) quitTimer.restart()
  }
  // without Hyprland, fall back to covering the screens with the wallpaper
  readonly property bool coverMode: sel.cfg.hideWindows && !hider.available

  function _open() {
    _closing = false
    _applied = false
    quitTimer.stop(); quitFallback.stop()
    _hideNow = true
    _uiIn = true
  }

  function requestClose() {
    if (!showing || _closing) return
    _closing = true
    _uiIn = false
    if (_applied && cfg.waitForTransition && hider.active && DaemonClient.lastApplyFx) {
      _holding = true; _fxSeen = false; _fxPlaying = false
      quitFallback.stop()
      holdStart.restart(); holdCap.restart()
      holdCatcher.forceActiveFocus()
      return
    }
    quitFallback.restart()
    // closed without applying: fade the picker (and the preview, back to the current
    // wallpaper) out over the empty desktop first, then bring the windows back
    if (hider.active && !_applied) closeFade.restart()
    else if (hider.active) _hideNow = false // -> hider.restored() -> quitTimer
    else quitTimer.restart()
  }

  readonly property int fadeOutMs: 260
  Timer {
    id: closeFade
    interval: sel.fadeOutMs
    onTriggered: { quitFallback.restart(); sel._hideNow = false }
  }

  // ── minimalUi.waitForTransition: after an apply that went to wallfx, the picker fades out
  //    but the windows stay away until the transition has played. wallfx writes where it is to
  //    a state file: "preparing" (the helper is getting the maps ready), then the fx phases
  //    loading/run/held/fadeout and "idle" when done, or "skip" when it fell back to a plain
  //    apply. A click or key brings the windows back early. ──
  property bool _holding: false
  property bool _fxSeen: false       // the transition has started since the hold began
  property bool _fxPlaying: false    // ... and is on screen: the preview can step aside

  FileView {
    id: fxState
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/skwd-wallfx.state"
    watchChanges: sel.showing
    property bool _fresh: false      // only react to writes, not to the first read
    onFileChanged: { _fresh = true; reload() }
    onLoaded: if (_fresh) { _fresh = false; sel._fxPhase(text().trim()) }
  }

  function _fxPhase(p) {
    if (!_holding || p === "") return
    // windows come back as the transition starts fading, as wallfx's own watcher does for the shell's strip
    if (p === "skip" || ((p === "fadeout" || p === "idle") && _fxSeen)) { _endHold(); return }
    if (p === "idle") return         // a write left over from before this transition
    holdStart.stop()
    if (p === "preparing") return
    _fxSeen = true
    if (p !== "loading") _fxPlaying = true
  }

  function _endHold() {
    if (!_holding) return
    _holding = false
    holdStart.stop(); holdCap.stop()
    quitFallback.restart()
    if (hider.active) _hideNow = false      // -> hider.restored() -> quitTimer
    else quitTimer.restart()
  }

  Timer { id: holdStart; interval: 3000; onTriggered: sel._endHold() }   // wallfx never answered
  Timer { id: holdCap; interval: 25000; onTriggered: sel._endHold() }    // a first cut-out takes up to 20 s

  Timer { id: quitFallback; interval: 1000; onTriggered: sel.showing = false }   // hyprctl never answered
  Timer {
    id: quitTimer
    interval: sel.fadeOutMs                // picker fade-out (no hider / after an apply)
    onTriggered: { sel.showing = false }
  }

  onShowingChanged: {
    if (showing) { svc.startCacheCheck(); _open() }
    else {
      _uiIn = false; _hideNow = false; _closing = false; _applied = false; quitFallback.stop()
      _holding = false; _fxPlaying = false; holdStart.stop(); holdCap.stop(); closeFade.stop()
    }
  }
  Component.onCompleted: if (showing) { svc.startCacheCheck(); _open() }

  // ── every screen: wallpaper preview on the Bottom layer, so it fills the whole screen and
  //    bars (Top layer) stay drawn over it; the hider empties every monitor, so each one
  //    shows the preview (other screens draw a copy of the main screen's backdrop item) ──
  Variants {
   model: sel.coverMode ? [] : Quickshell.screens
   PanelWindow {
    required property var modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    visible: sel.showing && !sel.coverMode
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "skwd-wall-minimal-preview"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Backdrop {
      anchors.fill: parent
      colors: mc
      item: scene.backdropItem
      solid: false
      tint: 0
      opacity: ((sel._uiIn || sel._applied) && scene.previewDiffers && !sel._fxPlaying) ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: sel._closing ? sel.fadeOutMs : 200; easing.type: sel._closing ? Easing.InOutQuad : Easing.OutCubic } }
    }
   }
  }

  // ── main screen: the picker ──
  PanelWindow {
    id: mainWin
    screen: Quickshell.screens.find(s => s.name === sel.mainMonitor) ?? Config.mainScreen
    anchors { top: true; bottom: true; left: true; right: true }
    visible: sel.showing
    color: "transparent"
    // respect bars' exclusive zones (waybar etc. stay visible above the picker)
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.namespace: "skwd-wall-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: sel.showing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MinimalScene {
      id: scene
      anchors.fill: parent
      colors: mc
      service: svc
      whService: wh
      swService: sw
      cfg: sel.cfg
      coverMode: sel.coverMode
      externalBackdrop: !sel.coverMode
      // fades in towards the middle of the screen (no spring, no overshoot)
      opacity: sel._uiIn ? 1 : 0
      scale: sel._uiIn ? 1 : 0.94
      transformOrigin: Item.Center
      Behavior on opacity { NumberAnimation { duration: sel._uiIn ? 220 : sel.fadeOutMs; easing.type: sel._uiIn ? Easing.OutCubic : Easing.InOutQuad } }
      Behavior on scale { NumberAnimation { duration: sel._uiIn ? 260 : sel.fadeOutMs; easing.type: sel._uiIn ? Easing.OutQuart : Easing.InOutQuad } }
      enabled: !sel._closing             // no clicks on a picker that is fading away
      onCloseRequested: sel.requestClose()
      Component.onCompleted: forceActiveFocus()
    }

    // waiting for the transition (the picker has faded out): any click or key ends the wait
    MouseArea {
      id: holdCatcher
      anchors.fill: parent
      visible: sel._holding
      acceptedButtons: Qt.AllButtons
      onPressed: sel._endHold()
      Keys.onPressed: function(e) { e.accepted = true; sel._endHold() }
    }
  }

  // ── the strip the bars reserve above the picker (the picker window stops below it):
  // dimmed with the flipped card's scrim. Not blurred: Hyprland's blur smears a thin bar
  // into a flat grey band, dimmed it stays readable ──
  PanelWindow {
    id: barDim
    readonly property real gap: mainWin.screen ? mainWin.screen.height - mainWin.height : 0
    screen: mainWin.screen
    anchors { top: true; left: true; right: true }
    implicitHeight: Math.max(1, gap)
    visible: sel.showing && gap > 0 && scene.flipScrim > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "skwd-wall-minimal-dim"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    Rectangle {
      anchors.fill: parent
      color: "black"
      opacity: scene.flipScrim * scene.opacity   // fades with the picker (wallfx may screenshot right after)
    }
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onPressed: scene.closeFlip()
    }
  }

  // ── other screens (non-Hyprland only): hide the windows behind a tinted copy of the preview ──
  Variants {
    model: sel.coverMode
      ? Quickshell.screens.filter(s => s.name !== (mainWin.screen ? mainWin.screen.name : ""))
      : []
    PanelWindow {
      required property var modelData
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      visible: sel.showing
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "skwd-wall-minimal-cover"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Backdrop {
        anchors.fill: parent
        colors: mc
        item: scene.backdropItem
        tint: 0.4
        opacity: sel.showing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
      }
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: sel.requestClose()
      }
    }
  }
}
