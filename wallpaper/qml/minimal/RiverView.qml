pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// One long line of 16:9 cards floating on water (minimalUi.view "river", "riverv", "wave";
// after hellpaper's river layouts). The fixed option `flow` picks the shape:
//   horizontal  one row; the selected card is centred and swollen, its neighbours shrink
//               gently with distance; every card bobs up and down a few px
//   vertical    the same as a single centred column flowing top to bottom; cards sway sideways
//   wave        a row whose cards ride a slow travelling sine wave and tilt to its slope; the
//               selected card is centred, larger and lifted out of the wave above the crest
// A real-valued `pos` glides toward currentIndex and every card is placed from
// d = index - pos, so one animation moves the whole river (smooth while a key is held).
// Only a fixed pool of delegates exists; slot k shows the index ≡ k (mod pool) nearest pos,
// so a slot only changes wallpaper while it is off at the far ends.
// Options: size (card height in px), amplitude (wave only, 0.1–1 × card height).
WallView {
  id: rv

  readonly property string flow: String(opt("flow", "horizontal"))
  readonly property bool vertical: flow === "vertical"
  readonly property bool wave: flow === "wave"

  implicitWidth: availWidth
  implicitHeight: vertical ? availHeight : Math.min(availHeight, Math.ceil(bandH + captionH))
  framed: false
  navHint: vertical ? "↑↓ browse · PgUp/PgDn ×5" : "←→ browse · PgUp/PgDn ×5"
  busy: posAnim.running

  // ── options ──
  readonly property real size: Math.max(80, Number(opt("size", vertical ? 200 : (wave ? 220 : 240))))
  readonly property real amp: Math.max(0.1, Math.min(1, Number(opt("amplitude", 0.5))))

  // ── geometry ──
  readonly property real big: wave ? 1.3 : 1.25          // the selected card's scale
  readonly property real minScale: 0.65
  readonly property real pad: 22
  readonly property real captionH: vertical ? 0 : 36
  // the vertical column must leave room for ~5 cards
  readonly property real cardH: Math.round(vertical ? Math.min(size, availHeight * 0.26) : size)
  readonly property real cardW: Math.round(cardH * 16 / 9)
  readonly property real gap: Math.round(Math.max(10, cardH * 0.08))
  readonly property real cardMain: vertical ? cardH : cardW           // size along the flow
  readonly property real extent: vertical ? height : width
  readonly property real bobA: Math.max(2, cardH * 0.018)              // bob / sway, px
  // wave: crest height, and how far above the crest the selected card floats
  readonly property real waveA: wave ? amp * cardH : 0
  readonly property real liftExtra: cardH * 0.12
  // the band the cards live in (horizontal / wave), and its centre line
  readonly property real bandH: wave
    ? 2 * pad + cardH * big / 2 + waveA + liftExtra + waveA + cardH * 0.62
    : 2 * pad + cardH * big + 2 * bobA
  readonly property real midY: wave
    ? pad + cardH * big / 2 + 2 * waveA + liftExtra
    : pad + cardH * big / 2 + bobA
  readonly property real liftY: midY - 2 * waveA - liftExtra           // the lifted card's centre
  readonly property real wavelength: Math.max(cardW * 2.6, width * 0.55)
  readonly property real radius: colors ? Math.max(4, colors.radiusThumb) : 12
  cardRadius: radius

  // scale at distance t ≥ 0 from the river's centre: swollen at 0, 1 at 1, then gently smaller
  function scaleAt(t) {
    return t <= 1 ? big - (big - 1) * t : Math.max(minScale, 1 - 0.05 * (t - 1))
  }
  // ∫0..u scaleAt: piecewise linear, so a card's centre offset keeps every gap exactly `gap`
  readonly property real _kneeU: 1 + (1 - minScale) / 0.05
  function _intScale(u) {
    if (u <= 1) return big * u - (big - 1) * u * u / 2
    const a = (big + 1) / 2
    if (u <= _kneeU) return a + (u - 1) - 0.025 * (u - 1) * (u - 1)
    const k = _kneeU - 1
    return a + k - 0.025 * k * k + minScale * (u - _kneeU)
  }
  function offsetAt(d) {
    const u = Math.abs(d)
    return (d < 0 ? -1 : 1) * (cardMain * _intScale(u) + gap * u)
  }

  // pool: enough slots to cover half the screen at the smallest scale, both sides, plus slack
  readonly property int half: Math.ceil((extent / 2) / (cardMain * minScale + gap)) + 2
  readonly property int pool: 2 * half + 1

  // ── time (bobbing, the travelling wave); paused while hidden ──
  property real time: 0
  NumberAnimation on time {
    from: 0; to: 3600; duration: 3600 * 1000
    loops: Animation.Infinite
    running: rv.visible
  }
  readonly property real _tau: 2 * Math.PI

  // ── position ──
  property real pos: 0
  NumberAnimation { id: posAnim; target: rv; property: "pos"; duration: 320; easing.type: Easing.OutCubic }

  function navigate(key) {
    // one-dimensional: both arrow axes step (the one along the flow is the natural one)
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
    posAnim.stop()            // restart from where the running glide is: holding a key stays smooth
    posAnim.to = idx
    posAnim.start()
  }
  onCurrentIndexChanged: _glideTo(currentIndex)
  onCountChanged: {
    if (count <= 0) return
    if (currentIndex >= count) currentIndex = count - 1
    if (pos > count - 1) positionAt(Math.max(0, currentIndex))
  }

  // model.get() isn't a binding dependency: bump this when the model changes under us
  property int _rev: 0
  Connections {
    target: rv.model
    ignoreUnknownSignals: true
    function onRowsInserted() { rv._rev++ }
    function onRowsRemoved() { rv._rev++ }
    function onRowsMoved() { rv._rev++ }
    function onDataChanged() { rv._rev++ }
    function onModelReset() { rv._rev++ }
  }

  // hover only selects when the mouse itself moved: cards drifting (bob, wave, glide)
  // under a still cursor must not pull the river along
  property real _hx: -1
  property real _hy: -1
  function _hover(area, mx, my, idx) {
    const p = area.mapToItem(rv, mx, my)
    if (Math.abs(p.x - _hx) + Math.abs(p.y - _hy) < 3) return
    _hx = p.x; _hy = p.y
    hoverSelect(area, mx, my, idx)
  }

  // ── the river ──
  Item {
    id: river
    anchors.fill: parent

    Repeater {
      model: rv.count > 0 ? rv.pool : 0
      delegate: Item {
        id: slot
        required property int index          // slot number, not the wallpaper index
        readonly property int base: Math.floor(rv.pos) - rv.half
        readonly property int idx: base + (((index - base) % rv.pool) + rv.pool) % rv.pool
        readonly property bool valid: idx >= 0 && idx < rv.count
        readonly property var item: { rv._rev; return valid && rv.model ? rv.model.get(idx) : null }
        readonly property bool selected: valid && rv.currentIndex === idx
        readonly property bool isCurrent: rv.isApplied(item)

        readonly property real d: idx - rv.pos
        readonly property real ad: Math.abs(d)
        readonly property real sc: rv.scaleAt(ad)
        readonly property real off: rv.offsetAt(d)
        // per-card phase from the wallpaper index, so a card keeps its rhythm as it drifts
        readonly property real bob: Math.sin(rv._tau * rv.time / 4 + idx * 1.7) * rv.bobA
        // wave: 1 at the centre (lifted out), 0 from one card away
        readonly property real lift: rv.wave ? Math.max(0, 1 - ad) : 0
        readonly property real cxRow: rv.width / 2 + off
        readonly property real wavePhase: rv._tau * (cxRow / rv.wavelength - rv.time / 12)
        readonly property real waveY: rv.midY + rv.waveA * Math.sin(wavePhase)
        readonly property real slopeDeg: Math.atan(rv.waveA * rv._tau / rv.wavelength * Math.cos(wavePhase)) * 180 / Math.PI

        readonly property real cx: rv.vertical ? rv.width / 2 + bob : cxRow
        readonly property real cy: rv.vertical ? rv.height / 2 + off
          : rv.wave ? waveY * (1 - lift) + (rv.liftY + bob * 0.5) * lift
          : rv.midY + bob
        // the ends fade out
        readonly property real fadeZone: Math.min(rv.extent * 0.2, rv.cardMain * 1.4)
        readonly property real fade: Math.max(0, Math.min(1, (rv.extent / 2 - Math.abs(off)) / fadeZone + 0.2))

        visible: valid && fade > 0.01
        z: rv.wave && lift > 0 ? 2000 + Math.round(lift * 100) : Math.round(1000 - ad * 10)
        width: rv.cardW
        height: rv.cardH
        x: cx - width / 2
        y: cy - height / 2
        scale: sc
        rotation: rv.wave ? Math.max(-16, Math.min(16, slopeDeg * 0.6)) * (1 - lift) : 0
        // capped below 1 on the software renderer: it would otherwise skip painting cards
        // it thinks an overlapping one covers
        opacity: fade * (rv.fx ? 1 : 0.995)

        Item {
          id: card
          anchors.fill: parent
          opacity: rv.liftedIndex === slot.idx ? 0 : 1

          // soft shadow; the lifted wave card casts a longer one
          Rectangle {
            anchors.fill: parent
            anchors.topMargin: 4 + slot.lift * 6
            anchors.leftMargin: -1
            anchors.rightMargin: -1
            anchors.bottomMargin: -5 - slot.lift * 4
            radius: rv.radius + 2
            color: "#000000"
            opacity: 0.2 + slot.lift * 0.06
          }

          Rectangle {
            id: frame
            anchors.fill: parent
            radius: rv.radius
            antialiasing: true
            color: rv.colors ? rv.colors.surfaceContainerHigh : "#2a2a2b"
          }

          Item {
            id: imgBox
            anchors.fill: parent
            clip: !rv.fx
            visible: !rv.fx
            layer.enabled: rv.fx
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
            layer.enabled: rv.fx
          }
          MultiEffect {
            visible: rv.fx
            anchors.fill: parent
            source: imgBox
            maskEnabled: true
            maskSource: imgMask
            opacity: img.status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
          }

          // neighbours dim with distance; the centre card is at full brightness
          Rectangle {
            anchors.fill: parent
            radius: frame.radius
            antialiasing: true
            color: "#000000"
            opacity: Math.min(0.55, slot.ad * 0.3)
          }

          // ring: selected = primary, applied = tertiary (width compensates the scale)
          Rectangle {
            anchors.fill: parent
            anchors.margins: -3 / Math.max(0.2, slot.sc)
            radius: frame.radius + 3
            antialiasing: true
            color: "transparent"
            border.width: (slot.selected ? 3 : (slot.isCurrent ? 2 : 0)) / Math.max(0.2, slot.sc)
            border.color: !rv.colors ? "#9499b2"
              : slot.selected ? rv.colors.primary
              : rv.colors.alpha(rv.colors.tertiary, 0.9)
            Behavior on border.width { NumberAnimation { duration: 140 } }
          }

          ThumbBadges {
            anchors.fill: parent
            opacity: Math.max(0, 1 - Math.max(0, slot.ad - 1) * 0.8)
            visible: opacity > 0.01
            colors: rv.colors
            kind: rv.kindOf(slot.item)
            favourite: rv.isFavourite(slot.item)
            applied: slot.isCurrent
            inset: 8
          }

          // hover selects; left click on the selected card applies, on another one brings it
          // to the centre; right click flips
          MouseArea {
            id: cardMouse
            objectName: "card-" + slot.idx   // WallView.cardRect() finds it
            anchors.fill: parent
            enabled: slot.valid
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPositionChanged: function(mouse) { rv._hover(cardMouse, mouse.x, mouse.y, slot.idx) }
            onClicked: function(mouse) {
              if (mouse.button === Qt.LeftButton && !slot.selected) {
                rv.keyboardNav = false
                rv.currentIndex = slot.idx
              } else {
                rv.click(cardMouse, mouse, slot.idx)
              }
            }
          }
        }
      }
    }
  }

  // ── caption: the selected card's name (under the row; beside the column) ──
  Rectangle {
    visible: !!rv.currentItem && rv.count > 0
    z: 3000
    x: rv.vertical ? Math.min(rv.width - width - 8, rv.width / 2 + rv.cardW * rv.big / 2 + 28)
                   : (rv.width - width) / 2
    y: rv.vertical ? (rv.height - height) / 2 : Math.min(rv.height - height - 4, rv.bandH + 2)
    width: Math.min(rv.vertical ? rv.width * 0.3 : rv.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: rv.colors ? rv.colors.alpha(rv.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: rv.currentItem ? (rv.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: rv.colors ? rv.colors.font : "monospace"
      font.pixelSize: 12
      color: rv.colors ? rv.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad, either axis: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 3100
    onStep: function(n) {
      if (rv.count === 0) return
      rv.keyboardNav = false
      const from = rv.currentIndex < 0 ? 0 : rv.currentIndex
      rv.currentIndex = Math.max(0, Math.min(rv.count - 1, from + n))
    }
  }
}
