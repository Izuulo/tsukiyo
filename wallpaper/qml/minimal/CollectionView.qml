pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// Collection (minimalUi.view "collection"): wallpapers gathered into tilted piles, like
// photos tossed in stacks. Piles sit in one horizontal row; the pile holding the selection
// is "open" and fans its cards out in an arc so each one can be picked, the others stay
// stacked (top card + the edges of the ones under it, with a count).
// Grouping (opt groupBy): "count" = runs of perPile model items, "colour" = item.hue groups,
// "type" = Pictures / Videos / Engine. Groups bigger than perPile split into several piles,
// so a pile never builds more than perPile cards. Model order is kept inside each pile.
// Keys: ←→ step through cards (crossing into the next pile at the ends), ↑↓ / PgUp PgDn
// jump a pile. Left click selects, on the selected card applies; right click flips.
// Every pile slot has the same width, so pile index -> x is linear (like Coverflow); the
// open pile's extra width comes from pushing its neighbours aside with an x offset.
WallView {
  id: v

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, 540)
  framed: false
  navHint: "←→ cards · ↑↓ piles"
  busy: scrollAnim.running

  // ── options ──
  readonly property int perPile: Math.max(3, Math.min(12, Math.round(Number(opt("perPile", 6)) || 6)))
  readonly property real tilt: Math.max(0, Math.min(20, Number(opt("tilt", 8)) || 0))
  readonly property string groupBy: String(opt("groupBy", "count"))

  // ── geometry ──
  readonly property real captionH: 44
  readonly property real stripH: Math.max(160, height - captionH)
  readonly property real cardH: Math.round(Math.max(60, Math.min(stripH * 0.5, width * 0.12)))
  readonly property real cardW: Math.round(cardH * 16 / 9)
  readonly property real closedScale: 0.62
  readonly property real slotW: Math.round(cardW * closedScale + Math.max(48, cardW * 0.22))
  readonly property real centreY: Math.round(stripH * 0.46)
  readonly property real dur: 280
  cardRadius: colors ? colors.radiusThumb : 12

  // open pile fan: horizontal step between cards and the total width it takes
  function fanStep(n) {
    if (n <= 1) return 0
    const maxSpread = Math.max(cardW * 1.4, width * 0.46)
    return Math.min(cardW * 0.56, (maxSpread - cardW) / (n - 1))
  }
  function fanWidth(n) { return cardW + fanStep(n) * Math.max(0, n - 1) + cardW * 0.25 }

  // ── piles ──
  // piles: [{ idx: [model indices], label, group }]; _pileOf / _slotOf: model index -> pile / slot
  property var piles: []
  property var _pileOf: []
  property var _slotOf: []
  property int _rev: 0
  readonly property int openPile: (currentIndex >= 0 && currentIndex < _pileOf.length) ? _pileOf[currentIndex] : -1
  readonly property int openN: openPile >= 0 && openPile < piles.length ? piles[openPile].idx.length : 0
  // how far the open pile pushes each neighbour aside
  readonly property real push: openPile >= 0 ? Math.max(0, (fanWidth(openN) - slotW) / 2) : 0

  readonly property var hueNames: ["Red", "Orange", "Yellow", "Lime", "Green", "Mint",
                                   "Cyan", "Azure", "Blue", "Violet", "Magenta", "Rose", "Mono"]

  function _rebuild() {
    const n = count
    const per = perPile
    const out = []
    const pileOf = new Array(n)
    const slotOf = new Array(n)
    const push = function(idxs, label, group) {
      for (let s = 0; s < idxs.length; s += per) {
        const chunk = idxs.slice(s, s + per)
        const part = Math.floor(s / per)
        const parts = Math.ceil(idxs.length / per)
        out.push({ idx: chunk, group: group,
                   label: parts > 1 ? label + " " + (part + 1) + "/" + parts : label })
      }
    }
    if (n > 0 && (groupBy === "colour" || groupBy === "type")) {
      const buckets = {}
      const order = groupBy === "colour"
        ? [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
        : ["static", "video", "we"]
      for (let i = 0; i < n; i++) {
        const m = model.get(i)
        let key
        if (groupBy === "colour") {
          const h = Number(m.hue)
          key = (isFinite(h) && h >= 0 && h <= 12) ? Math.round(h) : 12
        } else {
          key = m.type === "we" ? "we" : (m.type === "video" || m.videoFile) ? "video" : "static"
        }
        if (!buckets[key]) buckets[key] = []
        buckets[key].push(i)
      }
      const typeNames = { static: "Pictures", video: "Videos", we: "Engine" }
      for (let k = 0; k < order.length; k++) {
        const b = buckets[order[k]]
        if (!b || !b.length) continue
        push(b, groupBy === "colour" ? hueNames[order[k]] : typeNames[order[k]], String(order[k]))
      }
    } else {
      for (let s = 0; s < n; s += per) {
        const chunk = []
        for (let i = s; i < Math.min(n, s + per); i++) chunk.push(i)
        out.push({ idx: chunk, group: "", label: (s + 1) + "–" + Math.min(n, s + per) })
      }
    }
    for (let p = 0; p < out.length; p++)
      for (let k = 0; k < out[p].idx.length; k++) { pileOf[out[p].idx[k]] = p; slotOf[out[p].idx[k]] = k }
    _pileOf = pileOf
    _slotOf = slotOf
    piles = out
    _rev++
    if (currentIndex >= 0 && currentIndex < n) positionAt(currentIndex)
  }
  property bool _queued: false
  function _queue() {
    if (_queued) return
    _queued = true
    Qt.callLater(function() { v._queued = false; v._rebuild() })
  }
  Component.onCompleted: _rebuild()
  onPerPileChanged: _queue()
  onGroupByChanged: _queue()
  Connections {
    target: v.model
    ignoreUnknownSignals: true
    function onCountChanged() { v._queue() }
    // count piles don't depend on item data: just re-read the cards
    function onDataChanged() { if (v.groupBy === "colour" || v.groupBy === "type") v._queue(); else v._rev++ }
  }

  // ── navigation ──
  function _flatPos(i) {
    // position of model index i in pile order
    let pos = 0
    const p = _pileOf[i]
    for (let q = 0; q < p; q++) pos += piles[q].idx.length
    return pos + _slotOf[i]
  }
  function _atFlat(pos) {
    for (let q = 0; q < piles.length; q++) {
      const len = piles[q].idx.length
      if (pos < len) return piles[q].idx[pos]
      pos -= len
    }
    return -1
  }
  function _pileFirst(p, slot) {
    const pl = piles[Math.max(0, Math.min(piles.length - 1, p))]
    return pl.idx[Math.max(0, Math.min(pl.idx.length - 1, slot))]
  }
  function step(n) {
    if (count === 0 || !piles.length) return
    if (currentIndex < 0 || currentIndex >= _pileOf.length || _pileOf[currentIndex] === undefined) {
      currentIndex = piles[0].idx[0]; return
    }
    const pos = Math.max(0, Math.min(count - 1, _flatPos(currentIndex) + n))
    const to = _atFlat(pos)
    if (to >= 0) currentIndex = to
  }
  function navigate(key) {
    keyboardNav = true
    if (count === 0 || !piles.length) return true
    const cur = currentIndex
    if (cur < 0 || cur >= _pileOf.length || _pileOf[cur] === undefined) { currentIndex = piles[0].idx[0]; return true }
    const p = _pileOf[cur], s = _slotOf[cur]
    const page = Math.max(2, Math.floor(width / slotW) - 2)
    switch (key) {
    case "left": step(-1); break
    case "right": step(1); break
    case "up": currentIndex = _pileFirst(p - 1, s); break
    case "down": currentIndex = _pileFirst(p + 1, s); break
    case "pageup": currentIndex = _pileFirst(p - page, 0); break
    case "pagedown": currentIndex = _pileFirst(p + page, 0); break
    case "home": currentIndex = piles[0].idx[0]; break
    case "end": { const last = piles[piles.length - 1]; currentIndex = last.idx[last.idx.length - 1]; break }
    default: return false
    }
    return true
  }

  // contentX that centres pile p (slots are fixed width, so pile -> x is linear)
  // clamped so the row's ends rest near the view's edges instead of leaving half of it
  // empty; a row narrower than the view is centred as a whole
  function _xFor(p) {
    const pad = slotW * 0.15
    const lo = list.originX - push - pad
    const hi = list.originX + piles.length * slotW + push + pad - list.width
    if (hi <= lo) return (lo + hi) / 2
    return Math.max(lo, Math.min(hi, list.originX + p * slotW - (list.width - slotW) / 2))
  }
  function positionAt(i) {
    if (i < 0 || i >= _pileOf.length || _pileOf[i] === undefined) return
    scrollAnim.stop()
    list.contentX = _xFor(_pileOf[i])
  }
  function _glide() {
    if (openPile < 0) return
    const to = _xFor(openPile)
    if (Math.abs(to - list.contentX) < 0.5) { scrollAnim.stop(); return }
    scrollAnim.stop()
    scrollAnim.to = to
    scrollAnim.start()
  }
  onOpenPileChanged: _glide()
  onWidthChanged: if (!scrollAnim.running && currentIndex >= 0) positionAt(currentIndex)
  onSlotWChanged: if (!scrollAnim.running && currentIndex >= 0) positionAt(currentIndex)

  // deterministic 0..1 noise per wallpaper, so a card keeps its tilt
  function rnd(i, s) {
    const x = Math.sin(i * 127.1 + s * 311.7) * 43758.5453
    return x - Math.floor(x)
  }

  // ── row of piles ──
  ListView {
    id: list
    width: parent.width
    height: v.stripH
    orientation: ListView.Horizontal
    model: v.piles
    interactive: false
    leftMargin: list.width / 2
    rightMargin: list.width / 2
    spacing: 0
    cacheBuffer: Math.round(v.slotW * 2 + v.push)
    highlightRangeMode: ListView.NoHighlightRange
    highlightFollowsCurrentItem: false
    keyNavigationEnabled: false
    boundsBehavior: Flickable.StopAtBounds
    clip: false

    NumberAnimation { id: scrollAnim; target: list; property: "contentX"; duration: v.dur; easing.type: Easing.OutCubic }

    delegate: Item {
      id: pile
      required property int index
      required property var modelData
      width: v.slotW
      height: list.height
      readonly property bool open: v.openPile === index
      readonly property int n: modelData.idx.length
      readonly property int selSlot: open && v.currentIndex >= 0 && v._slotOf[v.currentIndex] !== undefined ? v._slotOf[v.currentIndex] : 0
      // neighbours of the open pile slide aside to make room for its fan
      property real shift: v.openPile < 0 || open ? 0 : (index < v.openPile ? -v.push : v.push)
      Behavior on shift { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }
      // fade out toward the view's left / right edges
      readonly property real _cx: x + shift + width / 2 - list.contentX
      readonly property real edgeFade: open ? 1
        : Math.max(0, Math.min(1, (Math.min(_cx, list.width - _cx) + v.slotW * 0.1) / (v.slotW * 0.6)))
      opacity: edgeFade
      visible: opacity > 0.01
      z: open ? 10 : 1

      Item {
        id: centre
        x: pile.width / 2 + pile.shift
        y: v.centreY
        width: 0
        height: 0

        Repeater {
          model: pile.n
          delegate: Item {
            id: card
            required property int index
            readonly property int mi: pile.modelData.idx[index] !== undefined ? pile.modelData.idx[index] : -1
            readonly property var item: { v._rev; return mi >= 0 && mi < v.count ? v.model.get(mi) : null }
            readonly property bool selected: v.currentIndex === mi
            readonly property bool isCurrent: v.isApplied(item)
            readonly property bool shown: pile.open || index < 4

            // closed: stacked with a jittered tilt and offset; open: fanned in an arc
            readonly property real jr: v.rnd(mi, 1) * 2 - 1
            readonly property real t: index - (pile.n - 1) / 2
            readonly property real fStep: v.fanStep(pile.n)
            readonly property real tx: pile.open
              ? t * fStep
              : (index === 0 ? 0 : (v.rnd(mi, 2) * 2 - 1) * v.cardW * 0.05) + Math.min(index, 3) * v.cardW * 0.012
            readonly property real ty: pile.open
              ? t * t * v.cardH * 0.018 - (selected ? v.cardH * 0.12 : 0)
              : (index === 0 ? 0 : (v.rnd(mi, 3) * 2 - 1) * v.cardH * 0.05) + Math.min(index, 3) * v.cardH * 0.02
            readonly property real rot: pile.open
              ? t * Math.min(5, 1.5 + v.tilt * 0.25) * (selected ? 0.4 : 1) + jr * v.tilt * 0.2
              : jr * v.tilt * (index === 0 ? 0.5 : 1)
            readonly property real sc: pile.open ? (selected ? 1.06 : 0.9) : v.closedScale

            width: v.cardW
            height: v.cardH
            x: tx - width / 2
            y: ty - height / 2
            rotation: rot
            scale: sc
            // open: cards nearer the selected one lie on top, so the fan peaks at the selection
            z: selected ? 1000 : (pile.open ? 100 - Math.abs(index - pile.selSlot) : pile.n - index)
            visible: shown
            // capped below 1 on the software renderer: it treats an opaque rotated card as
            // covering its whole bounding box and skips painting what is under the corners
            opacity: v.liftedIndex === mi ? 0 : (v.fx ? 1 : 0.995)
            Behavior on x { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }
            Behavior on rotation { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }

            // soft drop shadow so stacked cards read as separate photos
            Rectangle {
              anchors.fill: parent
              anchors.margins: -1
              anchors.topMargin: 3
              anchors.bottomMargin: -5
              radius: frame.radius + 2
              color: "#000000"
              opacity: 0.28
            }
            Rectangle {
              id: frame
              anchors.fill: parent
              radius: v.cardRadius
              antialiasing: true
              color: v.colors ? v.colors.surfaceContainerHigh : "#2a2a2b"
            }

            Item {
              id: imgBox
              anchors.fill: parent
              clip: !v.fx
              visible: !v.fx
              layer.enabled: v.fx
              Image {
                id: img
                anchors.fill: parent
                source: card.shown && card.item && card.item.thumb ? ImageService.fileUrl(card.item.thumb) : ""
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
              layer.enabled: v.fx
            }
            MultiEffect {
              visible: v.fx
              anchors.fill: parent
              source: imgBox
              maskEnabled: true
              maskSource: imgMask
              opacity: img.status === Image.Ready ? 1 : 0
              Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            // closed piles sit back a little; cards under the top one darker still
            Rectangle {
              anchors.fill: parent
              radius: frame.radius
              antialiasing: true
              color: "#000000"
              opacity: pile.open ? (card.selected ? 0 : 0.12) : (card.index === 0 ? 0.22 : 0.45)
              Behavior on opacity { NumberAnimation { duration: v.dur } }
            }

            // ring: selected = primary, applied = tertiary
            Rectangle {
              anchors.fill: parent
              anchors.margins: -3
              radius: frame.radius + 3
              antialiasing: true
              color: "transparent"
              border.width: card.selected ? 3 : (card.isCurrent ? 2 : 0)
              border.color: !v.colors ? "#9499b2"
                : card.selected ? v.colors.primary
                : v.colors.alpha(v.colors.tertiary, 0.9)
              Behavior on border.width { NumberAnimation { duration: 140 } }
            }

            ThumbBadges {
              anchors.fill: parent
              visible: pile.open
              colors: v.colors
              kind: v.kindOf(card.item)
              favourite: v.isFavourite(card.item)
              applied: card.isCurrent
            }

            // left: select, on the selected card apply; right: flip. Hover selects
            // only inside the open pile (a closed pile opening would move the row).
            MouseArea {
              id: cardMouse
              objectName: "card-" + card.mi   // WallView.cardRect() finds it
              anchors.fill: parent
              hoverEnabled: pile.open
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              onContainsMouseChanged: if (containsMouse && pile.open) v.hoverSelect(cardMouse, cardMouse.mouseX, cardMouse.mouseY, card.mi)
              onPositionChanged: function(mouse) { if (pile.open) v.hoverSelect(cardMouse, mouse.x, mouse.y, card.mi) }
              onClicked: function(mouse) {
                if (mouse.button === Qt.LeftButton && !card.selected) {
                  v.keyboardNav = false
                  v.currentIndex = card.mi
                } else {
                  v.click(cardMouse, mouse, card.mi)
                }
              }
            }
          }
        }

        // count on a closed pile, at its top-right corner
        Rectangle {
          visible: !pile.open && pile.n > 1
          opacity: pile.open ? 0 : 1
          Behavior on opacity { NumberAnimation { duration: v.dur } }
          x: v.cardW * v.closedScale / 2 - width / 2 + 6
          y: -v.cardH * v.closedScale / 2 - height / 2 - 4
          z: 2000
          width: Math.max(height, countText.implicitWidth + 12)
          height: 20
          radius: 10
          color: v.colors ? v.colors.primary : "#9499b2"
          Text {
            id: countText
            anchors.centerIn: parent
            text: pile.n
            font.family: v.colors ? v.colors.font : "monospace"
            font.pixelSize: 11
            font.weight: Font.Bold
            color: v.colors ? v.colors.surface : "#131315"
          }
        }

        // pile label under it
        Rectangle {
          z: 2000
          x: -width / 2
          y: (pile.open ? v.cardH * 0.5 + v.cardH * 0.018 * Math.pow((pile.n - 1) / 2, 2) + 26
                        : v.cardH * v.closedScale * 0.5 + 22)
          Behavior on y { NumberAnimation { duration: v.dur; easing.type: Easing.OutCubic } }
          width: Math.min(v.slotW * (pile.open ? 3 : 0.95), labelRow.implicitWidth + 20)
          height: 22
          radius: 11
          color: v.colors ? v.colors.alpha(v.colors.surface, pile.open ? 0.8 : 0.6) : "#b8131315"
          Row {
            id: labelRow
            anchors.centerIn: parent
            spacing: 6
            Rectangle {
              visible: v.groupBy === "colour" && pile.modelData.group !== ""
              anchors.verticalCenter: parent.verticalCenter
              width: 8; height: 8; radius: 4
              color: {
                const h = Number(pile.modelData.group)
                return h >= 12 || !isFinite(h) ? "#9a9a9a" : Qt.hsla(h / 12, 0.65, 0.58, 1)
              }
            }
            Text {
              text: pile.modelData.label
              font.family: v.colors ? v.colors.font : "monospace"
              font.pixelSize: 11
              font.weight: pile.open ? Font.DemiBold : Font.Normal
              color: !v.colors ? "#e4e4e6"
                : pile.open ? v.colors.surfaceText : v.colors.alpha(v.colors.surfaceText, 0.7)
            }
          }
        }
      }
    }
  }

  // ── caption: name of the selected card ──
  Rectangle {
    visible: !!v.currentItem
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 8
    width: Math.min(v.width * 0.6, caption.implicitWidth + 28)
    height: 26
    radius: 13
    color: v.colors ? v.colors.alpha(v.colors.surface, 0.72) : "#b8131315"
    Text {
      id: caption
      anchors.centerIn: parent
      width: Math.min(implicitWidth, parent.width - 28)
      text: v.currentItem ? (v.currentItem.name || "") : ""
      elide: Text.ElideMiddle
      font.family: v.colors ? v.colors.font : "monospace"
      font.pixelSize: 12
      color: v.colors ? v.colors.surfaceText : "#e4e4e6"
    }
  }

  // wheel / touchpad: one notch = one card
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) { v.keyboardNav = false; v.step(n) }
  }
}
