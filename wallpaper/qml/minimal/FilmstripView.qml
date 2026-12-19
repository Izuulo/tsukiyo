pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// One horizontal row of large 16:9 cards whose left and right edges fade out
// (minimalUi.view "filmstrip"). The selected card sits in the middle, a little larger
// and brighter than its dimmed neighbours; its name is captioned under the strip.
// currentIndex (WallView) is the only selection: the strip just scrolls to centre it.
WallView {
  id: fv

  readonly property int cardHeight: Math.round(Math.min(320, availHeight * 0.4))
  readonly property int cardWidth: Math.round(cardHeight * 16 / 9)
  readonly property int spacing: 16
  // neighbours are drawn at `small`, the selection at `big`; cells are laid out at the
  // small size and the cards either side are pushed out by the difference, so every
  // gap stays `spacing` wide
  readonly property real small: 0.9
  readonly property real big: 1.06
  readonly property int cellWidth: Math.round(cardWidth * small)
  readonly property real _push: (big - small) * cardWidth / 2
  readonly property int pad: 22         // room above/below for the scaled card + ring
  readonly property int captionHeight: 30
  property real fade: Math.min(320, width * 0.2)    // px at left and right that blur, then fade out
  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, cardHeight + 2 * pad + captionHeight)
  framed: true
  navHint: "←→ browse"
  busy: scrollAnim.running

  function navigate(key) {
    const n = L.rowNav(currentIndex, key, count)
    if (n >= 0) { currentIndex = n; centre(n, true) }
    return true
  }

  function positionAt(idx) { centre(idx, false) }

  // contentX that puts card idx in the middle (margins let the ends centre too)
  function _xFor(idx) {
    return strip.originX + idx * (cellWidth + spacing) + cellWidth / 2 - strip.width / 2
  }
  function centre(idx, animate) {
    if (idx < 0 || idx >= count) return
    const x = _xFor(idx)
    scrollAnim.stop()
    if (!animate) { strip.contentX = x; return }
    keyboardNav = true
    scrollAnim.to = x
    scrollAnim.start()
  }
  // the model changing (filter/sort) moves cards under a fixed contentX: re-centre
  onCountChanged: if (currentIndex >= 0) Qt.callLater(function() { fv.positionAt(Math.min(fv.currentIndex, fv.count - 1)) })
  onWidthChanged: if (currentIndex >= 0) positionAt(currentIndex)

  Item {
    id: content
    // soft ends: the strip blurs, then fades out, towards both sides (GPU path)
    layer.enabled: fv.fx
    layer.effect: EdgeFade { fade: fv.fade }
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: fv.cardHeight + 2 * fv.pad
    clip: !fv.fx                      // the mask layer clips on the GPU path

    ListView {
      id: strip
      anchors.fill: parent
      orientation: ListView.Horizontal
      model: fv.model
      spacing: fv.spacing
      // half a strip of slack at each end so the first and last cards can centre
      leftMargin: Math.max(0, (width - fv.cellWidth) / 2)
      rightMargin: leftMargin
      cacheBuffer: fv.cellWidth * 2
      interactive: false              // the selection drives the scroll, never a drag
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: false
      currentIndex: fv.currentIndex   // display only; never written back
      boundsBehavior: Flickable.StopAtBounds
      clip: false

      NumberAnimation { id: scrollAnim; target: strip; property: "contentX"; duration: 240; easing.type: Easing.OutCubic }


      delegate: Item {
        id: cell
        required property int index
        required property var model
        width: fv.cellWidth
        height: strip.height

        readonly property bool selected: fv.currentIndex === index
        readonly property bool isCurrent: fv.isApplied(model)
        z: selected ? 2 : 1

        Item {
          id: card
          width: fv.cardWidth
          opacity: fv.liftedIndex === cell.index ? 0 : 1
          height: fv.cardHeight
          anchors.centerIn: parent
          anchors.horizontalCenterOffset: fv.currentIndex < 0 || cell.selected ? 0
            : (cell.index < fv.currentIndex ? -fv._push : fv._push)
          Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
          scale: cell.selected ? fv.big : fv.small
          Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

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
            sourceSize.width: 640
            sourceSize.height: 360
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

          // neighbours are dimmed; the selection is shown at full brightness
          Rectangle {
            anchors.fill: parent
            radius: frame.radius
            color: "black"
            opacity: cell.selected ? 0 : 0.42
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // ring: selected = primary, applied = tertiary (thinner, always on)
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: frame.radius + 3
            color: "transparent"
            border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
            border.color: !fv.colors ? "#9499b2"
              : cell.selected ? fv.colors.primary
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
          objectName: "card-" + cell.index   // WallView.cardRect() finds it
          anchors.fill: card
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onContainsMouseChanged: if (containsMouse) fv.hoverSelect(cellMouse, cellMouse.mouseX, cellMouse.mouseY, cell.index)
          onPositionChanged: function(mouse) { fv.hoverSelect(cellMouse, mouse.x, mouse.y, cell.index) }
          onClicked: function(mouse) { fv.click(cellMouse, mouse, cell.index) }
        }
      }
    }
  }

  // name of the selected wallpaper
  Text {
    anchors.top: content.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - 2 * fv.fade, fv.cardWidth * 1.4)
    height: fv.captionHeight
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideMiddle
    text: fv.currentItem ? (fv.currentItem.name || "") : ""
    font.family: fv.colors ? fv.colors.font : "monospace"
    font.pixelSize: 14
    font.weight: Font.Medium
    color: fv.colors ? fv.colors.alpha(fv.colors.surfaceText, 0.85) : "#ddd"
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (fv.count === 0) return
      const i = Math.max(0, Math.min(fv.count - 1, (fv.currentIndex < 0 ? 0 : fv.currentIndex + n)))
      if (i !== fv.currentIndex) { fv.currentIndex = i; fv.centre(i, true) }
    }
  }
}
