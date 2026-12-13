pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// A galaxy of cards (minimalUi.view "spiral"). The selected card sits large in the centre;
// the cards after it wind outward along a logarithmic spiral, each smaller and dimmer,
// tilted a little to follow the spiral's tangent. The spiral starts straight above the
// centre and winds clockwise, thirteen cards to a turn, so the card one full turn further out
// (index + 13) is always the one straight above: ↑ jumps a turn outward, ↓ a turn back in.
// Cards before the selection continue the curve through the centre and out the other side,
// growing and fading, as if flying past the viewer.
// A real-valued `pos` glides toward currentIndex; every card is placed from d = index - pos,
// so one animation turns the whole galaxy. Only `pool` delegates exist; slot k shows the
// index ≡ k (mod pool) nearest pos, so a slot only switches wallpaper while invisible.
// Options: size (220–520) centre card width, turns (0.5–2) tightness of the winding.
WallView {
  id: sv

  implicitWidth: availWidth
  implicitHeight: availHeight
  framed: false
  navHint: "←→ browse · ↑ a turn out · ↓ a turn in"
  busy: posAnim.running

  readonly property real size: Math.max(220, Math.min(520, Number(opt("size", 360))))
  readonly property real turns: Math.max(0.5, Math.min(2, Number(opt("turns", 1))))

  // ── spiral ──
  // Thirteen cards to a turn, so the card one turn out is always on the same ray (straight up).
  // Tightness sets how much the spiral widens per turn (1.55x tight … 3.2x loose); the
  // spiral runs until it reaches the screen edge, so a tighter one shows more cards.
  readonly property int perTurn: 13
  readonly property real dTheta: 2 * Math.PI / perTurn
  readonly property real widen: 1 + 1.1 / turns             // radius ratio per turn
  readonly property real growth: Math.log(widen) / perTurn   // ln ρ per card
  readonly property int pool: 36
  readonly property int shown: Math.max(6, Math.min(pool - 4,
    Math.ceil(Math.log(reach / rho1) / growth) + 1))         // cards visible past the selected
  readonly property real captionH: 44
  readonly property real cardW: Math.round(size)
  readonly property real cardH: Math.round(size * 9 / 16)
  readonly property real centreX: width / 2
  readonly property real centreY: (height - captionH) / 2
  // coordinates are in centre-card units (u * cardW, v * cardH): a 16:9 screen is then square
  readonly property real reach: Math.max(rho1 * 1.6,
    Math.min(width / 2 / cardW, (height - captionH) / 2 / cardH) * 1.2)
  readonly property real rho1: 1.12               // where card 1 sits
  readonly property real s1: 0.46                 // card 1's scale
  // outermost cards end up ~0.3 of the centre card whatever the size
  readonly property real shrinkExp: Math.max(0.2, Math.log(s1 / 0.3) / Math.log(reach / rho1))
  readonly property real radius: colors ? Math.max(4, colors.radiusThumb) : 12
  cardRadius: radius

  // ── position ──
  property real pos: 0
  NumberAnimation { id: posAnim; target: sv; property: "pos"; duration: 320; easing.type: Easing.OutCubic }

  function navigate(key) {
    keyboardNav = true
    if (count <= 0) return true
    const cur = currentIndex < 0 ? 0 : currentIndex
    let n = cur
    switch (key) {
    case "left": n = cur - 1; break
    case "right": n = cur + 1; break
    case "up": n = cur + perTurn; break        // the card straight above, one turn out
    case "down": n = cur - perTurn; break
    case "pageup": n = cur - 10; break
    case "pagedown": n = cur + 10; break
    case "home": n = 0; break
    case "end": n = count - 1; break
    default: n = L.rowNav(cur, key, count)
    }
    currentIndex = Math.max(0, Math.min(count - 1, n))
    return true
  }
  function positionAt(idx) {
    if (idx < 0) return
    posAnim.stop()
    pos = idx
  }
  // retargets from wherever the running animation is, so a held key keeps gliding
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
    target: sv.model
    ignoreUnknownSignals: true
    function onRowsInserted() { sv._rev++ }
    function onRowsRemoved() { sv._rev++ }
    function onRowsMoved() { sv._rev++ }
    function onDataChanged() { sv._rev++ }
    function onModelReset() { sv._rev++ }
  }

  // ── backdrop: a faint glow behind the centre and a static starfield ──
  Item {
    id: sky
    anchors.fill: parent
    z: -1

    Repeater {
      model: 8
      delegate: Rectangle {
        required property int index
        readonly property real k: 1 + index * 0.4
        width: sv.cardW * 1.25 * k
        height: sv.cardH * 1.6 * k
        x: sv.centreX - width / 2
        y: sv.centreY - height / 2
        radius: height / 2
        color: sv.colors ? sv.colors.alpha(sv.colors.primary, 0.018) : "#05f2f2f2"
      }
    }

    Repeater {
      model: 90
      delegate: Rectangle {
        required property int index
        // fixed pseudo-random spots, denser toward the centre (galaxy-ish)
        function h(n) { const s = Math.sin(n * 12.9898 + 78.233) * 43758.5453; return s - Math.floor(s) }
        readonly property real a: h(index * 3 + 1) * Math.PI * 2
        readonly property real r: Math.pow(h(index * 3 + 2), 0.7) * 1.15
        readonly property real big: h(index * 3 + 3)
        width: big > 0.9 ? 3 : (big > 0.6 ? 2 : 1.5)
        height: width
        radius: width / 2
        x: sv.centreX + Math.cos(a) * r * sv.width / 2 - width / 2
        y: sv.centreY + Math.sin(a) * r * (sv.height - sv.captionH) / 2 - height / 2
        color: sv.colors ? sv.colors.surfaceText : "#e4e4e6"
        opacity: 0.12 + big * 0.3
      }
    }
  }

  // ── galaxy ──
  Item {
    id: galaxy
    anchors.fill: parent

    Repeater {
      model: sv.count > 0 ? sv.pool : 0
      delegate: Item {
        id: slot
        required property int index           // slot number, not the wallpaper index
        readonly property int base: Math.floor(sv.pos) - 2
        readonly property int idx: base + (((index - base) % sv.pool) + sv.pool) % sv.pool
        readonly property bool valid: idx >= 0 && idx < sv.count
        readonly property var item: { sv._rev; return valid && sv.model ? sv.model.get(idx) : null }
        readonly property bool selected: valid && sv.currentIndex === idx
        readonly property bool isCurrent: sv.isApplied(item)

        readonly property real d: idx - sv.pos
        // angle: straight up at d = 0, winding clockwise (screen y points down)
        readonly property real theta: -Math.PI / 2 + d * sv.dTheta
        // radius: linear through the centre for d < 1 (before-cards come out the far side),
        // logarithmic beyond
        readonly property real rho: d < 1 ? sv.rho1 * d : sv.rho1 * Math.exp(sv.growth * (d - 1))
        readonly property real sc: d < 0 ? 1 - d * 0.45
          : d < 1 ? 1 + (sv.s1 - 1) * d
          : sv.s1 * Math.pow(rho / sv.rho1, -sv.shrinkExp)
        // tangent (pixels) of the spiral here; the card tilts a little toward it
        readonly property real tb: sv.growth / sv.dTheta
        readonly property real tx: sv.cardW * (tb * Math.cos(theta) - Math.sin(theta))
        readonly property real ty: sv.cardH * (tb * Math.sin(theta) + Math.cos(theta))
        readonly property real tilt: 10 * (2 * tx * ty / Math.max(1e-6, tx * tx + ty * ty))
                                       * Math.max(-1, Math.min(1, d))
        readonly property real fade: d >= 0
          ? Math.max(0, Math.min(1, sv.shown + 1 - d))      // far end fades in
          : Math.max(0, 1 + d * 1.4)                         // flown-past fades away
        readonly property real dim: d <= 0 ? 0 : Math.min(0.7, 0.12 * Math.min(1, d) + 0.5 * d / sv.shown)

        visible: valid && fade > 0.01
        z: Math.round(1000 - d * 10)
        width: sv.cardW
        height: sv.cardH
        x: sv.centreX + rho * Math.cos(theta) * sv.cardW - width / 2
        y: sv.centreY + rho * Math.sin(theta) * sv.cardH - height / 2
        scale: sc
        rotation: tilt
        // capped below 1 on the software renderer: it would otherwise skip painting cards
        // it thinks the centre one covers
        opacity: fade * (sv.fx ? 1 : 0.995)
        antialiasing: true

        Item {
          id: card
          anchors.fill: parent
          opacity: sv.liftedIndex === slot.idx ? 0 : 1

          Rectangle {
            anchors.fill: parent
            anchors.topMargin: 4
            anchors.leftMargin: -1
            anchors.rightMargin: -1
            anchors.bottomMargin: -6
            radius: sv.radius + 2
            color: "#000000"
            opacity: 0.22
          }

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: sv.radius
            antialiasing: true
            color: sv.colors ? sv.colors.surfaceContainerHigh : "#2a2a2b"
          }

          Item {
            id: imgBox
            anchors.fill: parent
            clip: !sv.fx
            visible: !sv.fx
            layer.enabled: sv.fx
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
            layer.enabled: sv.fx
          }
          MultiEffect {
            visible: sv.fx
            anchors.fill: parent
            source: imgBox
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // further out = dimmer (lifts while hovered)
          Rectangle {
            anchors.fill: parent
            radius: frame.radius
            antialiasing: true
            color: "#000000"
            opacity: cardMouse.containsMouse ? slot.dim * 0.3 : slot.dim
            Behavior on opacity { NumberAnimation { duration: 140 } }
          }

          // ring: selected = primary, hovered = soft primary, applied = tertiary
          // (width compensates the scale)
          Rectangle {
            readonly property bool hovered: cardMouse.containsMouse && !slot.selected
            anchors.fill: parent
            anchors.margins: -3 / Math.max(0.2, slot.sc)
            radius: frame.radius + 3
            antialiasing: true
            color: "transparent"
            border.width: (slot.selected ? 3 : (hovered || slot.isCurrent ? 2 : 0)) / Math.max(0.2, slot.sc)
            border.color: !sv.colors ? "#9499b2"
              : slot.selected ? sv.colors.primary
              : hovered ? sv.colors.alpha(sv.colors.primary, 0.6)
              : sv.colors.alpha(sv.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            opacity: Math.max(0, 1 - Math.abs(slot.d) * 1.5)
            visible: opacity > 0.01
            colors: sv.colors
            kind: sv.kindOf(slot.item)
            favourite: sv.isFavourite(slot.item)
            applied: slot.isCurrent
            inset: 10
          }

          // hover only highlights (the galaxy must not turn under a still mouse);
          // left: the centre card applies, any other card comes to the centre; right: flip
          MouseArea {
            id: cardMouse
            objectName: "card-" + slot.idx   // WallView.cardRect() finds it
            anchors.fill: parent
            enabled: slot.valid && slot.d > -0.5
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(mouse) {
              if (mouse.button === Qt.LeftButton && !slot.selected) {
                sv.keyboardNav = false
                sv.currentIndex = slot.idx
              } else {
                sv.click(cardMouse, mouse, slot.idx)
              }
            }
          }
        }
      }
    }
  }

  // ── caption: name of the selected card, under the centre card ──
  Rectangle {
    visible: !!sv.currentItem
    x: sv.centreX - width / 2
    y: sv.centreY + sv.cardH / 2 + 14
    z: 1100
    width: Math.min(sv.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: sv.colors ? sv.colors.alpha(sv.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: sv.currentItem ? (sv.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: sv.colors ? sv.colors.font : "monospace"
      font.pixelSize: 12
      color: sv.colors ? sv.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 1200
    onStep: function(n) {
      if (sv.count === 0) return
      sv.keyboardNav = false
      const from = sv.currentIndex < 0 ? 0 : sv.currentIndex
      sv.currentIndex = Math.max(0, Math.min(sv.count - 1, from + n))
    }
  }
}
