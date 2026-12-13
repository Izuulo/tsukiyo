pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// Scrollable wallpaper grid whose top and bottom edges fade out (minimalUi.view "grid").
// Selection follows hover and the keyboard; the scene owns apply/close. See WallView.
WallView {
  id: wg

  readonly property int columns: cfg ? cfg.grid.columns : 5
  readonly property int thumbHeight: cfg ? cfg.grid.thumbHeight : 180
  property real fade: 72            // px of fade at top and bottom
  readonly property real _cell: Math.round(thumbHeight * 16 / 9) + 14
  implicitWidth: Math.min(availWidth, columns * _cell)
  // about four and a half rows, so the desktop stays visible around the card
  implicitHeight: Math.min(availHeight, Math.round(4.4 * (thumbHeight + 14)))
  navHint: ""
  busy: grid.moving

  function navigate(key) {
    var n = L.gridNav(currentIndex, key, columns, count)
    if (n >= 0) { currentIndex = n; ensureVisible(n) }
    return true
  }

  // Scroll just enough that the selected row sits clear of the faded edges.
  // Works from the running animation's target so held keys don't stutter.
  function ensureVisible(idx) {
    if (idx < 0) return
    keyboardNav = true
    var row = Math.floor(idx / columns)
    var top = grid.originY + row * grid.cellHeight
    var bottom = top + grid.cellHeight
    var pad = fade * 0.8
    var cur = scrollAnim.running ? scrollAnim.to : grid.contentY
    var target = cur
    if (top - pad < cur) target = top - pad
    else if (bottom + pad > cur + grid.height) target = bottom + pad - grid.height
    target = Math.max(grid._minY, Math.min(grid._maxY, target))
    wheelAnim.stop()
    if (target !== cur) { scrollAnim.to = target; scrollAnim.restart() }
  }

  function positionAt(idx) {
    if (idx < 0) return
    grid.positionViewAtIndex(idx, GridView.Center)
  }

  Item {
    id: content
    anchors.fill: parent
    clip: !wg.fx                      // the fade layer bounds it with fx
    layer.enabled: wg.fx
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

    GridView {
      id: grid
      anchors.fill: parent
      model: wg.model
      cellWidth: Math.floor(width / wg.columns)
      cellHeight: Math.round((cellWidth - 14) * 9 / 16) + 14
      topMargin: wg.fade * 0.6
      bottomMargin: wg.fade * 0.6
      cacheBuffer: cellHeight * 4
      boundsBehavior: Flickable.StopAtBounds
      flickDeceleration: 3000
      maximumFlickVelocity: 12000
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: false
      clip: false

      NumberAnimation { id: scrollAnim; target: grid; property: "contentY"; duration: 220; easing.type: Easing.OutCubic }

      // Faster wheel than Flickable's default: one notch = two rows, glided; notches that
      // arrive mid-glide add to the target so a quick spin covers many rows.
      // Only real touchpads use pixelDelta (2.5x): on Wayland Qt fills pixelDelta for
      // high-res mouse wheels too, which made mouse scrolling crawl.
      // originY moves when the model changes while scrolled, so both ends follow it
      readonly property real _minY: originY - topMargin
      readonly property real _maxY: Math.max(_minY, contentHeight - height + bottomMargin + originY)
      property real _wheelTarget: 0
      NumberAnimation { id: wheelAnim; target: grid; property: "contentY"; duration: 160; easing.type: Easing.OutQuad }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(ev) {
          var dy
          if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
            wheelAnim.stop()
            grid.contentY = Math.max(grid._minY, Math.min(grid._maxY, grid.contentY - ev.pixelDelta.y * 2.5))
            return
          }
          dy = -ev.angleDelta.y / 120 * grid.cellHeight * 2
          var from = wheelAnim.running ? grid._wheelTarget : grid.contentY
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

        readonly property bool selected: wg.currentIndex === index
        readonly property bool isCurrent: wg.isApplied(model)

        Item {
          id: card
          anchors.fill: parent
          anchors.margins: 7
          opacity: wg.liftedIndex === cell.index ? 0 : 1
          scale: cell.selected ? 1.04 : 1.0
          Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          z: cell.selected ? 2 : 1

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: wg.colors ? wg.colors.radiusThumb : 12
            color: wg.colors ? wg.colors.alpha(wg.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
          }

          Image {
            id: img
            anchors.fill: parent
            source: cell.model.thumb ? ImageService.fileUrl(cell.model.thumb) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: 480
            sourceSize.height: 270
            visible: !wg.fx
            layer.enabled: wg.fx
          }
          Rectangle {
            id: imgMask
            anchors.fill: parent
            radius: frame.radius
            visible: false
            layer.enabled: true
          }
          MultiEffect {
            visible: wg.fx
            anchors.fill: parent
            source: img
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // ring: selected = primary, applied = tertiary dashed-ish (thinner, always on)
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: frame.radius + 3
            color: "transparent"
            border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
            border.color: !wg.colors ? "#9499b2"
              : cell.selected ? wg.colors.primary
              : wg.colors.alpha(wg.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            colors: wg.colors
            kind: wg.kindOf(cell.model)
            favourite: wg.isFavourite(cell.model)
            applied: cell.isCurrent
          }
        }

        MouseArea {
          id: cellMouse
          objectName: "card-" + cell.index   // WallView.cardRect() finds it
          anchors.fill: parent
          anchors.margins: 7
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onContainsMouseChanged: if (containsMouse) wg.hoverSelect(cellMouse, cellMouse.mouseX, cellMouse.mouseY, cell.index)
          onPositionChanged: function(mouse) { wg.hoverSelect(cellMouse, mouse.x, mouse.y, cell.index) }
          onClicked: function(mouse) { wg.click(cellMouse, mouse, cell.index) }
        }
      }
    }
  }

  // vertical alpha mask: transparent -> opaque over `fade` px at both ends
  Item {
    id: fadeMask
    anchors.fill: parent
    layer.enabled: true
    visible: false
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: Math.min(0.45, wg.fade / Math.max(1, wg.height)); color: "white" }
        GradientStop { position: Math.max(0.55, 1 - wg.fade / Math.max(1, wg.height)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }
}
