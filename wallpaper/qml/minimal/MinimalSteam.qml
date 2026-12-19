pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import ".."
import "../services"

// Steam Workshop (Wallpaper Engine) browser in the minimal style. Same outward API as
// wallpaper/SteamWorkshopBrowser.qml (colors, swService, browserVisible, escapePressed) and the
// same service calls: search / loadMore / downloadWorkshop / retryDownloads / scanLocalDirs.
Item {
  id: sw

  property var colors
  property var swService
  property bool browserVisible: false
  signal escapePressed()

  property var _previewWp: null
  readonly property bool _fx: GraphicsInfo.api !== GraphicsInfo.Software

  implicitHeight: Math.min(980, (parent && parent.parent ? parent.parent.height : 1000) - 120)
  height: implicitHeight
  focus: true
  Keys.onEscapePressed: {
    if (_previewWp) _previewWp = null
    else escapePressed()
  }

  function _font() { return colors ? colors.font : "sans" }
  function _fg(a) { return colors ? colors.alpha(colors.surfaceText, a) : Qt.rgba(1, 1, 1, a) }

  function _set(key, value) {
    if (!swService || swService[key] === value) return
    swService[key] = value
    swService.search(1)
  }
  function _isLocal(wp) { return !!swService && !!wp && !!swService.localWorkshopIds[wp.id] }
  function _status(wp) { return (swService && wp) ? (swService.downloadStatus[wp.id] || "") : "" }
  function _installed(wp) { return _isLocal(wp) || _status(wp) === "done" }
  function _busy(wp) { var s = _status(wp); return s === "downloading" || s === "queued" }
  function _install(wp) {
    if (!swService || !wp || _installed(wp) || _busy(wp)) return
    swService.downloadWorkshop(wp.id, wp.fileSize)
  }
  function _installLabel(wp) {
    var s = _status(wp)
    if (_installed(wp)) return "Installed"
    if (s === "queued") return "Queued…"
    if (s === "downloading") return (swService && swService.activeDownloadMessage) || "Downloading…"
    if (s === "error") return "Retry install"
    return "Install"
  }
  function _formatCount(n) {
    if (!n || n <= 0) return "0"
    if (n >= 1000000) return (n / 1000000).toFixed(1) + "M"
    if (n >= 1000) return (n / 1000).toFixed(1) + "K"
    return n.toString()
  }
  function _formatSize(bytes) {
    if (!bytes || bytes <= 0) return ""
    if (bytes < 1024) return bytes + " B"
    if (bytes < 1048576) return (bytes / 1024).toFixed(0) + " KB"
    return (bytes / 1048576).toFixed(1) + " MB"
  }

  // ── results mirror ──
  ListModel { id: resultsModel }
  Connections {
    target: sw.swService
    function onResultsUpdated() {
      var total = sw.swService ? sw.swService.results.length : 0
      if (total < resultsModel.count) resultsModel.clear()
      var batch = []
      for (var i = resultsModel.count; i < total; i++) batch.push({ idx: i })
      if (batch.length) resultsModel.append(batch)
      if (total === 0 || sw.swService.currentPage <= 1) grid.contentY = 0
    }
  }

  function _open() {
    if (!swService) return
    search.input.forceActiveFocus()
    if (resultsModel.count === 0) swService.search(1)
    else swService.scanLocalDirs()
  }
  onBrowserVisibleChanged: {
    if (browserVisible) _open()
    else { if (swService) swService.clearCache(); resultsModel.clear(); _previewWp = null }
  }
  onSwServiceChanged: if (browserVisible) _open()
  Component.onCompleted: {
    if (swService && swService.results.length > 0) {
      var batch = []
      for (var i = 0; i < swService.results.length; i++) batch.push({ idx: i })
      resultsModel.append(batch)
    }
    if (browserVisible) _open()
  }

  // ── header ──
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
        text: "Steam Workshop"
        font.family: sw._font(); font.pixelSize: 18; font.weight: Font.DemiBold
        color: sw._fg(1)
      }
      Text {
        text: !sw.swService ? ""
          : sw.swService.loading && resultsModel.count === 0 ? "Loading…"
          : resultsModel.count + " wallpapers" + (sw.swService.loading ? " · updating…"
                                                  : sw.swService.hasMore ? " · more below" : "")
        font.family: sw._font(); font.pixelSize: 11
        color: sw._fg(0.5)
      }
    }
    MField {
      id: search
      anchors.left: titleCol.right
      anchors.right: closeBtn.left
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      height: 38
      colors: sw.colors
      placeholder: "Search Wallpaper Engine wallpapers"
      text: sw.swService ? sw.swService.query : ""
      onCommitted: function(t) {
        if (!sw.swService) return
        sw.swService.query = t
        sw.swService.search(1)
      }
      Keys.onEscapePressed: sw.escapePressed()
    }
    MButton {
      id: closeBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 34
      colors: sw.colors
      icon: "\u{f0156}"
      onClicked: sw.escapePressed()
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
        font.family: sw._font(); font.pixelSize: 11; font.weight: Font.DemiBold
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 0.6
        color: sw._fg(0.45)
      }
    }

    Group {
      label: "Sort"
      MChoice {
        colors: sw.colors
        model: [{ value: "trend", label: "Trending" }, { value: "new", label: "New" },
                { value: "toprated", label: "Top rated" }, { value: "popular", label: "Popular" },
                { value: "favorited", label: "Favourites" }]
        value: sw.swService ? sw.swService.sorting : ""
        onChosen: function(v) { sw._set("sorting", v) }
      }
    }
    Group {
      label: "Period"
      visible: !!sw.swService && sw.swService.sorting === "trend"
      MChoice {
        colors: sw.colors
        model: [{ value: 1, label: "Day" }, { value: 7, label: "Week" }, { value: 30, label: "Month" },
                { value: 90, label: "3M" }, { value: 180, label: "6M" }, { value: 365, label: "Year" }]
        value: sw.swService ? sw.swService.trendDays : 7
        onChosen: function(v) { sw._set("trendDays", v) }
      }
    }
    Group {
      label: "Type"
      MChoice {
        colors: sw.colors
        model: [{ value: "", label: "All" }, { value: "Video", label: "Video" }, { value: "Scene", label: "Scene" },
                { value: "Web", label: "Web" }, { value: "Application", label: "App" }]
        value: sw.swService ? sw.swService.requiredType : ""
        onChosen: function(v) { sw._set("requiredType", v) }
      }
    }
    Group {
      label: "Content"
      MChoice {
        colors: sw.colors
        model: [{ value: false, label: "SFW" }, { value: true, label: "All" }]
        value: sw.swService ? sw.swService.nsfwEnabled : false
        onChosen: function(v) { sw._set("nsfwEnabled", v) }
      }
    }
    Group {
      label: "Resolution"
      MChoice {
        colors: sw.colors
        model: [{ value: "", label: "Any" }, { value: "1920 x 1080", label: "1080p" },
                { value: "2560 x 1440", label: "1440p" }, { value: "3840 x 2160", label: "4K" },
                { value: "2560 x 1080", label: "UW" }, { value: "3440 x 1440", label: "UWQHD" },
                { value: "3840 x 1080", label: "Dual" }, { value: "5120 x 1440", label: "Dual QHD" }]
        value: sw.swService ? sw.swService.requiredResolution : ""
        onChosen: function(v) { sw._set("requiredResolution", v) }
      }
    }
    Group {
      label: "Category"
      MChoice {
        colors: sw.colors
        model: [{ value: "", label: "All" }, "Abstract", "Animal", "Anime", "CGI", "Cyberpunk", "Fantasy",
                "Game", "Girls", "Guys", "Landscape", "Medieval", "Music", "Nature",
                { value: "Pixel art", label: "Pixel art" }, "Relaxing", "Retro", "Sci-Fi", "Technology", "Vehicle"]
        value: sw.swService ? sw.swService.requiredTag : ""
        onChosen: function(v) { sw._set("requiredTag", v) }
      }
    }
  }

  // error / download status line
  Item {
    id: statusLine
    anchors.top: filters.bottom
    anchors.topMargin: visible ? 12 : 0
    width: parent.width
    readonly property bool dl: !!sw.swService && (sw.swService.downloadQueueLength > 0 || sw.swService.authPaused)
    readonly property bool err: !!sw.swService && sw.swService.errorText !== ""
    visible: dl || err
    height: visible ? Math.max(34, statusCol.implicitHeight) : 0

    Column {
      id: statusCol
      anchors.left: parent.left
      anchors.right: retry.left
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      spacing: 6
      Text {
        visible: statusLine.err
        width: parent.width
        wrapMode: Text.Wrap
        text: sw.swService ? sw.swService.errorText : ""
        font.family: sw._font(); font.pixelSize: 12
        color: sw.colors ? sw.colors.error : "#ff6b6b"
      }
      Text {
        visible: statusLine.dl
        width: parent.width
        elide: Text.ElideRight
        text: {
          if (!sw.swService) return ""
          if (sw.swService.authPaused) {
            var n = sw.swService.authFailedCount
            return "Steam login expired: " + n + " download" + (n !== 1 ? "s" : "") + " paused. Run  steamcmd +login "
              + (Config.steamUsername || "your_username") + " +quit"
          }
          var q = sw.swService.downloadQueueLength
          return (sw.swService.activeDownloadMessage || "Preparing download…") + (q > 1 ? "  ·  " + (q - 1) + " queued" : "")
        }
        font.family: sw._font(); font.pixelSize: 12
        color: sw.swService && sw.swService.authPaused ? (sw.colors ? sw.colors.error : "#ff6b6b") : sw._fg(0.75)
      }
      Rectangle {
        visible: statusLine.dl && !(sw.swService && sw.swService.authPaused)
        width: parent.width; height: 4; radius: 2
        color: sw._fg(0.12)
        readonly property real p: sw.swService && sw.swService.activeDownloadId
          ? (sw.swService.downloadProgress[sw.swService.activeDownloadId] || 0) : 0
        Rectangle {
          width: parent.width * Math.max(0.04, parent.p)
          height: parent.height; radius: 2
          color: sw.colors ? sw.colors.primary : "#f2f2f2"
          Behavior on width { NumberAnimation { duration: 200 } }
        }
      }
    }
    MButton {
      id: retry
      visible: !!sw.swService && sw.swService.authPaused
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      colors: sw.colors
      text: "Retry"
      onClicked: sw.swService.retryDownloads()
    }
  }

  // ── results ──
  GridView {
    id: grid
    anchors.top: statusLine.bottom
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
    readonly property int cols: Math.max(2, Math.round(width / 300))
    cellWidth: Math.floor(width / cols)
    cellHeight: Math.round((cellWidth - 14) * 10 / 16) + 14

    layer.enabled: sw._fx
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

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
      // fetch the next page while it's still ~1.5 screens away, so scrolling doesn't wait
      if (contentHeight > 0 && contentY + height >= contentHeight - Math.max(cellHeight * 1.5, height * 1.5)
          && sw.swService && sw.swService.hasMore && !sw.swService.loading)
        sw.swService.loadMore()
    }
    onContentYChanged: _maybeMore()
    onCountChanged: Qt.callLater(_maybeMore)

    delegate: Item {
      id: cell
      required property int index
      readonly property var wp: sw.swService ? sw.swService.results[index] : null
      readonly property bool installed: sw._installed(wp)
      readonly property bool busy: sw._busy(wp)
      width: grid.cellWidth
      height: grid.cellHeight


      Item {
        id: card
        anchors.fill: parent
        anchors.margins: 7
        scale: cellHover.hovered ? 1.03 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Item {
          id: content
          anchors.fill: parent
          visible: !sw._fx
          layer.enabled: sw._fx
          Rectangle {
            anchors.fill: parent
            color: sw.colors ? sw.colors.alpha(sw.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
            // soft pulse while the thumbnail is on its way
            SequentialAnimation on opacity {
              running: img.status === Image.Loading || img._blank || (!!cell.wp && img.source.toString() === "")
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
            // the small on-disk copy (see SteamWorkshopService.thumbSource); "" while it's made
            source: cell.wp && !_blank && sw.swService ? sw.swService.thumbSource(cell.wp.previewUrl) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 480
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            // a dropped connection shouldn't leave a blank card forever
            onStatusChanged: if (status === Image.Error && _tries < 2) { _tries++; _blank = true; retryImg.start() }
            Timer { id: retryImg; interval: 1200; onTriggered: img._blank = false }
            // the Workshop's own preview at full size (the cached copy is 480 px) once the cursor
            // rests on the card or the card is bigger than that; it stays once it has loaded
            Image {
              id: imgHi
              anchors.fill: parent
              readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
              property bool want: false
              source: want && cell.wp && HiRes.enabled ? cell.wp.previewUrl : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              sourceSize.width: Math.min(3840, Math.ceil(parent.width * dpr * 1.25 / 128) * 128)
              sourceSize.height: Math.min(2160, Math.ceil(parent.height * dpr * 1.25 / 128) * 128)
              opacity: status === Image.Ready ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
              Timer {
                interval: 350
                running: !imgHi.want && (cellHover.hovered || img.width * imgHi.dpr > 500)
                onTriggered: imgHi.want = true
              }
            }
          }
          // title on a soft gradient
          Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 64
            gradient: Gradient {
              GradientStop { position: 0; color: "transparent" }
              GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.7) }
            }
          }
          Text {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 10
            elide: Text.ElideRight
            text: cell.wp ? cell.wp.title : ""
            font.family: sw._font(); font.pixelSize: 12; font.weight: Font.Medium
            color: "white"
            opacity: cellHover.hovered ? 0 : 0.92
            Behavior on opacity { NumberAnimation { duration: 140 } }
          }
        }
        Rectangle { id: mask; anchors.fill: parent; radius: sw.colors ? sw.colors.radiusThumb : 12; visible: false; layer.enabled: true }
        MultiEffect {
          visible: sw._fx
          anchors.fill: parent
          source: content
          maskEnabled: true
          maskSource: mask
        }

        Rectangle {
          anchors.fill: parent
          anchors.margins: -3
          radius: mask.radius + 3
          color: "transparent"
          border.width: cell.installed ? 2 : 0
          border.color: sw.colors ? sw.colors.alpha(sw.colors.tertiary, 0.9) : "#f2f2f2"
        }

        // stats
        Row {
          anchors.right: parent.right; anchors.top: parent.top
          anchors.margins: 8
          spacing: 4
          Repeater {
            model: cell.wp ? [{ i: "\u{f0899}", t: sw._formatCount(cell.wp.subscriptions) },
                              { i: "\u{f02d1}", t: sw._formatCount(cell.wp.favorited) }] : []
            Rectangle {
              required property var modelData
              width: statRow.implicitWidth + 12; height: 20; radius: 10
              color: sw.colors ? sw.colors.alpha(sw.colors.surface, 0.75) : "#c0131315"
              Row {
                id: statRow
                anchors.centerIn: parent
                spacing: 4
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  text: parent.parent.modelData.i
                  font.family: sw.colors ? sw.colors.iconFont : "Symbols Nerd Font"; font.pixelSize: 10
                  color: sw._fg(0.7)
                }
                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  text: parent.parent.modelData.t
                  font.family: sw._font(); font.pixelSize: 10; font.weight: Font.Medium
                  color: sw._fg(0.85)
                }
              }
            }
          }
        }
        // installed tick
        Rectangle {
          visible: cell.installed
          anchors.left: parent.left; anchors.top: parent.top
          anchors.margins: 8
          width: 22; height: 22; radius: 11
          color: sw.colors ? sw.colors.alpha(sw.colors.surface, 0.75) : "#c0131315"
          Text {
            anchors.centerIn: parent
            text: "\u{f012c}"
            font.family: sw.colors ? sw.colors.iconFont : "Symbols Nerd Font"
            font.pixelSize: 13
            color: sw.colors ? sw.colors.tertiary : "#f2f2f2"
          }
        }
        // queued / downloading pill
        Rectangle {
          visible: cell.busy
          anchors.left: parent.left; anchors.top: parent.top
          anchors.margins: 8
          width: busyText.implicitWidth + 14; height: 22; radius: 11
          color: sw.colors ? sw.colors.alpha(sw.colors.primary, 0.85) : "#f2f2f2"
          Text {
            id: busyText
            anchors.centerIn: parent
            text: sw._status(cell.wp) === "queued" ? "Queued" : "Downloading"
            font.family: sw._font(); font.pixelSize: 10; font.weight: Font.DemiBold
            color: sw.colors ? sw.colors.primaryText : "#111"
          }
        }

        // hover actions
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 10
          spacing: 6
          opacity: cellHover.hovered ? 1 : 0
          visible: opacity > 0.01
          Behavior on opacity { NumberAnimation { duration: 140 } }
          MButton {
            colors: sw.colors; width: 34; icon: "\u{f0eb}"
            onClicked: sw._previewWp = cell.wp
          }
          MButton {
            colors: sw.colors
            primary: !cell.installed && !cell.busy
            enabled: !cell.installed && !cell.busy
            icon: cell.installed ? "\u{f012c}" : "\u{f01da}"
            text: cell.installed ? "Installed" : cell.busy ? "Working…" : "Install"
            onClicked: sw._install(cell.wp)
          }
        }
      }
      HoverHandler { id: cellHover }
      TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: sw._previewWp = cell.wp
      }
    }

    footer: Item {
      width: grid.width
      height: sw.swService && sw.swService.loading && resultsModel.count > 0 ? 56 : 0
      Text {
        anchors.centerIn: parent
        visible: parent.height > 0
        text: "Loading more…"
        font.family: sw._font(); font.pixelSize: 12
        color: sw._fg(0.5)
      }
    }
  }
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
    visible: !!sw.swService && resultsModel.count === 0 && sw.swService.errorText === ""
    text: sw.swService && sw.swService.loading ? "Searching…" : "Nothing found. Try another search or fewer filters."
    font.family: sw._font(); font.pixelSize: 13
    color: sw._fg(0.45)
  }

  // ── preview overlay ──
  Rectangle {
    id: preview
    anchors.fill: parent
    anchors.margins: -24
    radius: sw.colors ? sw.colors.radiusPanel : 18
    color: sw.colors ? sw.colors.alpha(sw.colors.surfaceContainer, 0.97) : "#f8201f21"
    opacity: sw._previewWp ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    z: 10

    property var wp: null
    Connections { target: sw; function on_PreviewWpChanged() { if (sw._previewWp) preview.wp = sw._previewWp } }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onClicked: sw._previewWp = null
      onWheel: function(w) { w.accepted = true }
    }

    Image {
      id: pvImg
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
      anchors.bottom: info.top
      anchors.margins: 24
      fillMode: Image.PreserveAspectFit
      source: preview.wp ? preview.wp.previewUrl : ""
      asynchronous: true
    }

    Column {
      id: info
      anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
      anchors.margins: 24
      spacing: 10

      Text {
        width: parent.width
        elide: Text.ElideRight
        text: preview.wp ? preview.wp.title : ""
        font.family: sw._font(); font.pixelSize: 17; font.weight: Font.DemiBold
        color: sw._fg(1)
      }
      Text {
        visible: text !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
        text: preview.wp ? preview.wp.description : ""
        font.family: sw._font(); font.pixelSize: 12
        color: sw._fg(0.6)
      }
      Item {
        width: parent.width
        height: 36
        Flow {
          anchors.left: parent.left
          anchors.right: actions.left
          anchors.rightMargin: 16
          anchors.verticalCenter: parent.verticalCenter
          spacing: 6
          Repeater {
            model: preview.wp ? ["\u{f0899}  " + sw._formatCount(preview.wp.subscriptions),
                                 "\u{f02d1}  " + sw._formatCount(preview.wp.favorited),
                                 sw._formatSize(preview.wp.fileSize)].concat(preview.wp.tags || []).filter(s => !!s) : []
            Rectangle {
              required property string modelData
              width: t.implicitWidth + 18; height: 26; radius: 13
              color: sw._fg(0.07)
              Text {
                id: t
                anchors.centerIn: parent
                text: parent.modelData
                font.family: sw._font(); font.pixelSize: 11; font.weight: Font.Medium
                color: sw._fg(0.8)
              }
            }
          }
        }
        Row {
          id: actions
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 8
          MButton { colors: sw.colors; text: "Close"; onClicked: sw._previewWp = null }
          MButton {
            colors: sw.colors
            primary: !sw._installed(preview.wp) && !sw._busy(preview.wp)
            enabled: !sw._installed(preview.wp) && !sw._busy(preview.wp)
            icon: sw._installed(preview.wp) ? "\u{f012c}" : "\u{f01da}"
            text: sw._installLabel(preview.wp)
            onClicked: sw._install(preview.wp)
          }
        }
      }
    }
  }
}
