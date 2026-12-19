pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell.Io
import ".."
import "../services"

// Wallhaven browser in the minimal style. Same outward API as wallpaper/WallhavenBrowser.qml
// (colors, whService, browserVisible, escapePressed) and the same service calls: search /
// loadMore / downloadWallpaper / scanLocalFiles / clearCache, applyStatic once downloaded.
Item {
  id: wh

  property var colors
  property var whService
  property bool browserVisible: false
  signal escapePressed()

  property string _pendingApplyId: ""
  property var _previewWp: null
  readonly property bool _fx: GraphicsInfo.api !== GraphicsInfo.Software

  implicitHeight: Math.min(980, (parent && parent.parent ? parent.parent.height : 1000) - 120)
  height: implicitHeight
  focus: true
  Keys.onEscapePressed: {
    if (_previewWp) _previewWp = null
    else escapePressed()
  }

  readonly property var _wallhavenColors: [
    { v: 0, c: "#cc0000" }, { v: 1, c: "#ff6600" }, { v: 2, c: "#ffcc33" }, { v: 3, c: "#77cc33" },
    { v: 4, c: "#669900" }, { v: 5, c: "#66cccc" }, { v: 6, c: "#0099cc" }, { v: 7, c: "#0066cc" },
    { v: 8, c: "#333399" }, { v: 9, c: "#663399" }, { v: 10, c: "#993399" }, { v: 11, c: "#ea4c88" },
    { v: 99, c: "#999999" }
  ]

  function _font() { return colors ? colors.font : "sans" }
  function _fg(a) { return colors ? colors.alpha(colors.surfaceText, a) : Qt.rgba(1, 1, 1, a) }

  // a filter changed: start over from page 1
  function _set(key, value) {
    if (!whService || whService[key] === value) return
    whService[key] = value
    whService.search(1)
  }
  // bit strings like categories "110": flip one bit, never all off
  function _flip(key, i) {
    if (!whService) return
    var s = whService[key].split("")
    s[i] = s[i] === "1" ? "0" : "1"
    if (s.indexOf("1") < 0) return
    _set(key, s.join(""))
  }
  function _bit(key, i) { return !!whService && whService[key].charAt(i) === "1" }

  function _isLocal(wp) { return !!whService && !!wp && !!whService.localWallhavenIds[wp.id] }
  function _status(wp) { return (whService && wp) ? (whService.downloadStatus[wp.id] || "") : "" }
  function _progress(wp) { return (whService && wp) ? (whService.downloadProgress[wp.id] || 0) : 0 }

  property var _saving: ({})          // ids saved (not applied) -> toast when they finish
  property string _toastText: ""
  function _toast(msg) { _toastText = msg; toastHide.restart() }
  Timer { id: toastHide; interval: 2200; onTriggered: wh._toastText = "" }
  Timer { id: previewBack; interval: 900; onTriggered: wh._previewWp = null }

  function _save(wp) {
    if (!whService || !wp || _isLocal(wp)) return
    _saving[wp.id] = true
    whService.downloadWallpaper(wp.id, wp.path)
  }
  function _apply(wp) {
    if (!whService || !wp) return
    if (_isLocal(wp)) { _applyLocal(wp.id); return }
    console.log("[APPLY] wallhaven Apply button -> " + wp.id + " (download first)")
    _pendingApplyId = wp.id
    whService.downloadWallpaper(wp.id, wp.path)
  }
  function _formatSize(bytes) {
    if (!bytes || bytes <= 0) return ""
    if (bytes < 1024) return bytes + " B"
    if (bytes < 1048576) return (bytes / 1024).toFixed(0) + " KB"
    return (bytes / 1048576).toFixed(1) + " MB"
  }

  // ── results mirror (append-only, so loading more never resets the grid) ──
  ListModel { id: resultsModel }
  Connections {
    target: wh.whService
    function onResultsUpdated() {
      var total = wh.whService ? wh.whService.results.length : 0
      if (total < resultsModel.count) resultsModel.clear()
      var batch = []
      for (var i = resultsModel.count; i < total; i++) batch.push({ idx: i })
      if (batch.length) resultsModel.append(batch)
      if (total === 0 || wh.whService.currentPage <= 1) grid.contentY = 0
    }
    function onDownloadFinished(wallhavenId, localPath) {
      if (wallhavenId === wh._pendingApplyId) {
        wh._pendingApplyId = ""
        console.log("[APPLY] wallhaven download finished -> " + wallhavenId + " " + localPath)
        if (localPath !== "") DaemonClient.applyStatic(localPath, [], [])
        else wh._toast("Download failed")
        return
      }
      if (!wh._saving[wallhavenId]) return
      delete wh._saving[wallhavenId]
      if (localPath === "") { wh._toast("Download failed"); return }
      wh._toast("Wallpaper saved")
      // saved from the preview: show the toast under it, then go back to the grid
      if (wh._previewWp && wh._previewWp.id === wallhavenId) previewBack.restart()
    }
  }

  function _open() {
    if (!whService) return
    search.input.forceActiveFocus()
    if (resultsModel.count === 0) whService.search(1)
    else whService.scanLocalFiles()
  }
  onBrowserVisibleChanged: {
    if (browserVisible) _open()
    else {
      if (whService) whService.clearCache()
      resultsModel.clear(); _previewWp = null
      // closing the browser cancels an Apply still waiting on its download; otherwise the
      // picture would replace the wallpaper whenever the download ends, long after
      _pendingApplyId = ""
      _saving = ({})
    }
  }
  onWhServiceChanged: if (browserVisible) _open()
  Component.onCompleted: {
    if (whService && whService.results.length > 0) {
      var batch = []
      for (var i = 0; i < whService.results.length; i++) batch.push({ idx: i })
      resultsModel.append(batch)
    }
    if (browserVisible) _open()
  }

  // ── local file actions ──
  function _applyLocal(whId) {
    var safeId = whId.replace(/[^a-zA-Z0-9]/g, "")
    applyLookup.found = ""
    applyLookup.command = ["find", Config.wallpaperDir, "-maxdepth", "1", "-name", "wallhaven-" + safeId + ".*",
                           "-not", "-name", "*.tmp", "-print", "-quit"]
    applyLookup.running = true
  }
  Process {
    id: applyLookup
    property string found: ""
    stdout: SplitParser { onRead: data => { applyLookup.found = data.trim() } }
    onExited: { if (found !== "") DaemonClient.applyStatic(found, [], []); found = "" }
  }

  function _openFolder() {
    openFolderProc.command = ["xdg-open", Config.wallpaperDir]
    openFolderProc.running = true
  }
  Process { id: openFolderProc }

  function _delete(whId) {
    var safeId = whId.replace(/[^a-zA-Z0-9]/g, "")
    deleteLookup.whId = safeId
    deleteLookup.found = ""
    deleteLookup.command = ["find", Config.wallpaperDir, "-maxdepth", "1", "-name", "wallhaven-" + safeId + ".*",
                            "-not", "-name", "*.tmp", "-print", "-quit"]
    deleteLookup.running = true
  }
  Process {
    id: deleteLookup
    property string whId: ""
    property string found: ""
    stdout: SplitParser { onRead: data => { deleteLookup.found = data.trim() } }
    onExited: {
      if (found !== "") { deleteFile.command = ["rm", "-f", found]; deleteFile.running = true }
      if (whId !== "" && wh.whService) {
        var ids = wh.whService.localWallhavenIds; delete ids[whId]; wh.whService.localWallhavenIds = ids
        var st = wh.whService.downloadStatus; delete st[whId]; wh.whService.downloadStatus = st
      }
      found = ""; whId = ""
    }
  }
  Process { id: deleteFile; onExited: if (wh.whService) wh.whService.scanLocalFiles() }

  // ── header: title, search, close ──
  Item {
    id: header
    width: parent.width
    height: 44
    Column {
      id: titleCol
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 220
      spacing: 2
      Text {
        text: "Wallhaven"
        font.family: wh._font(); font.pixelSize: 18; font.weight: Font.DemiBold
        color: wh._fg(1)
      }
      Text {
        text: !wh.whService ? ""
          : wh.whService.loading ? "Loading…"
          : resultsModel.count + " wallpapers" + (wh.whService.hasMore ? " · more below" : "")
        font.family: wh._font(); font.pixelSize: 11
        color: wh._fg(0.5)
      }
    }
    MField {
      id: search
      anchors.left: titleCol.right
      anchors.right: closeBtn.left
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      height: 38
      colors: wh.colors
      placeholder: "Search wallhaven.cc  (tags, @user, id:123)"
      text: wh.whService ? wh.whService.query : ""
      onCommitted: function(t) {
        if (!wh.whService) return
        wh.whService.query = t
        wh.whService.search(1)
      }
      Keys.onEscapePressed: wh.escapePressed()
    }
    MButton {
      id: closeBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 34
      colors: wh.colors
      icon: "\u{f0156}"
      onClicked: wh.escapePressed()
    }
  }

  // ── filters ──
  Flow {
    id: filters
    anchors.top: header.bottom
    anchors.topMargin: 14
    width: parent.width
    spacing: 18

    component Group: Row {
      property string label: ""
      spacing: 8
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: parent.label
        font.family: wh._font(); font.pixelSize: 11; font.weight: Font.DemiBold
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 0.6
        color: wh._fg(0.45)
      }
    }

    Group {
      label: "Show"
      Repeater {
        model: ["General", "Anime", "People"]
        Chip {
          required property string modelData
          required property int index
          colors: wh.colors
          text: modelData
          checked: wh._bit("categories", index)
          onClicked: wh._flip("categories", index)
        }
      }
    }
    Group {
      label: "Purity"
      Repeater {
        model: ["SFW", "Sketchy", "NSFW"]
        Chip {
          required property string modelData
          required property int index
          colors: wh.colors
          text: modelData
          visible: index < 2 || (wh.whService && wh.whService.apiKey !== "")
          checked: wh._bit("purity", index)
          onClicked: wh._flip("purity", index)
        }
      }
    }
    Group {
      label: "Sort"
      MChoice {
        colors: wh.colors
        model: [{ value: "toplist", label: "Top" }, { value: "date_added", label: "Latest" },
                { value: "views", label: "Views" }, { value: "random", label: "Random" }]
        value: wh.whService ? wh.whService.sorting : ""
        onChosen: function(v) { wh._set("sorting", v) }
      }
    }
    Group {
      label: "Period"
      visible: !!wh.whService && wh.whService.sorting === "toplist"
      MChoice {
        colors: wh.colors
        model: ["1d", "1w", "1M", "3M", "6M", "1y"]
        value: wh.whService ? wh.whService.topRange : ""
        onChosen: function(v) { wh._set("topRange", v) }
      }
    }
    Group {
      label: "At least"
      MChoice {
        colors: wh.colors
        model: [{ value: "", label: "Any" }, { value: "1920x1080", label: "1080p" },
                { value: "2560x1440", label: "1440p" }, { value: "3840x2160", label: "4K" },
                { value: "5120x2880", label: "5K" }, { value: "7680x4320", label: "8K" }]
        value: wh.whService ? wh.whService.atleast : ""
        onChosen: function(v) { wh._set("atleast", v) }
      }
    }
    Group {
      label: "Ratio"
      MChoice {
        colors: wh.colors
        model: [{ value: "", label: "Any" }, { value: "16x9", label: "16:9" }, { value: "16x10", label: "16:10" },
                { value: "21x9", label: "21:9" }, { value: "32x9", label: "32:9" }, { value: "4x3", label: "4:3" }]
        value: wh.whService ? wh.whService.ratios : ""
        onChosen: function(v) { wh._set("ratios", v) }
      }
    }
    Group {
      label: "Colour"
      Repeater {
        model: wh._wallhavenColors
        Rectangle {
          id: sw
          required property var modelData
          readonly property bool on: !!wh.whService && wh.whService.selectedColor === modelData.v
          anchors.verticalCenter: parent.verticalCenter
          width: 22; height: 22; radius: 11
          color: modelData.c
          border.width: on ? 2 : 1
          border.color: on ? wh._fg(1) : wh._fg(0.15)
          scale: on ? 1.12 : (swHover.hovered ? 1.06 : 1)
          Behavior on scale { NumberAnimation { duration: 120 } }
          HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
          TapHandler { onTapped: wh._set("selectedColor", sw.on ? -1 : sw.modelData.v) }
        }
      }
    }
  }

  Text {
    id: errorLine
    anchors.top: filters.bottom
    anchors.topMargin: visible ? 10 : 0
    width: parent.width
    height: visible ? implicitHeight : 0
    visible: !!wh.whService && wh.whService.errorText !== ""
    text: wh.whService ? wh.whService.errorText : ""
    wrapMode: Text.Wrap
    font.family: wh._font(); font.pixelSize: 12
    color: wh.colors ? wh.colors.error : "#ff6b6b"
  }

  // ── results ──
  GridView {
    id: grid
    anchors.top: errorLine.bottom
    anchors.topMargin: 14
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: -7
    anchors.rightMargin: -7
    clip: true
    model: resultsModel
    cacheBuffer: 800
    boundsBehavior: Flickable.StopAtBounds
    bottomMargin: 40
    readonly property int cols: Math.max(2, Math.round(width / 320))
    cellWidth: Math.floor(width / cols)
    cellHeight: Math.round((cellWidth - 14) * 10 / 16) + 14

    // fade the last row out like the main grid
    layer.enabled: wh._fx
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

    // wheel: one row per notch with a short accumulating glide, touchpad 1:1.5
    property real _wheelTarget: 0
    readonly property real _minY: originY - topMargin
    readonly property real _maxY: Math.max(_minY, contentHeight - height + bottomMargin + originY)
    NumberAnimation { id: wheelAnim; target: grid; property: "contentY"; duration: 160; easing.type: Easing.OutCubic }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(ev) {
        if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
          wheelAnim.stop()
          grid.contentY = Math.max(grid._minY, Math.min(grid._maxY, grid.contentY - ev.pixelDelta.y * 2.5))
          return
        }
        var from = wheelAnim.running ? grid._wheelTarget : grid.contentY
        grid._wheelTarget = Math.max(grid._minY, Math.min(grid._maxY, from - ev.angleDelta.y / 120 * grid.cellHeight * 2))
        wheelAnim.stop()
        wheelAnim.to = grid._wheelTarget
        wheelAnim.start()
      }
    }

    function _maybeMore() {
      if (contentHeight > 0 && contentY + height >= contentHeight - cellHeight * 1.5
          && wh.whService && wh.whService.hasMore && !wh.whService.loading)
        wh.whService.loadMore()
    }
    onContentYChanged: _maybeMore()
    onCountChanged: Qt.callLater(_maybeMore)

    delegate: Item {
      id: cell
      required property int index
      readonly property var wp: wh.whService ? wh.whService.results[index] : null
      readonly property bool local: wh._isLocal(wp)
      readonly property string st: wh._status(wp)
      width: grid.cellWidth
      height: grid.cellHeight

      readonly property real fade: img.status === Image.Ready ? 1 : 0

      Item {
        id: card
        anchors.fill: parent
        anchors.margins: 7
        scale: cellHover.hovered ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Rectangle {
          id: frame
          anchors.fill: parent
          radius: wh.colors ? wh.colors.radiusThumb : 12
          color: wh.colors ? wh.colors.alpha(wh.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
          // soft pulse while the thumbnail is on its way
          SequentialAnimation on opacity {
            running: img.status === Image.Loading || img._blank
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: 0.55; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
          }
        }
        Image {
          id: img
          anchors.fill: parent
          property bool _blank: false
          property int _tries: 0
          source: cell.wp && !_blank ? cell.wp.thumbLarge : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 480
          visible: !wh._fx
          layer.enabled: wh._fx
          opacity: cell.fade
          Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
          // a dropped connection shouldn't leave a blank card forever
          onStatusChanged: if (status === Image.Error && _tries < 2) { _tries++; _blank = true; retryImg.start() }
          Timer { id: retryImg; interval: 1200; onTriggered: img._blank = false }
          // the full picture, decoded at the card's size, once the cursor rests on the card (or the
          // card is bigger than Wallhaven's 432 px thumbnail): it stays once it has loaded
          Image {
            id: imgHi
            anchors.fill: parent
            readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
            property bool want: false
            source: want && cell.wp && HiRes.enabled ? cell.wp.path : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: Math.min(3840, Math.ceil(parent.width * dpr * 1.25 / 128) * 128)
            sourceSize.height: Math.min(2160, Math.ceil(parent.height * dpr * 1.25 / 128) * 128)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Timer {
              interval: 350
              running: !imgHi.want && (cellHover.hovered || img.width * imgHi.dpr > 470)
              onTriggered: imgHi.want = true
            }
          }
        }
        Rectangle { id: mask; anchors.fill: parent; radius: frame.radius; visible: false; layer.enabled: true }
        MultiEffect {
          visible: wh._fx
          anchors.fill: parent
          source: img
          opacity: img.opacity
          maskEnabled: true
          maskSource: mask
        }

        // saved ring
        Rectangle {
          anchors.fill: parent
          anchors.margins: -3
          radius: frame.radius + 3
          color: "transparent"
          border.width: cell.local ? 2 : 0
          border.color: wh.colors ? wh.colors.alpha(wh.colors.tertiary, 0.9) : "#f2f2f2"
        }

        // resolution pill
        Rectangle {
          anchors.left: parent.left; anchors.bottom: parent.bottom
          anchors.margins: 8
          width: resText.implicitWidth + 12; height: 18; radius: 9
          color: wh.colors ? wh.colors.alpha(wh.colors.surface, 0.75) : "#c0131315"
          Text {
            id: resText
            anchors.centerIn: parent
            text: cell.wp ? cell.wp.resolution : ""
            font.family: wh._font(); font.pixelSize: 9; font.weight: Font.Bold
            color: wh._fg(0.85)
          }
        }
        // saved tick
        Rectangle {
          visible: cell.local
          anchors.right: parent.right; anchors.top: parent.top
          anchors.margins: 8
          width: 22; height: 22; radius: 11
          color: wh.colors ? wh.colors.alpha(wh.colors.surface, 0.75) : "#c0131315"
          Text {
            anchors.centerIn: parent
            text: "\u{f012c}"
            font.family: wh.colors ? wh.colors.iconFont : "Symbols Nerd Font"
            font.pixelSize: 13
            color: wh.colors ? wh.colors.tertiary : "#f2f2f2"
          }
        }

        // download progress
        Rectangle {
          visible: cell.st === "downloading"
          anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
          anchors.margins: 10
          height: 4; radius: 2
          color: wh._fg(0.2)
          Rectangle {
            width: parent.width * Math.max(0.05, wh._progress(cell.wp))
            height: parent.height; radius: 2
            color: wh.colors ? wh.colors.primary : "#f2f2f2"
            Behavior on width { NumberAnimation { duration: 150 } }
          }
        }

        // hover actions
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 10
          spacing: 6
          opacity: cellHover.hovered && cell.st !== "downloading" ? 1 : 0
          visible: opacity > 0.01
          Behavior on opacity { NumberAnimation { duration: 140 } }
          MButton {
            colors: wh.colors; width: 34; icon: "\u{f0eb}"
            onClicked: wh._previewWp = cell.wp
          }
          MButton {
            visible: !cell.local
            colors: wh.colors; width: 34; icon: "\u{f01da}"
            onClicked: wh._save(cell.wp)
          }
          MButton {
            visible: cell.local
            colors: wh.colors; width: 34; icon: "\u{f0770}"
            onClicked: wh._openFolder()
          }
          MButton {
            visible: cell.local
            colors: wh.colors; width: 34; icon: "\u{f01b4}"; danger: true
            onClicked: wh._delete(cell.wp.id)
          }
          MButton {
            colors: wh.colors; primary: true; text: "Apply"
            onClicked: wh._apply(cell.wp)
          }
        }
      }
      HoverHandler { id: cellHover }
      // a click only opens the preview; applying is always an explicit button
      TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: wh._previewWp = cell.wp
      }
    }

    footer: Item {
      width: grid.width
      height: wh.whService && wh.whService.loading && resultsModel.count > 0 ? 56 : 0
      Text {
        anchors.centerIn: parent
        visible: parent.height > 0
        text: "Loading more…"
        font.family: wh._font(); font.pixelSize: 12
        color: wh._fg(0.5)
      }
    }
  }
  // mask: opaque, fading over the last 56px
  Item {
    id: fadeMask
    width: grid.width; height: grid.height
    visible: false
    layer.enabled: true
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "white" }
        GradientStop { position: Math.max(0, 1 - 56 / Math.max(56, fadeMask.height)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }

  Text {
    anchors.centerIn: grid
    visible: !!wh.whService && resultsModel.count === 0 && wh.whService.errorText === ""
    text: wh.whService && wh.whService.loading ? "Searching…" : "Nothing found. Try another search or fewer filters."
    font.family: wh._font(); font.pixelSize: 13
    color: wh._fg(0.45)
  }

  // ── preview overlay ──
  Rectangle {
    id: preview
    anchors.fill: parent
    anchors.margins: -24
    radius: wh.colors ? wh.colors.radiusPanel : 18
    color: wh.colors ? wh.colors.alpha(wh.colors.surfaceContainer, 0.97) : "#f8201f21"
    opacity: wh._previewWp ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    z: 10

    property var wp: null
    Connections { target: wh; function on_PreviewWpChanged() { if (wh._previewWp) preview.wp = wh._previewWp } }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onClicked: wh._previewWp = null
      onWheel: function(w) { w.accepted = true }
    }

    Item {
      id: pvArea
      anchors.fill: parent
      anchors.margins: 24
      anchors.bottomMargin: 24 + 58

      Image {
        id: pvThumb
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        // the original-shape thumbnail (a portrait picture isn't shown as a 16:9 crop meanwhile)
        source: preview.wp ? (preview.wp.thumbOriginal || preview.wp.thumbLarge) : ""
        asynchronous: true
        visible: pvFull.status !== Image.Ready
      }
      Image {
        id: pvFull
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        source: preview.wp && preview.visible ? preview.wp.path : ""
        asynchronous: true
        // as many pixels as the area has (HiDPI too), up to the picture's own size
        sourceSize.width: Math.min(7680, Math.round(pvArea.width * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
        sourceSize.height: Math.min(7680, Math.round(pvArea.height * (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)))
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
      }
      Text {
        visible: pvFull.status === Image.Loading
        anchors.left: parent.left; anchors.top: parent.top
        text: "Loading full size… " + Math.round(pvFull.progress * 100) + "%"
        font.family: wh._font(); font.pixelSize: 11
        color: wh._fg(0.6)
      }
    }

    Item {
      anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
      anchors.margins: 24
      height: 40

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Repeater {
          model: preview.wp ? [preview.wp.resolution, wh._formatSize(preview.wp.fileSize),
                               preview.wp.category, preview.wp.purity, "#" + preview.wp.id].filter(s => !!s) : []
          Rectangle {
            required property string modelData
            width: t.implicitWidth + 18; height: 26; radius: 13
            color: wh._fg(0.07)
            Text {
              id: t
              anchors.centerIn: parent
              text: parent.modelData
              font.family: wh._font(); font.pixelSize: 11; font.weight: Font.Medium
              font.capitalization: Font.Capitalize
              color: wh._fg(0.8)
            }
          }
        }
      }
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        readonly property bool local: wh._isLocal(preview.wp)
        readonly property string st: wh._status(preview.wp)
        Text {
          visible: parent.st === "downloading"
          anchors.verticalCenter: parent.verticalCenter
          text: "Downloading " + Math.round(wh._progress(preview.wp) * 100) + "%"
          font.family: wh._font(); font.pixelSize: 12
          color: wh._fg(0.6)
        }
        MButton { colors: wh.colors; text: "Close"; onClicked: wh._previewWp = null }
        MButton {
          visible: !parent.local
          enabled: parent.st !== "downloading"
          colors: wh.colors; icon: "\u{f01da}"; text: "Save"
          onClicked: wh._save(preview.wp)
        }
        MButton {
          visible: parent.local
          colors: wh.colors; icon: "\u{f0770}"; text: "Open folder"
          onClicked: wh._openFolder()
        }
        MButton {
          visible: parent.local
          colors: wh.colors; icon: "\u{f01b4}"; text: "Delete"; danger: true
          onClicked: wh._delete(preview.wp.id)
        }
        MButton {
          enabled: parent.st !== "downloading"
          colors: wh.colors; primary: true; text: "Apply"
          onClicked: { wh._apply(preview.wp); wh._previewWp = null }
        }
      }
    }
  }

  // ── toast: "Wallpaper saved" etc. Sits under the image in the preview, at the bottom of the grid otherwise ──
  Rectangle {
    id: toast
    z: 30
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: wh._previewWp ? 58 : 16
    width: toastRow.implicitWidth + 32
    height: 38
    radius: 19
    color: wh.colors ? wh.colors.alpha(wh.colors.surfaceContainerHigh, 0.96) : "#f52a2a2b"
    border.width: 1
    border.color: wh._fg(0.12)
    opacity: wh._toastText !== "" ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    Row {
      id: toastRow
      anchors.centerIn: parent
      spacing: 10
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: wh._toastText === "Download failed" ? "\u{f0026}" : "\u{f012c}"
        font.family: wh.colors ? wh.colors.iconFont : "Symbols Nerd Font"
        font.pixelSize: 15
        color: wh._toastText === "Download failed" && wh.colors ? wh.colors.error : wh._fg(0.95)
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: wh._toastText
        font.family: wh._font(); font.pixelSize: 13
        color: wh._fg(0.95)
      }
    }
  }
}
