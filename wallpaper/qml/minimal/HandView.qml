pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// A fanned hand of cards (minimalUi.view "hand"): 16:9 cards on an arc whose pivot sits
// far below the view, like cards held in a hand. The selected card is in the middle of
// the fan, lifted out of it (pushed up along its radius, a little larger, full
// brightness); its neighbours turn outward by fan / (cards - 1) degrees each and dim.
// Moving the selection slides the whole hand: `pos` glides toward currentIndex and every
// card is placed from d = index - pos, so the hand moves as one. Cards past ±cards/2
// fade out at the ends of the fan. A fixed pool of cards + 2 recycled slots is mapped onto
// the indices around pos, so thousands of wallpapers cost the same as ten.
// Hover does not select (the hand would walk under a resting cursor): click a side card
// to bring it to the middle, click the lifted card to apply, right click flips it.
WallView {
  id: hv

  // ── options ──
  readonly property int cards: Math.max(3, Math.min(9, Math.round(opt("cards", 7))))
  readonly property real fan: Math.max(10, Math.min(90, opt("fan", 40)))
  readonly property real step: fan / (cards - 1)               // degrees between cards
  readonly property real _stepRad: step * Math.PI / 180

  // ── geometry ──
  readonly property real captionH: 40
  readonly property real liftScale: 1.1
  // card size: a hand of `cards` should span most of the width and fit the height
  readonly property real cardW: Math.round(Math.max(120, Math.min(440, availWidth * 0.24, (availHeight - 60) * 0.95)))
  readonly property real cardH: Math.round(cardW * 9 / 16)
  readonly property real lift: Math.round(cardH * 0.3)
  // arc radius (pivot to card centre): neighbours overlap by ~half a card, but the whole
  // fan stays within the view's width
  readonly property real radius: {
    const overlap = cardW * 0.5 / _stepRad
    const half = (fan / 2) * Math.PI / 180
    const fit = (width * 0.92 - cardW) / (2 * Math.max(0.05, Math.sin(half)))
    return Math.max(cardW * 0.8, Math.min(overlap, fit))
  }
  // how far the end cards sag below the middle one
  readonly property real sag: radius * (1 - Math.cos(fan / 2 * Math.PI / 180))
  readonly property real _endExtent: {      // half height of the end cards' rotated bounds
    const a = fan / 2 * Math.PI / 180
    return (cardH * Math.cos(a) + cardW * Math.sin(a)) / 2
  }
  // centre of the middle card (unlifted) and the arc's pivot below it
  readonly property real centreY: captionH + 8 + cardH * liftScale / 2 + lift
  readonly property real pivotY: centreY + radius
  readonly property real cardRad: colors ? Math.max(4, colors.radiusThumb * 0.7) : 10
  cardRadius: cardRad
  cardShape: "rect"

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, Math.round(centreY + sag + _endExtent + 24))
  framed: false
  navHint: "←→ browse"
  busy: posAnim.running

  // ── the hand's position: real-valued, glides toward currentIndex ──
  property real pos: Math.max(0, currentIndex)
  NumberAnimation { id: posAnim; target: hv; property: "pos"; duration: 320; easing.type: Easing.OutCubic }

  function _glideTo(idx) {
    if (idx < 0) return
    if (Math.abs(idx - pos) < 0.001) { posAnim.stop(); return }
    posAnim.stop()
    posAnim.to = idx
    posAnim.start()
  }
  onCurrentIndexChanged: _glideTo(currentIndex)

  function navigate(key) {
    const n = L.rowNav(currentIndex, key, count)
    keyboardNav = true
    if (n >= 0) currentIndex = n       // onCurrentIndexChanged slides the hand
    return true
  }
  function positionAt(idx) {
    if (idx < 0) return
    posAnim.stop()
    pos = idx
  }

  // ── deal: cards fly up from below, staggered from left to right ──
  readonly property int _dealGap: 55            // ms between cards
  readonly property int _dealDur: 520           // ms each card takes
  property real dealClock: 0                    // ms since the deal started
  NumberAnimation {
    id: dealAnim
    target: hv; property: "dealClock"
    from: 0; to: (hv.cards + 2) * hv._dealGap + hv._dealDur
    duration: (hv.cards + 2) * hv._dealGap + hv._dealDur
  }
  Component.onCompleted: dealAnim.start()

  // ── the pool ──
  readonly property int poolSize: cards + 2
  readonly property int _poolStart: Math.round(pos) - Math.floor(poolSize / 2)

  Item {
    id: hand
    anchors.fill: parent

    Repeater {
      model: hv.poolSize
      delegate: Item {
        id: slot
        required property int index           // pool slot, not a wallpaper index
        // the wallpaper this slot shows: the one in the window [start, start + size) that
        // is congruent to the slot, so a slot keeps its wallpaper while it stays in view
        readonly property int wi: hv._poolStart + (((index - hv._poolStart) % hv.poolSize) + hv.poolSize) % hv.poolSize
        readonly property bool valid: wi >= 0 && wi < hv.count
        // (hv.count: re-read when filtering/sorting changes the model under the same index)
        readonly property var m: valid && hv.model ? (hv.count, hv.model.get(wi)) : null

        readonly property real d: wi - hv.pos
        readonly property real ad: Math.abs(d)
        readonly property real w: Math.max(0, 1 - ad)                   // how lifted
        readonly property bool selected: valid && hv.currentIndex === wi
        readonly property bool isCurrent: valid && hv.isApplied(m)
        // cards past ±cards/2 fade out at the ends of the fan
        readonly property real endFade: Math.max(0, Math.min(1, hv.cards / 2 + 0.5 - ad))

        // deal progress for this card (left to right across the hand)
        readonly property real _rank: Math.max(0, d + hv.cards / 2 + 1)
        readonly property real _dp: Math.max(0, Math.min(1, (hv.dealClock - _rank * hv._dealGap) / hv._dealDur))
        readonly property real deal: 1 - Math.pow(1 - _dp, 3)

        readonly property real theta: d * hv.step                     // degrees
        readonly property real _th: theta * Math.PI / 180
        readonly property real r: hv.radius + w * hv.lift
        readonly property real cx: hv.width / 2 + r * Math.sin(_th)
        readonly property real cy: hv.pivotY - r * Math.cos(_th) + (1 - deal) * (hv.height + hv.cardH)

        visible: valid && opacity > 0.01
        // capped below 1 on the software renderer: it treats an opaque rotated card as
        // covering its whole bounding box and skips painting the neighbours under it
        opacity: endFade * deal * (hv.fx ? 1 : 0.995)
        z: Math.round(1000 - ad * 10)
        width: hv.cardW
        height: hv.cardH
        x: cx - width / 2
        y: cy - height / 2
        rotation: theta * (0.6 + 0.4 * deal)
        scale: 1 + (hv.liftScale - 1) * w

        Item {
          id: card
          anchors.fill: parent
          opacity: hv.liftedIndex === slot.wi ? 0 : 1

          // soft shadow under the card
          Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            anchors.topMargin: 4
            anchors.bottomMargin: -8
            radius: hv.cardRad + 2
            antialiasing: true
            color: "#000000"
            opacity: 0.22 + 0.12 * slot.w
          }

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: hv.cardRad
            antialiasing: true
            color: hv.colors ? hv.colors.surfaceContainerHigh : "#2a2a2b"
          }

          Item {
            id: imgBox
            anchors.fill: parent
            clip: !hv.fx
            visible: !hv.fx
            layer.enabled: hv.fx
            layer.smooth: true
            Image {
              id: img
              anchors.fill: parent
              source: slot.m && slot.m.thumb ? ImageService.fileUrl(slot.m.thumb) : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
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
            layer.enabled: hv.fx
          }
          MultiEffect {
            visible: hv.fx
            anchors.fill: parent
            source: imgBox
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // the hand dims away from the lifted card
          Rectangle {
            anchors.fill: parent
            radius: frame.radius
            antialiasing: true
            color: "#000000"
            opacity: Math.min(0.5, (1 - slot.w) * 0.28 + Math.max(0, slot.ad - 1) * 0.08)
          }

          // ring: selected = primary, applied = tertiary
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: frame.radius + 3
            antialiasing: true
            color: "transparent"
            border.width: slot.selected ? 3 : (slot.isCurrent ? 2 : 0)
            border.color: !hv.colors ? "#9499b2"
              : slot.selected ? hv.colors.primary
              : hv.colors.alpha(hv.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            colors: hv.colors
            kind: hv.kindOf(slot.m)
            favourite: hv.isFavourite(slot.m)
            applied: slot.isCurrent
          }
        }

        // left: side cards come to the middle, the lifted card applies; right: flip
        MouseArea {
          id: cardMouse
          objectName: slot.valid ? "card-" + slot.wi : ""   // WallView.cardRect() finds it
          anchors.fill: parent
          enabled: slot.valid
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(mouse) {
            if (mouse.button === Qt.LeftButton && !slot.selected) {
              hv.keyboardNav = false
              hv.currentIndex = slot.wi
            } else {
              hv.click(cardMouse, mouse, slot.wi)
            }
          }
        }
      }
    }
  }

  // ── caption: name of the selected card, above the fan ──
  Rectangle {
    visible: !!hv.currentItem
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round((hv.captionH - height) / 2)
    width: Math.min(hv.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: hv.colors ? hv.colors.alpha(hv.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: hv.currentItem ? (hv.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: hv.colors ? hv.colors.font : "monospace"
      font.pixelSize: 12
      color: hv.colors ? hv.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (hv.count === 0) return
      hv.keyboardNav = false
      const from = hv.currentIndex < 0 ? 0 : hv.currentIndex
      hv.currentIndex = Math.max(0, Math.min(hv.count - 1, from + n))
    }
  }
}
