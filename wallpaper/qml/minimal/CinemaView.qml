pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// The big screen (minimalUi.view "cinema"): most of the room is one large 16:9 stage
// showing the selected wallpaper at high quality, its name and a little metadata under it,
// and a filmstrip of small cards along the bottom with the selection centred.
// One-dimensional: every arrow steps previous / next, page keys jump 10.
//
// The stage keeps two Image layers. A new picture loads into the hidden one and only
// crossfades in once it is Ready, so holding an arrow never flashes an empty stage. The
// thumb is shown at once; the full-resolution file (static pictures) follows after the
// selection has rested ~120 ms.
WallView {
  id: cv

  // ── layout ──
  readonly property int stripCardHeight: Math.round(Math.max(70, Math.min(180, opt("strip", 110))))
  readonly property int stripCardWidth: Math.round(stripCardHeight * 16 / 9)
  readonly property int stripSpacing: 12
  readonly property int stripPad: 10                      // room for the ring above/below
  readonly property int stripHeight: stripCardHeight + 2 * stripPad
  readonly property int infoHeight: 58
  readonly property int gap: 16
  readonly property int sideMargin: 48
  readonly property real stageHeight: Math.max(90, Math.min(
    (availWidth - 2 * sideMargin) * 9 / 16,
    availHeight - infoHeight - stripHeight - 2 * gap - 24))
  readonly property real stageWidth: Math.round(stageHeight * 16 / 9)
  readonly property real _radius: colors ? Math.max(colors.radiusThumb, 14) : 16

  implicitWidth: availWidth
  implicitHeight: availHeight
  framed: false
  navHint: "←→ ↑↓ browse · PgUp/PgDn ±10 · click the screen to apply"
  busy: scrollAnim.running
  cardRadius: _radius

  // ── keyboard ──
  function navigate(key) {
    if (count <= 0) return true
    keyboardNav = true
    const i = currentIndex < 0 ? 0 : currentIndex
    let n = i
    switch (key) {
    case "left": case "up": n = i - 1; break
    case "right": case "down": n = i + 1; break
    case "pageup": n = i - 10; break
    case "pagedown": n = i + 10; break
    case "home": n = 0; break
    case "end": n = count - 1; break
    default: return false
    }
    n = Math.max(0, Math.min(count - 1, n))
    if (currentIndex < 0) n = 0
    currentIndex = n
    return true
  }

  function positionAt(idx) { centre(idx, false) }

  // contentX that centres strip card idx (the margins let the ends centre too)
  function _xFor(idx) {
    return strip.originX + idx * (stripCardWidth + stripSpacing) + stripCardWidth / 2 - strip.width / 2
  }
  function centre(idx, animate) {
    if (idx < 0 || idx >= count) return
    const x = _xFor(idx)
    if (!animate) { scrollAnim.stop(); strip.contentX = x; return }
    if (scrollAnim.running && scrollAnim.to === x) return
    scrollAnim.stop()
    scrollAnim.to = x
    scrollAnim.start()
  }
  onCurrentIndexChanged: centre(currentIndex, true)
  onCountChanged: {
    if (count > 0 && currentIndex >= count) currentIndex = count - 1
    if (currentIndex >= 0) Qt.callLater(function() { cv.positionAt(Math.min(cv.currentIndex, cv.count - 1)) })
  }
  onStripCardWidthChanged: if (currentIndex >= 0) Qt.callLater(function() { cv.positionAt(cv.currentIndex) })
  onWidthChanged: if (currentIndex >= 0) positionAt(currentIndex)

  // ── the selected item, refreshed on any model change (filter / sort / data) ──
  property int _rev: 0
  Connections {
    target: cv.model
    ignoreUnknownSignals: true
    function onRowsInserted() { cv._rev++ }
    function onRowsRemoved() { cv._rev++ }
    function onRowsMoved() { cv._rev++ }
    function onDataChanged() { cv._rev++ }
    function onModelReset() { cv._rev++ }
  }
  readonly property var stageItem: {
    void _rev
    return (model && currentIndex >= 0 && currentIndex < count) ? model.get(currentIndex) : null
  }
  onStageItemChanged: _select()
  Component.onCompleted: _select()

  // ── stage loading: two layers, fade in only when Ready ──
  property Image _front: null
  property Image _pending: null
  property string _key: ""
  // the stage's real pixel width (HiDPI screens included): a 1440p picture shows at 1440p
  readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
  readonly property int _fullWidth: Math.min(7680, Math.max(640, Math.round(stageWidth * _dpr)))

  function _keyOf(m) { return m ? (m.weId || m.path || m.name || "") : "" }
  function _thumbUrl(m) { return m && m.thumb ? ImageService.fileUrl(m.thumb) : "" }
  // a picture's own file; a video's / scene's full-size still once HiRes has it ("" until then)
  function _fullUrl(m) {
    if (!m) return ""
    if (m.type === "static") return m.path ? ImageService.fileUrl(m.path) : ""
    return String(HiRes.source(m))
  }
  Connections {
    target: HiRes
    function onStillsChanged() { if (cv.stageItem && cv.stageItem.type !== "static" && cv._fullUrl(cv.stageItem) !== "") fullTimer.restart() }
  }

  function _select() {
    const m = stageItem
    const key = _keyOf(m)
    if (key === _key) return
    _key = key
    fullTimer.stop()
    if (!m) return
    _request(_thumbUrl(m), 640)
    if (_fullUrl(m) !== "") fullTimer.restart()      // (a still not here yet asks for it; onStillsChanged follows)
  }

  function _request(url, w) {
    if (!url) return
    if (fadeAnim.running) fadeAnim.complete()
    const p = _front === layerA ? layerB : layerA
    if (_front && String(_front.source) === url && _front.sourceSize.width === w) {
      // already showing it: drop whatever was still loading underneath
      _pending = null
      p.opacity = 0
      return
    }
    _pending = p
    p.opacity = 0
    const same = String(p.source) === url && p.sourceSize.width === w
    p.sourceSize.width = w
    if (!same) p.source = url
    else if (p.status === Image.Ready) Qt.callLater(function() { cv._ready(p) })
  }

  function _ready(p) {
    if (p !== _pending || p.status !== Image.Ready) return
    _pending = null
    _front = p                 // on top from now on; fades in over the old picture
    fadeAnim.stop()
    fadeAnim.target = p
    fadeAnim.from = 0
    fadeAnim.to = 1
    fadeAnim.start()
  }

  Timer {
    id: fullTimer
    interval: 120
    onTriggered: {
      const m = cv.stageItem
      const url = cv._fullUrl(m)
      if (url) {
        cv._request(url, cv._fullWidth)
        if (m.type === "static") FileMetadataService.probeIfNeeded(cv._metaKey, m.path, "image")
      }
    }
  }
  // the stage grew (strip slider, window): load the full picture at the new size
  on_FullWidthChanged: if (_fullUrl(stageItem) !== "") fullTimer.restart()

  NumberAnimation { id: fadeAnim; property: "opacity"; duration: 250; easing.type: Easing.InOutQuad }

  // ── metadata line ──
  readonly property string _metaKey: !stageItem ? "" : (stageItem.weId ? stageItem.weId
    : (stageItem.thumb ? ImageService.thumbKey(stageItem.thumb, stageItem.name) : stageItem.name))
  property int _metaRev: 0
  Connections {
    target: FileMetadataService
    function onMetadataReady(key) { if (key === cv._metaKey) cv._metaRev++ }
  }
  readonly property string resolutionText: {
    void _metaRev
    const m = stageItem
    if (!m) return ""
    const meta = _metaKey ? FileMetadataService.getMetadata(_metaKey) : null
    if (meta && meta.width > 0) return meta.width + " × " + meta.height
    // a non-scalable image is never decoded larger than it is: smaller than asked = native
    const f = _front
    if (m.type === "static" && f && String(f.source) === _fullUrl(m) && f.status === Image.Ready
        && f.implicitWidth > 0 && f.implicitWidth < f.sourceSize.width)
      return Math.round(f.implicitWidth) + " × " + Math.round(f.implicitHeight)
    return ""
  }
  readonly property string typeLabel: !stageItem ? "" : stageItem.type === "we" ? "Wallpaper Engine"
    : (stageItem.type === "video" || stageItem.videoFile) ? "Video" : "Picture"
  readonly property bool stageApplied: isApplied(stageItem)
  readonly property bool stageFavourite: {
    if (!service || !stageItem) return false
    void service.favouritesDb
    return service.isFavourite(stageItem.name, stageItem.weId)
  }
  readonly property string metaText: {
    const m = stageItem
    if (!m) return ""
    const p = []
    if (resolutionText) p.push(resolutionText)
    const n = m.applyCount || 0
    p.push(n > 0 ? ("applied " + n + (n === 1 ? " time" : " times")) : "never applied")
    return p.join("   ·   ")
  }

  // ── layout column, centred vertically ──
  Item {
    id: column
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width
    height: cv.stageHeight + cv.gap + cv.infoHeight + cv.gap + cv.stripHeight

    // ── stage ──
    Item {
      id: stage
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      width: cv.stageWidth
      height: cv.stageHeight
      opacity: cv.liftedIndex >= 0 && cv.liftedIndex === cv.currentIndex ? 0 : 1
      visible: cv.count > 0

      // soft shadow (GPU) / a faint outline (software)
      RectangularShadow {
        visible: cv.fx
        anchors.fill: parent
        radius: cv._radius
        offset.y: 10
        blur: 42
        spread: 2
        color: Qt.rgba(0, 0, 0, 0.55)
      }
      Rectangle {
        visible: !cv.fx
        anchors.fill: parent
        anchors.margins: -2
        radius: cv._radius + 2
        color: Qt.rgba(0, 0, 0, 0.35)
      }

      Item {
        id: screen
        anchors.fill: parent
        clip: !cv.fx
        layer.enabled: cv.fx
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: screenMask
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
        }

        Rectangle {
          anchors.fill: parent
          color: cv.colors ? cv.colors.surfaceContainer : "#1e1e20"
        }
        Image {
          id: layerA
          anchors.fill: parent
          z: cv._front === layerA ? 2 : 1
          opacity: 0
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          cache: false
          smooth: true
          mipmap: true
          onStatusChanged: {
            if (status === Image.Ready) cv._ready(layerA)
            else if (status === Image.Error && cv._pending === layerA) cv._pending = null
          }
        }
        Image {
          id: layerB
          anchors.fill: parent
          z: cv._front === layerB ? 2 : 1
          opacity: 0
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          cache: false
          smooth: true
          mipmap: true
          onStatusChanged: {
            if (status === Image.Ready) cv._ready(layerB)
            else if (status === Image.Error && cv._pending === layerB) cv._pending = null
          }
        }
        // a gentle sheen on hover: the screen is a button
        Rectangle {
          anchors.fill: parent
          z: 3
          color: "white"
          opacity: stageMouse.containsMouse ? 0.05 : 0
          Behavior on opacity { NumberAnimation { duration: 160 } }
        }
      }
      Rectangle {
        id: screenMask
        anchors.fill: parent
        radius: cv._radius
        visible: false
        layer.enabled: true
      }

      // applied-now ring (tertiary)
      Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        radius: cv._radius + 4
        color: "transparent"
        visible: cv.stageApplied
        border.width: 2
        border.color: cv.colors ? cv.colors.alpha(cv.colors.tertiary, 0.9) : "#ab9872"
      }

      ThumbBadges {
        anchors.fill: parent
        inset: 14
        colors: cv.colors
        kind: cv.kindOf(cv.stageItem)
        favourite: cv.stageFavourite
        applied: cv.stageApplied
      }

      MouseArea {
        id: stageMouse
        objectName: "card-" + cv.currentIndex   // WallView.cardRect(): the flip lifts the stage
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(mouse) { if (cv.currentIndex >= 0) cv.click(stageMouse, mouse, cv.currentIndex) }
      }
    }

    // ── caption: name, type pill, metadata ──
    Item {
      id: info
      anchors.top: stage.bottom
      anchors.topMargin: cv.gap
      anchors.horizontalCenter: parent.horizontalCenter
      width: cv.stageWidth
      height: cv.infoHeight
      visible: !!cv.stageItem

      Row {
        id: titleRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        spacing: 10
        height: 28

        Text {
          id: nameText
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(implicitWidth, info.width - typePill.width - 40)
          elide: Text.ElideMiddle
          text: cv.stageItem ? (cv.stageItem.name || "").replace(/\.[^.\/]+$/, "") : ""
          font.family: cv.colors ? cv.colors.font : "monospace"
          font.pixelSize: 20
          font.weight: Font.DemiBold
          color: cv.colors ? cv.colors.surfaceText : "#eee"
          style: Text.Raised
          styleColor: Qt.rgba(0, 0, 0, 0.35)
        }
        Rectangle {
          id: typePill
          anchors.verticalCenter: parent.verticalCenter
          width: typeText.implicitWidth + 18
          height: 22
          radius: 11
          color: cv.colors ? cv.colors.alpha(cv.colors.primary, 0.18) : "#33445566"
          border.width: 1
          border.color: cv.colors ? cv.colors.alpha(cv.colors.primary, 0.45) : "#556"
          Text {
            id: typeText
            anchors.centerIn: parent
            text: cv.typeLabel
            font.family: cv.colors ? cv.colors.font : "monospace"
            font.pixelSize: 11
            font.weight: Font.Bold
            color: cv.colors ? cv.colors.primary : "#9499b2"
          }
        }
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: titleRow.bottom
        anchors.topMargin: 8
        spacing: 12
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: cv.metaText
          font.family: cv.colors ? cv.colors.font : "monospace"
          font.pixelSize: 13
          color: cv.colors ? cv.colors.alpha(cv.colors.surfaceText, 0.7) : "#bbb"
          style: Text.Raised
          styleColor: Qt.rgba(0, 0, 0, 0.3)
        }
        Rectangle {
          visible: cv.stageApplied
          anchors.verticalCenter: parent.verticalCenter
          width: appliedText.implicitWidth + 18
          height: 20
          radius: 10
          color: cv.colors ? cv.colors.tertiary : "#ab9872"
          Text {
            id: appliedText
            anchors.centerIn: parent
            text: "applied now"
            font.family: cv.colors ? cv.colors.font : "monospace"
            font.pixelSize: 11
            font.weight: Font.Bold
            color: cv.colors ? cv.colors.surface : "#131315"
          }
        }
      }
    }

    // ── filmstrip ──
    Item {
      id: stripBox
      anchors.top: info.bottom
      anchors.topMargin: cv.gap
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.min(parent.width, Math.max(cv.stageWidth + 2 * cv.stripCardWidth, parent.width * 0.85))
      height: cv.stripHeight
      layer.enabled: cv.fx
      layer.effect: EdgeFade { fade: Math.min(260, stripBox.width * 0.16) }
      clip: !cv.fx

      ListView {
        id: strip
        anchors.fill: parent
        orientation: ListView.Horizontal
        model: cv.model
        spacing: cv.stripSpacing
        leftMargin: Math.max(0, (width - cv.stripCardWidth) / 2)
        rightMargin: leftMargin
        cacheBuffer: cv.stripCardWidth * 4
        interactive: false              // the selection drives the scroll
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        boundsBehavior: Flickable.StopAtBounds
        clip: false

        NumberAnimation { id: scrollAnim; target: strip; property: "contentX"; duration: 220; easing.type: Easing.OutCubic }

        delegate: Item {
          id: cell
          required property int index
          required property var model
          width: cv.stripCardWidth
          height: strip.height

          readonly property bool selected: cv.currentIndex === index
          readonly property bool isCurrent: cv.isApplied(model)
          z: selected ? 2 : 1

          Item {
            id: card
            anchors.centerIn: parent
            width: cv.stripCardWidth
            height: cv.stripCardHeight
            opacity: cv.liftedIndex === cell.index ? 0 : 1
            scale: cell.selected ? 1.0 : 0.88
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Rectangle {
              id: frame
              anchors.fill: parent
              radius: cv.colors ? cv.colors.radiusThumb : 10
              color: cv.colors ? cv.colors.alpha(cv.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
            }
            WallThumb {
              id: img
              anchors.fill: parent
              item: cell.model
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
              sourceSize.width: cv.stripCardHeight > 120 ? 640 : 320
              visible: !cv.fx
              layer.enabled: cv.fx
            }
            Rectangle {
              id: imgMask
              anchors.fill: parent
              radius: frame.radius
              visible: false
              layer.enabled: true
            }
            MultiEffect {
              visible: cv.fx
              anchors.fill: parent
              source: img
              maskEnabled: true
              maskSource: imgMask
              opacity: img.status === Image.Ready ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: 180 } }
            }
            Rectangle {
              anchors.fill: parent
              radius: frame.radius
              color: "black"
              opacity: cell.selected ? 0 : 0.45
              Behavior on opacity { NumberAnimation { duration: 180 } }
            }
            Rectangle {
              anchors.fill: parent
              anchors.margins: -3
              radius: frame.radius + 3
              color: "transparent"
              border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
              border.color: !cv.colors ? "#9499b2"
                : cell.selected ? cv.colors.primary
                : cv.colors.alpha(cv.colors.tertiary, 0.9)
            }
            ThumbBadges {
              anchors.fill: parent
              inset: 5
              colors: cv.colors
              kind: cv.kindOf(cell.model)
              favourite: cv.isFavourite(cell.model)
              applied: cell.isCurrent
            }
          }

          // click selects; clicking the selected card applies; right click flips
          MouseArea {
            id: cellMouse
            // the stage (earlier in the tree) wins cardRect() for the selected index
            objectName: "card-" + cell.index
            anchors.fill: card
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(mouse) {
              if (mouse.button === Qt.LeftButton && !cell.selected) {
                cv.keyboardNav = false
                cv.currentIndex = cell.index
              } else {
                cv.click(cellMouse, mouse, cell.index)
              }
            }
          }
        }
      }
    }
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (cv.count === 0) return
      cv.currentIndex = Math.max(0, Math.min(cv.count - 1, (cv.currentIndex < 0 ? 0 : cv.currentIndex + n)))
    }
  }
}
