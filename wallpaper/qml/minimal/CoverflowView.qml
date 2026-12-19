pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// Coverflow of slanted cards (minimalUi.view "coverflow"): the selected card sits in the
// middle at full size, neighbours shrink, dim and tuck in behind it toward the sides.
// Floats straight over the desktop, no card or backdrop behind it.
// Every slot has a fixed width; cards only change scale/opacity as a continuous function
// of their distance to the centre, so one contentX animation moves the whole strip.
// Selection follows keys, wheel and clicks (left click on a side card brings it to the
// centre, on the centre card applies); hover does not select, it would make the strip
// walk under a resting cursor. See WallView.
WallView {
  id: cv

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, 520)
  framed: false
  navHint: "←→ browse"
  busy: list.moving || scrollAnim.running

  // ── geometry ──
  readonly property real captionH: 44
  readonly property real stripH: Math.max(120, height - captionH)
  readonly property real skew: -0.22           // x shear per px of height ("/" lean)
  // centre card: as tall as the strip allows, but never wider than ~55% of the view
  readonly property real cardH: Math.round(Math.max(60, Math.min(stripH - 36, width * 0.5 * 9 / 16)))
  readonly property real cardW: Math.round(cardH * 16 / 9)
  readonly property real lean: Math.abs(skew) * cardH / 2    // how far the corners stick out
  readonly property real slotW: Math.round(cardW * 0.44)     // scroll step = one card
  readonly property real sideBase: 0.6                       // scale of the first neighbour
  readonly property real radius: colors ? Math.max(4, colors.radiusThumb * 0.6) : 8
  cardRadius: radius
  cardShape: "slant"
  cardSlant: Math.abs(skew)

  // ── navigation ──
  function navigate(key) {
    const n = L.rowNav(currentIndex, key, count)
    keyboardNav = true
    if (n >= 0) currentIndex = n   // onCurrentIndexChanged glides it to the centre
    return true
  }

  function positionAt(idx) {
    if (idx < 0) return
    scrollAnim.stop()
    list.contentX = _xFor(idx)
  }

  // contentX that centres card idx (slots are fixed width, so index -> x is linear)
  function _xFor(idx) {
    return list.originX + idx * slotW - (list.width - slotW) / 2
  }
  function _glideTo(idx) {
    if (idx < 0) return
    const to = _xFor(idx)
    if (Math.abs(to - list.contentX) < 0.5) { scrollAnim.stop(); return }
    scrollAnim.stop()
    scrollAnim.to = to
    scrollAnim.start()
  }
  onCurrentIndexChanged: _glideTo(currentIndex)
  // size changes (rail sliding, panel opening) keep the selection centred
  onSlotWChanged: if (!scrollAnim.running) positionAt(currentIndex)
  onWidthChanged: if (!scrollAnim.running) positionAt(currentIndex)

  // ── strip ──
  ListView {
    id: list
    x: 0
    y: 0
    width: parent.width
    height: cv.stripH
    orientation: ListView.Horizontal
    model: cv.model
    interactive: false          // keys, wheel and clicks drive contentX; no drag-flicking
    // margins let the first and last card reach the centre
    leftMargin: (width - cv.slotW) / 2
    rightMargin: (width - cv.slotW) / 2
    spacing: 0
    cacheBuffer: Math.round(cv.slotW * 2)
    highlightRangeMode: ListView.NoHighlightRange
    highlightFollowsCurrentItem: false
    keyNavigationEnabled: false
    boundsBehavior: Flickable.StopAtBounds
    clip: false

    NumberAnimation { id: scrollAnim; target: list; property: "contentX"; duration: 320; easing.type: Easing.OutCubic }


    delegate: Item {
      id: slot
      required property int index
      required property var model
      width: cv.slotW
      height: list.height

      readonly property bool selected: cv.currentIndex === index
      readonly property bool isCurrent: cv.isApplied(model)
      // continuous distance to the centre of the view, in slots
      readonly property real d: (x + width / 2 - (list.contentX + list.width / 2)) / cv.slotW
      readonly property real ad: Math.abs(d)
      readonly property real sc: ad <= 1
        ? cv.sideBase + (1 - cv.sideBase) * Math.pow(1 - ad, 1.35)
        : cv.sideBase * Math.pow(0.84, ad - 1)
      // fade cards out before they reach the view's left/right edge
      readonly property real _cx: x + width / 2 - list.contentX
      readonly property real edgeFade: Math.max(0, Math.min(1, (Math.min(_cx, list.width - _cx) - cv.slotW * 0.6) / cv.slotW))
      z: Math.round(1000 - ad * 10)
      // capped below 1 on the software renderer: it treats an opaque sheared card as
      // covering its whole bounding box and skips painting the neighbours under the corners
      opacity: edgeFade * Math.max(0, Math.min(cv.fx ? 1 : 0.995, 1.2 - 0.18 * ad))
      visible: opacity > 0.01

      // slanted card: a sheared rectangle, sheared about its vertical centre
      Item {
        id: card
        anchors.centerIn: parent
        width: cv.cardW
        opacity: cv.liftedIndex === slot.index ? 0 : 1
        height: cv.cardH
        scale: slot.sc
        transform: Matrix4x4 {
          matrix: Qt.matrix4x4(1, cv.skew, 0, -cv.skew * cv.cardH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
        }

        Rectangle {
          id: frame
          anchors.fill: parent
          radius: cv.radius
          antialiasing: true
          color: cv.colors ? cv.colors.surfaceContainerHigh : "#2a2a2b"
        }

        // image straightened by the inverse shear and wide enough to cover the corners
        Item {
          id: imgBox
          anchors.fill: parent
          clip: !cv.fx
          visible: !cv.fx
          layer.enabled: cv.fx
          layer.smooth: true
          WallThumb {
            id: img
            anchors.centerIn: parent
            width: cv.cardW + 2 * cv.lean + 4
            height: cv.cardH
            item: slot.model
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            sourceSize.width: 640
            sourceSize.height: 360
            transform: Matrix4x4 {
              matrix: Qt.matrix4x4(1, -cv.skew, 0, cv.skew * cv.cardH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
          }
        }
        Rectangle {
          id: imgMask
          anchors.fill: parent
          radius: frame.radius
          visible: false
          layer.enabled: cv.fx
        }
        MultiEffect {
          visible: cv.fx
          anchors.fill: parent
          source: imgBox
          maskEnabled: true
          maskSource: imgMask
          opacity: img.status === Image.Ready ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 200 } }
        }

        // neighbours dim with distance
        Rectangle {
          anchors.fill: parent
          radius: frame.radius
          antialiasing: true
          color: "#000000"
          opacity: Math.min(0.55, slot.ad * 0.4)
        }

        // ring: selected = primary, applied = tertiary
        Rectangle {
          anchors.fill: parent
          anchors.margins: -3
          radius: frame.radius + 3
          antialiasing: true
          color: "transparent"
          border.width: slot.selected ? 3 : (slot.isCurrent ? 2 : 0)
          border.color: !cv.colors ? "#9499b2"
            : slot.selected ? cv.colors.primary
            : cv.colors.alpha(cv.colors.tertiary, 0.9)
          Behavior on border.width { NumberAnimation { duration: 140 } }
        }

        // left: centre card applies, side cards come to the centre; right: menu
        MouseArea {
          id: cardMouse
          objectName: "card-" + slot.index   // WallView.cardRect() finds it
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(mouse) {
            if (mouse.button === Qt.LeftButton && !slot.selected) {
              cv.keyboardNav = false
              cv.currentIndex = slot.index
            } else {
              cv.click(cardMouse, mouse, slot.index)
            }
          }
        }
      }

      // badges stay upright; insets keep them inside the slant
      ThumbBadges {
        anchors.centerIn: parent
        width: cv.cardW
        height: cv.cardH
        scale: slot.sc
        opacity: Math.max(0, 1 - slot.ad * 0.5)
        colors: cv.colors
        kind: cv.kindOf(slot.model)
        favourite: cv.isFavourite(slot.model)
        applied: slot.isCurrent
        inset: 10
        leftInset: 10
        rightInset: cv.lean + 10
      }
    }
  }

  // ── caption: name of the centre card ──
  Rectangle {
    visible: !!cv.currentItem
    anchors.horizontalCenter: parent.horizontalCenter
    y: list.y + list.height / 2 + cv.cardH / 2 + 14
    width: Math.min(cv.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: cv.colors ? cv.colors.alpha(cv.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: cv.currentItem ? (cv.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: cv.colors ? cv.colors.font : "monospace"
      font.pixelSize: 12
      color: cv.colors ? cv.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (cv.count === 0) return
      cv.keyboardNav = false
      const from = cv.currentIndex < 0 ? 0 : cv.currentIndex
      cv.currentIndex = Math.max(0, Math.min(cv.count - 1, from + n))
    }
  }
}
