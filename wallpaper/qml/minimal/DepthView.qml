pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// A stack of 16:9 cards receding into the distance (minimalUi.view "depth"). The selected
// card is front and centre; the ones after it sit behind it, each smaller, higher and a
// little to the right, and dimmer, converging on a vanishing point above the front card.
// Cards before the selection fly out towards the viewer (down, bigger) and fade.
// A real-valued `pos` glides toward currentIndex; every card is placed from d = index - pos,
// so one animation moves the whole stack. Only a fixed pool of `cards + 2` delegates exists;
// slot k always shows the index ≡ k (mod pool) nearest pos, so a slot only changes its
// wallpaper while it is out of sight (just flown out, or at the far end of the stack).
// Options: cards (3–15) cards visible in the stack, spread (0.4–2) spacing multiplier.
WallView {
  id: dv

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, 640)
  framed: false
  navHint: "←→ browse"
  busy: posAnim.running

  readonly property int cards: Math.max(3, Math.min(15, Math.round(opt("cards", 9))))
  readonly property real spread: Math.max(0.4, Math.min(2, Number(opt("spread", 1))))
  readonly property int pool: cards + 2

  // ── geometry ──
  readonly property real captionH: 44
  readonly property real stackH: Math.max(160, height - captionH)
  // front card: ~55% of the stack's height, never wider than ~50% of the view
  readonly property real cardH: Math.round(Math.max(60, Math.min(stackH * 0.55, width * 0.5 * 9 / 16)))
  readonly property real cardW: Math.round(cardH * 16 / 9)
  readonly property real frontCx: width / 2 - cardW * 0.1
  readonly property real frontCy: stackH - cardH / 2 - 14
  // where the stack converges (scale -> 0): above and to the right of the front card
  readonly property real vanishX: frontCx + cardW * 0.72
  readonly property real vanishY: Math.max(8, frontCy - cardH * 1.6)
  readonly property real shrink: 0.8          // scale per card of depth (at spread 1)
  readonly property real radius: colors ? Math.max(4, colors.radiusThumb) : 12
  cardRadius: radius

  // ── position ──
  property real pos: 0
  NumberAnimation { id: posAnim; target: dv; property: "pos"; duration: 300; easing.type: Easing.OutCubic }

  function navigate(key) {
    const n = L.rowNav(currentIndex, key, count)
    keyboardNav = true
    if (n >= 0) currentIndex = n
    return true
  }
  function positionAt(idx) {
    if (idx < 0) return
    posAnim.stop()
    pos = idx
  }
  function _glideTo(idx) {
    if (idx < 0) return
    if (Math.abs(idx - pos) < 0.001) { posAnim.stop(); return }
    posAnim.stop()
    posAnim.to = idx
    posAnim.start()
  }
  onCurrentIndexChanged: _glideTo(currentIndex)
  onCountChanged: if (currentIndex >= count) positionAt(Math.max(0, count - 1))

  // model.get() isn't a binding dependency: bump this when the model changes under us
  property int _rev: 0
  Connections {
    target: dv.model
    ignoreUnknownSignals: true
    function onRowsInserted() { dv._rev++ }
    function onRowsRemoved() { dv._rev++ }
    function onRowsMoved() { dv._rev++ }
    function onDataChanged() { dv._rev++ }
    function onModelReset() { dv._rev++ }
  }

  // ── stack ──
  Item {
    id: stack
    width: parent.width
    height: dv.stackH

    Repeater {
      model: dv.count > 0 ? dv.pool : 0
      delegate: Item {
        id: slot
        required property int index           // slot number, not the wallpaper index
        readonly property int base: Math.floor(dv.pos) - 1
        readonly property int idx: base + (((index - base) % dv.pool) + dv.pool) % dv.pool
        readonly property bool valid: idx >= 0 && idx < dv.count
        readonly property var item: { dv._rev; return valid && dv.model ? dv.model.get(idx) : null }
        readonly property bool selected: valid && dv.currentIndex === idx
        readonly property bool isCurrent: dv.isApplied(item)

        readonly property real d: idx - dv.pos
        readonly property real depth: Math.max(0, d) * dv.spread
        // behind: shrink toward the vanishing point; in front: grow and drop toward the viewer
        readonly property real sc: d >= 0 ? Math.pow(dv.shrink, depth) : 1 - d * 0.55
        readonly property real cx: d >= 0 ? dv.vanishX + (dv.frontCx - dv.vanishX) * sc
                                          : dv.frontCx - d * dv.cardW * 0.08
        readonly property real cy: d >= 0 ? dv.vanishY + (dv.frontCy - dv.vanishY) * sc
                                          : dv.frontCy - d * dv.cardH * 0.9
        readonly property real fade: d >= 0
          ? Math.max(0, Math.min(1, dv.cards - d))        // far end fades in
          : Math.max(0, 1 + d * 1.6)                      // flying out fades away

        visible: valid && fade > 0.01
        z: Math.round(1000 - d * 20)
        width: dv.cardW
        height: dv.cardH
        x: cx - width / 2
        y: cy - height / 2
        scale: sc
        // capped below 1 on the software renderer, like Coverflow: it would otherwise skip
        // painting cards it thinks the front one covers
        opacity: fade * (dv.fx ? 1 : 0.995)

        Item {
          id: card
          anchors.fill: parent
          opacity: dv.liftedIndex === slot.idx ? 0 : 1

          // soft shadow under each card so the layers read apart
          Rectangle {
            anchors.fill: parent
            anchors.topMargin: 4
            anchors.leftMargin: -1
            anchors.rightMargin: -1
            anchors.bottomMargin: -5
            radius: dv.radius + 2
            color: "#000000"
            opacity: 0.18
          }

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: dv.radius
            antialiasing: true
            color: dv.colors ? dv.colors.surfaceContainerHigh : "#2a2a2b"
          }

          Item {
            id: imgBox
            anchors.fill: parent
            clip: !dv.fx
            visible: !dv.fx
            layer.enabled: dv.fx
            layer.smooth: true
            Image {
              id: img
              anchors.fill: parent
              source: slot.item && slot.item.thumb ? ImageService.fileUrl(slot.item.thumb) : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              smooth: true
              sourceSize.width: 640
              sourceSize.height: 360
            }
          }
          Rectangle {
            id: imgMask
            anchors.fill: parent
            radius: frame.radius
            visible: false
            layer.enabled: dv.fx
          }
          MultiEffect {
            visible: dv.fx
            anchors.fill: parent
            source: imgBox
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // cards further back dim (reads as haze / depth of field)
          Rectangle {
            anchors.fill: parent
            radius: frame.radius
            antialiasing: true
            color: "#000000"
            opacity: Math.min(0.72, slot.depth * 0.16)
          }

          // ring: selected = primary, applied = tertiary (width compensates the scale)
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3 / Math.max(0.2, slot.sc)
            radius: frame.radius + 3
            antialiasing: true
            color: "transparent"
            border.width: (slot.selected ? 3 : (slot.isCurrent ? 2 : 0)) / Math.max(0.2, slot.sc)
            border.color: !dv.colors ? "#9499b2"
              : slot.selected ? dv.colors.primary
              : dv.colors.alpha(dv.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            opacity: Math.max(0, 1 - Math.abs(slot.d) * 1.5)
            visible: opacity > 0.01
            colors: dv.colors
            kind: dv.kindOf(slot.item)
            favourite: dv.isFavourite(slot.item)
            applied: slot.isCurrent
            inset: 10
          }

          // left: front card applies, a back card comes forward; right: flip
          MouseArea {
            id: cardMouse
            objectName: "card-" + slot.idx   // WallView.cardRect() finds it
            anchors.fill: parent
            enabled: slot.valid && slot.d > -0.5
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(mouse) {
              if (mouse.button === Qt.LeftButton && !slot.selected) {
                dv.keyboardNav = false
                dv.currentIndex = slot.idx
              } else {
                dv.click(cardMouse, mouse, slot.idx)
              }
            }
          }
        }
      }
    }
  }

  // ── caption: name of the selected card, under the front card ──
  Rectangle {
    visible: !!dv.currentItem
    x: dv.frontCx - width / 2
    y: dv.frontCy + dv.cardH / 2 + 14
    z: 1100
    width: Math.min(dv.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: dv.colors ? dv.colors.alpha(dv.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: dv.currentItem ? (dv.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: dv.colors ? dv.colors.font : "monospace"
      font.pixelSize: 12
      color: dv.colors ? dv.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 1200
    onStep: function(n) {
      if (dv.count === 0) return
      dv.keyboardNav = false
      const from = dv.currentIndex < 0 ? 0 : dv.currentIndex
      dv.currentIndex = Math.max(0, Math.min(dv.count - 1, from + n))
    }
  }
}
