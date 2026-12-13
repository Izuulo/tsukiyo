pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// Endless accordion (minimalUi.view "accordion"): a ring of tall cards packed edge to edge.
// The selected card is open (16:9); its neighbours are folded into narrow strips that get
// narrower and dimmer with distance, like a folding fan. Navigation wraps around both ends.
//
// One real-valued `pos` (unbounded, animated) drives everything: a fixed pool of `cards`
// delegates sits at offsets o = pos-relative slots and shows wallpaper mod(pos + o, count),
// so memory stays constant however big the library is. When count < cards the ring
// shrinks to count delegates, each showing one wallpaper once.
// Hover does not select; click a strip to open it, click the open card to apply. See WallView.
WallView {
  id: av

  implicitWidth: availWidth
  implicitHeight: cardH + captionH
  framed: false
  navHint: "←→ browse (wraps)"
  busy: posAnim.running

  // ── options ──
  readonly property int poolSize: {
    let n = Math.round(Number(opt("cards", 15)))
    if (!isFinite(n)) n = 15
    n = Math.max(7, Math.min(25, n))
    return n % 2 === 0 ? n + 1 : n
  }
  readonly property real fold: Math.max(0.2, Math.min(1, Number(opt("fold", 0.7)) || 0.7))
  // delegates actually on the ring: no duplicates when the library is smaller than the pool
  readonly property int ringSize: Math.min(poolSize, count)

  // ── geometry ──
  readonly property real captionH: 52
  readonly property real gap: 6
  readonly property real cardH: Math.round(Math.max(80, Math.min(availHeight - captionH, availHeight * 0.62, 620,
                                                                availWidth * 0.46 * 9 / 16)))
  readonly property real openW: Math.round(cardH * 16 / 9)
  readonly property real falloff: 0.8
  readonly property real radius: colors ? Math.max(4, colors.radiusThumb * 0.7) : 10
  cardRadius: radius
  cardShape: "rect"

  // folded widths at integer distance a (0 = open); fitted so one side fits half the view
  readonly property var widths: {
    const half = Math.ceil(ringSize / 2) + 1
    const base = Math.max(6, openW * (1 - fold))
    let side = 0
    const vis = Math.max(1, Math.floor(ringSize / 2))
    for (let a = 1; a <= vis; a++) side += base * Math.pow(falloff, a - 1) + gap
    const room = Math.max(40, width / 2 - openW / 2 - 24)
    const k = side > room ? Math.max(0.15, room / side) : 1
    const w = [openW]
    for (let a = 1; a <= half + 1; a++) w.push(Math.max(4, base * k * Math.pow(falloff, a - 1)))
    return w
  }
  // width at a real-valued distance: piecewise linear between the integer slots, so the
  // whole row's width stays constant while one card folds and the next unfolds
  function widthAt(o) {
    const a = Math.min(Math.abs(o), widths.length - 1)
    const i = Math.floor(a), f = a - i
    const w0 = widths[i], w1 = widths[Math.min(i + 1, widths.length - 1)]
    return w0 + (w1 - w0) * f
  }

  // ── position ──
  property real pos: 0          // unbounded; card at mod(round(pos), count) is open
  property real _target: 0
  NumberAnimation { id: posAnim; target: av; property: "pos"; duration: 300; easing.type: Easing.OutCubic }

  // model.get() in a binding doesn't track edits: bump this when the model changes so
  // recycled cards re-read their wallpaper (e.g. a filter that keeps the same count)
  property int _rev: 0
  Connections {
    target: av.model
    ignoreUnknownSignals: true
    function onDataChanged() { av._rev++ }
    function onRowsInserted() { av._rev++ }
    function onRowsRemoved() { av._rev++ }
    function onRowsMoved() { av._rev++ }
    function onModelReset() { av._rev++ }
  }

  function _mod(a, n) { return n > 0 ? ((a % n) + n) % n : 0 }

  // left edge of every slot s (integer, relative to floor(pos)), centred on pos
  readonly property var lefts: {
    const n = ringSize
    const base = Math.floor(pos), f = pos - base
    const lo = -n - 1, hi = n + 2
    const out = {}
    let x = 0
    for (let s = 0; s <= hi; s++) { out[s] = x; x += widthAt(s - f) + gap }
    x = 0
    for (let s = -1; s >= lo; s--) { x -= widthAt(s - f) + gap; out[s] = x }
    const c0 = out[0] + widthAt(-f) / 2
    const c1 = out[1] + widthAt(1 - f) / 2
    const shift = width / 2 - (c0 + (c1 - c0) * f)
    for (const key in out) out[key] += shift
    return out
  }

  function _glideTo(idx) {
    if (idx < 0 || count === 0) return
    let d = _mod(idx - _mod(Math.round(_target), count), count)
    if (d > count / 2) d -= count
    if (d === 0 && Math.abs(pos - _target) < 0.001) return
    _target = Math.round(_target) + d
    posAnim.stop()
    posAnim.from = pos
    posAnim.to = _target
    posAnim.start()
  }
  onCurrentIndexChanged: _glideTo(currentIndex)
  onCountChanged: if (currentIndex >= 0 && currentIndex < count) positionAt(currentIndex)

  function positionAt(idx) {
    if (idx < 0 || idx >= count) return
    posAnim.stop()
    pos = idx
    _target = idx
  }

  function _step(n) {
    if (count === 0) return
    const from = currentIndex < 0 ? 0 : currentIndex
    currentIndex = _mod(from + n, count)
  }

  function navigate(key) {
    if (count === 0) return true
    keyboardNav = true
    if (currentIndex < 0 || currentIndex >= count) { currentIndex = 0; return true }
    switch (key) {
    case "left": case "up": _step(-1); break
    case "right": case "down": _step(1); break
    case "pageup": _step(-L.PAGE_STEP); break
    case "pagedown": _step(L.PAGE_STEP); break
    case "home": currentIndex = 0; break
    case "end": currentIndex = count - 1; break
    }
    return true
  }

  // ── the ring ──
  Item {
    id: ring
    width: parent.width
    height: av.cardH

    Repeater {
      model: av.poolSize
      delegate: Item {
        id: card
        required property int index          // pool slot, not a wallpaper index
        readonly property bool live: index < av.ringSize
        readonly property int n: Math.max(1, av.ringSize)
        // continuous offset from the open position, in [-n/2, n/2)
        readonly property real o: av._mod(index - av.pos + n / 2, n) - n / 2
        readonly property real a: Math.abs(o)
        readonly property int s: Math.round(o + (av.pos - Math.floor(av.pos)))
        readonly property int modelIndex: live ? av._mod(Math.round(av.pos + o), av.count) : -1
        readonly property var m: av._rev >= 0 && live && av.model && modelIndex >= 0 && modelIndex < av.count ? av.model.get(modelIndex) : null
        readonly property bool selected: live && av.currentIndex === modelIndex
        readonly property bool isCurrent: av.isApplied(m)
        readonly property real hs: 1 - 0.035 * Math.min(a, 5)     // slight fan: farther = shorter

        visible: live && opacity > 0.01
        x: live ? (av.lefts[s] !== undefined ? av.lefts[s] : -10000) : -10000
        width: av.widthAt(o)
        height: Math.round(av.cardH * hs)
        y: (av.cardH - height) / 2
        z: Math.round(1000 - a * 10)
        // the slot that's about to wrap to the other side fades; so do cards at the view edges
        readonly property real ringFade: Math.max(0, Math.min(1, n / 2 - a))
        readonly property real cx: x + width / 2
        readonly property real edgeFade: Math.max(0, Math.min(1, (Math.min(cx, av.width - cx) + 20) / 60))
        opacity: (av.liftedIndex === modelIndex ? 0 : 1) * ringFade * edgeFade

        Rectangle {
          id: frame
          anchors.fill: parent
          radius: av.radius
          antialiasing: true
          color: av.colors ? av.colors.surfaceContainerHigh : "#2a2a2b"
        }

        // image at the open size, centred: a folded strip shows the middle of the picture
        Item {
          id: imgBox
          anchors.fill: parent
          clip: true
          visible: !av.fx
          layer.enabled: av.fx
          layer.smooth: true
          Image {
            id: img
            anchors.centerIn: parent
            width: av.openW
            height: parent.height
            source: card.m && card.m.thumb ? ImageService.fileUrl(card.m.thumb) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            sourceSize.width: 640
            sourceSize.height: 360
            opacity: status === Image.Ready ? 1 : 0
          }
        }
        Rectangle {
          id: imgMask
          anchors.fill: parent
          radius: frame.radius
          visible: false
          layer.enabled: av.fx
        }
        MultiEffect {
          visible: av.fx
          anchors.fill: parent
          source: imgBox
          maskEnabled: true
          maskSource: imgMask
        }

        // folded strips dim with distance
        Rectangle {
          anchors.fill: parent
          radius: frame.radius
          antialiasing: true
          color: "#000000"
          opacity: Math.min(0.62, card.a * 0.22)
        }

        // ring: open = primary all round, applied strip = tertiary edge
        Rectangle {
          anchors.fill: parent
          anchors.margins: card.selected ? -3 : 0
          radius: frame.radius + (card.selected ? 3 : 0)
          antialiasing: true
          color: "transparent"
          border.width: card.selected ? 3 : (card.isCurrent ? 2 : 0)
          border.color: !av.colors ? "#9499b2"
            : card.selected ? av.colors.primary
            : av.colors.alpha(av.colors.tertiary, 0.95)
        }

        ThumbBadges {
          anchors.fill: parent
          opacity: Math.max(0, 1 - card.a * 2)
          visible: opacity > 0
          colors: av.colors
          kind: av.kindOf(card.m)
          favourite: av.isFavourite(card.m)
          applied: card.isCurrent
          inset: 10
        }

        MouseArea {
          id: cardMouse
          // only live slots carry a name, so each wallpaper index is on one delegate at most
          objectName: card.live ? "card-" + card.modelIndex : ""
          anchors.fill: parent
          enabled: card.live
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          onClicked: function(mouse) {
            if (card.modelIndex < 0) return
            if (mouse.button === Qt.LeftButton && !card.selected) {
              av.keyboardNav = false
              av.currentIndex = card.modelIndex
            } else {
              av.click(cardMouse, mouse, card.modelIndex)
            }
          }
        }
      }
    }
  }

  // ── caption: the open card's name ──
  Rectangle {
    visible: !!av.currentItem
    anchors.horizontalCenter: parent.horizontalCenter
    y: ring.y + av.cardH + 14
    width: Math.min(av.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: av.colors ? av.colors.alpha(av.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: av.currentItem ? (av.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: av.colors ? av.colors.font : "monospace"
      font.pixelSize: 12
      color: av.colors ? av.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad, either axis: one notch = one card, wrapping
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      av.keyboardNav = false
      av._step(n)
    }
  }
}
