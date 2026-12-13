pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"
import "MinimalLogic.js" as L

// The "Walls" group (minimalUi.view brick / masonry / justified / cylinder): one file, the
// registry entry picks the arrangement with options.layout.
//   brick      rows of 16:9 cards, every other row shifted half a card
//   masonry    equal-width columns, each card at the wallpaper's own shape, shortest column first
//   justified  rows that exactly fill the width, each card at its own shape (last row ragged)
//   cylinder   the wall wrapped round a vertical drum that turns as you browse
// The three flat walls compute a rect per card in JS (_build) and put them in a Flickable;
// only cards near the viewport load their content. The drum is a recycled pool of columns
// placed from one continuous angle. See WallView.
WallView {
  id: v

  readonly property string layout: String(opt("layout", "brick"))
  readonly property bool isCyl: layout === "cylinder"
  readonly property bool isFlat: !isCyl
  // masonry / justified need each wallpaper's real shape (thumbs are cropped to 16:9)
  readonly property bool needsAspect: layout === "masonry" || layout === "justified"

  readonly property real rowHeight: Math.max(90, Math.min(320, Number(opt("rowHeight", 170))))
  readonly property int columns: Math.max(2, Math.min(9, Math.round(Number(opt("columns", 5)))))
  readonly property int cylRows: Math.max(1, Math.min(5, Math.round(Number(opt("rows", 3)))))
  readonly property real curve: Math.max(0.3, Math.min(1.6, Number(opt("curve", 1))))

  property real gap: 12
  property real fade: 72            // px of fade at top and bottom (flat walls)
  readonly property real _pad: fade * 0.6

  implicitWidth: availWidth
  implicitHeight: isCyl ? Math.min(availHeight, 600) : Math.min(availHeight, 760)
  framed: isFlat
  navHint: isCyl ? "←→ turn  ↑↓ row" : "←→ next  ↑↓ " + (layout === "masonry" ? "column" : "row")
  busy: isCyl ? cylAnim.running : (flick.moving || scrollAnim.running || wheelAnim.running)

  // ══════════════════════════ navigation ══════════════════════════
  function navigate(key) {
    keyboardNav = true
    if (count <= 0) return true
    if (currentIndex < 0 || currentIndex >= count) { currentIndex = 0; _afterNav(0); return true }
    const n = isCyl ? _cylNav(currentIndex, key) : _flatNav(currentIndex, key)
    if (n >= 0) { currentIndex = n; _afterNav(n) }
    return true
  }
  function _afterNav(n) { if (isFlat) ensureVisible(n) }   // the drum follows currentIndex itself

  function positionAt(idx) {
    if (idx < 0) return
    if (isCyl) {
      cylAnim.stop()
      pos = Math.floor(idx / cylRows)
      return
    }
    if (!_rects[idx]) { _pendingPos = idx; return }
    scrollAnim.stop()
    wheelAnim.stop()
    const r = _rects[idx]
    flick.contentY = _clampY(r.y + r.h / 2 - flick.height / 2)
    _updateRange()
  }

  // ══════════════════════════ flat walls ══════════════════════════
  property var _rects: []           // [{x, y, w, h}] per model index
  property var _lineOf: []          // row (brick/justified) or column (masonry) per index
  property var _lines: []           // indices per row / column, in order
  property real _contentH: 0
  property int _layoutRev: 0
  property int _lo: 0               // index range whose cards are loaded
  property int _hi: -1
  property int _pendingPos: -1
  property bool _animLayout: false  // aspect arrivals glide the cards; resizes snap

  // original aspect (w/h) per path, filled by the probes below
  property var _aspects: ({})

  function _aspectOf(m) {
    if (!m || m.type !== "static" || !m.path) return 16 / 9
    const a = _aspects[m.path]
    return a ? a : 16 / 9
  }
  function _clampAr(a) { return Math.max(0.42, Math.min(3.6, a)) }

  // Pure layout: model + aspects + width -> rects. Returns {rects, lineOf, lines, height}.
  function _build(kind, items, W) {
    const g = gap, pad = _pad, side = 10
    const avail = Math.max(60, W - 2 * side)
    const rects = new Array(items.length)
    const lineOf = new Array(items.length)
    const lines = []
    let height = pad
    if (kind === "masonry") {
      const cols = columns
      const cw = (avail - g * (cols - 1)) / cols
      const colY = []
      for (let c = 0; c < cols; c++) { colY.push(pad); lines.push([]) }
      for (let i = 0; i < items.length; i++) {
        let c = 0
        for (let k = 1; k < cols; k++) if (colY[k] < colY[c] - 0.5) c = k
        const h = Math.round(cw / _clampAr(items[i]))
        rects[i] = { x: side + c * (cw + g), y: colY[c], w: cw, h: h }
        lineOf[i] = c
        lines[c].push(i)
        colY[c] += h + g
      }
      for (let c = 0; c < cols; c++) height = Math.max(height, colY[c] - g)
    } else if (kind === "justified") {
      const target = rowHeight
      let y = pad, start = 0
      while (start < items.length) {
        // take cards until the row at target height is at least as wide as the view
        let sum = 0, end = start
        while (end < items.length) {
          sum += _clampAr(items[end])
          end++
          if (sum * target + g * (end - start - 1) >= avail) break
        }
        const n = end - start
        const full = sum * target + g * (n - 1) >= avail
        // a full row scales to the exact width; the last (short) row keeps the target height
        const h = full ? (avail - g * (n - 1)) / sum : target
        let x = side
        const row = []
        for (let i = start; i < end; i++) {
          const w = _clampAr(items[i]) * h
          rects[i] = { x: x, y: y, w: (i === end - 1 && full) ? side + avail - x : w, h: h }
          lineOf[i] = lines.length
          row.push(i)
          x += w + g
        }
        lines.push(row)
        y += h + g
        start = end
      }
      height = items.length ? y - g : pad
    } else {   // brick
      let ch = rowHeight, cw = Math.round(ch * 16 / 9)
      if (cw * 1.5 + g > avail) { cw = Math.max(40, (avail - g) / 1.5); ch = cw * 9 / 16 }
      const step = cw + g
      const n = Math.max(1, Math.floor((avail - step / 2 + g) / step))
      const total = n * step - g + step / 2
      const x0 = side + (avail - total) / 2
      let y = pad
      for (let i = 0; i < items.length; i++) {
        const r = Math.floor(i / n), c = i % n
        if (c === 0) lines.push([])
        rects[i] = { x: x0 + (r % 2 ? step / 2 : 0) + c * step, y: pad + r * (ch + g), w: cw, h: ch }
        lineOf[i] = r
        lines[r].push(i)
      }
      height = items.length ? pad + lines.length * (ch + g) - g : pad
    }
    return { rects: rects, lineOf: lineOf, lines: lines, height: height + pad }
  }

  function _relayout() {
    if (!isFlat || !model || width <= 0) return
    const n = model.count
    const items = new Array(n)
    for (let i = 0; i < n; i++) items[i] = needsAspect ? _aspectOf(model.get(i)) : 16 / 9
    // keep the selected card where it is on screen across the relayout
    const ci = currentIndex
    const old = (ci >= 0 && _rects[ci]) ? _rects[ci].y - flick.contentY : NaN
    const res = _build(layout, items, width)
    _rects = res.rects
    _lineOf = res.lineOf
    _lines = res.lines
    _contentH = res.height
    _layoutRev++
    if (_pendingPos >= 0 && _pendingPos < n) {
      const p = _pendingPos
      _pendingPos = -1
      positionAt(p)
    } else if (!isNaN(old) && _rects[ci] && !scrollAnim.running) {
      flick.contentY = _clampY(_rects[ci].y - old)
    } else {
      flick.contentY = _clampY(flick.contentY)
    }
    _updateRange()
    _animLayout = false
  }
  function _scheduleRelayout() { Qt.callLater(_relayout) }

  function _rectAt(i, rev) { return _rects[i] || { x: 0, y: 0, w: 0, h: 0 } }
  function _clampY(y) { return Math.max(0, Math.min(Math.max(0, _contentH - flick.height), y)) }

  // indices whose rects come within a screen of the viewport (masonry isn't sorted by y,
  // so scan; a few thousand comparisons per row crossed is nothing)
  function _updateRange() {
    if (!isFlat) return
    const m = Math.max(200, flick.height * 0.75)
    const top = flick.contentY - m, bot = flick.contentY + flick.height + m
    let lo = -1, hi = -1
    for (let i = 0; i < _rects.length; i++) {
      const r = _rects[i]
      if (r && r.y + r.h >= top && r.y <= bot) { if (lo < 0) lo = i; hi = i }
    }
    if (lo !== _lo || hi !== _hi) { _lo = lo < 0 ? 0 : lo; _hi = hi }
  }

  function _centre(i) { const r = _rects[i]; return r ? { x: r.x + r.w / 2, y: r.y + r.h / 2 } : { x: 0, y: 0 } }
  function _nearestIn(list, cx) {
    let best = -1, bd = 1e12
    for (let k = 0; k < list.length; k++) {
      const d = Math.abs(_centre(list[k]).x - cx)
      if (d < bd) { bd = d; best = list[k] }
    }
    return best
  }
  function _vertStep(i, dir) {
    if (!_rects[i]) return i
    if (layout === "masonry") {
      const col = _lines[_lineOf[i]] || []
      const k = col.indexOf(i) + dir
      return k >= 0 && k < col.length ? col[k] : i
    }
    const r = _lineOf[i] + dir
    if (r < 0 || r >= _lines.length) return i
    return _nearestIn(_lines[r], _centre(i).x)
  }
  function _flatNav(i, key) {
    switch (key) {
    case "left": return Math.max(0, i - 1)
    case "right": return Math.min(count - 1, i + 1)
    case "up": return _vertStep(i, -1)
    case "down": return _vertStep(i, 1)
    case "home": return 0
    case "end": return count - 1
    case "pageup": case "pagedown": {
      const dir = key === "pageup" ? -1 : 1
      const y0 = _centre(i).y, want = Math.max(rowHeight, flick.height * 0.8)
      let n = i
      for (let guard = 0; guard < 200; guard++) {
        const nx = _vertStep(n, dir)
        if (nx === n) break
        n = nx
        if (Math.abs(_centre(n).y - y0) >= want) break
      }
      return n
    }
    }
    return i
  }

  // Scroll just enough that the selected card sits clear of the faded edges.
  // Works from the running animation's target so held keys don't stutter.
  function ensureVisible(idx) {
    const r = _rects[idx]
    if (!r) return
    keyboardNav = true
    const pad = fade * 0.8
    const cur = scrollAnim.running ? scrollAnim.to : flick.contentY
    let target = cur
    if (r.h + 2 * pad > flick.height) target = r.y + r.h / 2 - flick.height / 2
    else if (r.y - pad < cur) target = r.y - pad
    else if (r.y + r.h + pad > cur + flick.height) target = r.y + r.h + pad - flick.height
    target = _clampY(target)
    wheelAnim.stop()
    if (Math.abs(target - cur) > 0.5) { scrollAnim.to = target; scrollAnim.restart() }
  }

  onWidthChanged: _scheduleRelayout()
  // the four entries share this file, so switching between them may keep this instance
  onLayoutChanged: { _pendingPos = currentIndex; _scheduleRelayout(); if (isCyl && currentIndex >= 0) positionAt(currentIndex) }
  onRowHeightChanged: _scheduleRelayout()
  onColumnsChanged: _scheduleRelayout()
  onModelChanged: { _scheduleRelayout(); _refillProbes() }
  onCountChanged: { _scheduleRelayout(); _refillProbes() }
  Connections {
    target: v.model
    ignoreUnknownSignals: true
    function onDataChanged() { v._scheduleRelayout() }
    function onRowsMoved() { v._scheduleRelayout() }
  }
  Component.onCompleted: { _scheduleRelayout(); _refillProbes() }

  // ── aspect probes: a few tiny decodes of the original files at a time ──
  property var _probeQueue: []
  property int _probeHead: 0
  function _refillProbes() {
    if (!needsAspect || !model) return
    const q = [], seen = {}
    for (let i = 0; i < model.count; i++) {
      const m = model.get(i)
      if (m.type === "static" && m.path && !_aspects[m.path] && !seen[m.path]) { seen[m.path] = true; q.push(m.path) }
    }
    _probeQueue = q
    _probeHead = 0
    for (let k = 0; k < probes.count; k++) {
      const p = probes.itemAt(k)
      if (p && p.path === "") p.path = _takeProbe()
    }
  }
  onNeedsAspectChanged: _refillProbes()
  function _takeProbe() {
    while (_probeHead < _probeQueue.length) {
      const p = _probeQueue[_probeHead++]
      if (!_aspects[p]) return p
    }
    return ""
  }
  function _gotAspect(path, a) {
    if (!path || !(a > 0)) return
    _aspects[path] = a
    // only a shape change moves anything
    if (Math.abs(a - 16 / 9) > 0.01) { _animLayout = true; aspectTimer.restart() }
  }
  Timer { id: aspectTimer; interval: 100; onTriggered: v._relayout() }

  Repeater {
    id: probes
    model: v.needsAspect ? 4 : 0
    delegate: Image {
      required property int index
      property string path: ""
      visible: false
      asynchronous: true
      cache: false
      sourceSize.width: 96
      source: path ? ImageService.fileUrl(path) : ""
      onStatusChanged: {
        if (status !== Image.Ready && status !== Image.Error) return
        const done = path
        const a = status === Image.Ready && implicitHeight > 0 ? implicitWidth / implicitHeight : 16 / 9
        v._gotAspect(done, a)
        path = v._takeProbe()
      }
      Component.onCompleted: if (path === "") path = v._takeProbe()
    }
  }

  Item {
    id: flatRoot
    visible: v.isFlat
    anchors.fill: parent
    layer.enabled: v.fx && v.isFlat
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: fadeMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }

    Flickable {
      id: flick
      anchors.fill: parent
      contentWidth: width
      contentHeight: v._contentH
      boundsBehavior: Flickable.StopAtBounds
      flickDeceleration: 3000
      maximumFlickVelocity: 12000
      clip: !v.fx
      interactive: v.isFlat
      onContentYChanged: v._updateRange()
      onHeightChanged: v._updateRange()

      NumberAnimation { id: scrollAnim; target: flick; property: "contentY"; duration: 220; easing.type: Easing.OutCubic }
      NumberAnimation { id: wheelAnim; target: flick; property: "contentY"; duration: 160; easing.type: Easing.OutQuad }
      property real _wheelTarget: 0
      // same feel as WallGrid: a notch glides ~two rows, touchpads scroll by pixels
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: v.isFlat
        onWheel: function(ev) {
          if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
            wheelAnim.stop()
            flick.contentY = v._clampY(flick.contentY - ev.pixelDelta.y * 2.5)
            return
          }
          const step = v.layout === "masonry" ? flick.height * 0.4 : (v.rowHeight + v.gap) * 2
          const from = wheelAnim.running ? flick._wheelTarget : flick.contentY
          flick._wheelTarget = v._clampY(from - ev.angleDelta.y / 120 * step)
          scrollAnim.stop()
          wheelAnim.stop()
          wheelAnim.to = flick._wheelTarget
          wheelAnim.start()
        }
      }

      Repeater {
        model: v.isFlat ? v.model : null
        delegate: Item {
          id: cell
          required property int index
          required property var model
          readonly property var r: v._rectAt(index, v._layoutRev)
          readonly property bool live: index >= v._lo && index <= v._hi
          readonly property bool selected: v.currentIndex === index
          x: r.x; y: r.y; width: r.w; height: r.h
          z: selected ? 2 : 1
          visible: live
          Behavior on x { enabled: cell.live && v._animLayout; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
          Behavior on y { enabled: cell.live && v._animLayout; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
          Behavior on width { enabled: cell.live && v._animLayout; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
          Behavior on height { enabled: cell.live && v._animLayout; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

          Loader {
            anchors.fill: parent
            active: cell.live
            sourceComponent: Component {
              Item {
                id: flatCard
                readonly property bool isCurrent: v.isApplied(cell.model)
                // a card at a shape far from 16:9 shows the original (the thumb is a 16:9 crop)
                readonly property real ar: cell.height > 0 ? cell.width / cell.height : 16 / 9
                readonly property bool useOrig: v.needsAspect && cell.model.type === "static"
                                                && !!cell.model.path && Math.abs(ar - 16 / 9) > 0.12

                Item {
                  id: card
                  anchors.fill: parent
                  opacity: v.liftedIndex === cell.index ? 0 : 1
                  scale: cell.selected ? 1.04 : 1.0
                  Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                  Rectangle {
                    id: frame
                    anchors.fill: parent
                    radius: v.cardRadius
                    color: v.colors ? v.colors.alpha(v.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
                  }
                  Item {
                    id: imgBox
                    anchors.fill: parent
                    visible: !v.fx
                    layer.enabled: v.fx
                    Image {
                      id: img
                      anchors.fill: parent
                      source: flatCard.useOrig ? ImageService.fileUrl(cell.model.path)
                            : cell.model.thumb ? ImageService.fileUrl(cell.model.thumb) : ""
                      fillMode: Image.PreserveAspectCrop
                      asynchronous: true
                      cache: false
                      sourceSize.width: flatCard.useOrig ? 640 : 480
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
                  Rectangle {
                    anchors.fill: parent
                    anchors.margins: -3
                    radius: frame.radius + 3
                    color: "transparent"
                    border.width: cell.selected ? 2.5 : (flatCard.isCurrent ? 2 : 0)
                    border.color: !v.colors ? "#9499b2"
                      : cell.selected ? v.colors.primary
                      : v.colors.alpha(v.colors.tertiary, 0.9)
                    Behavior on border.width { NumberAnimation { duration: 140 } }
                  }
                  ThumbBadges {
                    anchors.fill: parent
                    colors: v.colors
                    kind: v.kindOf(cell.model)
                    favourite: v.isFavourite(cell.model)
                    applied: flatCard.isCurrent
                  }
                }

                MouseArea {
                  id: cardMouse
                  objectName: "card-" + cell.index   // WallView.cardRect() finds it
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  onContainsMouseChanged: if (containsMouse) v.hoverSelect(cardMouse, cardMouse.mouseX, cardMouse.mouseY, cell.index)
                  onPositionChanged: function(mouse) { v.hoverSelect(cardMouse, mouse.x, mouse.y, cell.index) }
                  onClicked: function(mouse) { v.click(cardMouse, mouse, cell.index) }
                }
              }
            }
          }
        }
      }
    }
  }

  // vertical alpha mask: transparent -> opaque over `fade` px at both ends
  Item {
    id: fadeMask
    anchors.fill: parent
    layer.enabled: v.isFlat
    visible: false
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: Math.min(0.45, v.fade / Math.max(1, v.height)); color: "white" }
        GradientStop { position: Math.max(0.55, 1 - v.fade / Math.max(1, v.height)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }

  // ══════════════════════════ cylinder ══════════════════════════
  // Columns of cylRows cards sit on a drum of radius R; column c is at angle
  // (c - pos) * dTheta. pos glides to the selected column; a pool of column slots
  // around pos is reassigned as it turns.
  property real pos: 0
  readonly property real _capH: 40
  readonly property real _cylGap: 10
  readonly property real _cardH0: Math.max(40, (height - _capH - 24 - _cylGap * (cylRows - 1)) / cylRows)
  readonly property real cylCardW: Math.round(Math.min(_cardH0 * 16 / 9, width * 0.24))
  readonly property real cylCardH: Math.round(cylCardW * 9 / 16)
  readonly property real _colH: cylRows * cylCardH + (cylRows - 1) * _cylGap
  readonly property real _R: Math.max(cylCardW * 1.2, width * 0.42 / curve)
  readonly property real _dTheta: (cylCardW + _cylGap * 1.6) / _R
  readonly property int _cols: Math.ceil(count / cylRows)
  readonly property int _half: Math.min(60, Math.ceil((95 * Math.PI / 180) / Math.max(0.01, _dTheta)) + 1)
  readonly property int _pool: 2 * _half + 1

  function _cylNav(i, key) {
    const rr = cylRows
    switch (key) {
    case "left": return i - rr >= 0 ? i - rr : i
    case "right": return i + rr < count ? i + rr : (Math.floor(i / rr) < _cols - 1 ? count - 1 : i)
    case "up": return i % rr > 0 ? i - 1 : i
    case "down": return i % rr < rr - 1 && i + 1 < count ? i + 1 : i
    case "home": return 0
    case "end": return count - 1
    case "pageup": return Math.max(i % rr, i - rr * 5)
    case "pagedown": return Math.min(count - 1, i + rr * 5)
    }
    return i
  }
  function _cylGlide() {
    if (!isCyl || currentIndex < 0) return
    const to = Math.floor(currentIndex / cylRows)
    if (Math.abs(to - pos) < 0.001) { cylAnim.stop(); return }
    cylAnim.stop()
    cylAnim.to = to
    cylAnim.start()
  }
  onCurrentIndexChanged: _cylGlide()
  onCylRowsChanged: if (isCyl && currentIndex >= 0) positionAt(currentIndex)
  NumberAnimation { id: cylAnim; target: v; property: "pos"; duration: 380; easing.type: Easing.OutCubic }

  Item {
    id: cylRoot
    visible: v.isCyl
    anchors.fill: parent
    readonly property real cy: (v.height - v._capH) / 2

    Repeater {
      model: v.isCyl ? v._pool : 0
      delegate: Item {
        id: slot
        required property int index
        readonly property int base: Math.round(v.pos) - v._half
        readonly property int col: base + ((index - base) % v._pool + v._pool) % v._pool
        readonly property real theta: (col - v.pos) * v._dTheta
        readonly property real c: Math.cos(theta)
        readonly property real depth: 0.74 + 0.26 * Math.max(0, c)     // nearer = bigger
        readonly property real px: v.width / 2 + v._R * Math.sin(theta)
        // fade out round the back and near the view's left/right edges
        readonly property real edge: Math.max(0, Math.min(1, (Math.min(px, v.width - px) + v.cylCardW * 0.2) / (v.cylCardW * 0.6)))
        readonly property real vis: Math.max(0, Math.min(1, (c + 0.087) / 0.25)) * edge
        visible: col >= 0 && col < v._cols && vis > 0.01 && Math.abs(theta) < 95 * Math.PI / 180
        width: v.cylCardW
        height: v._colH
        x: px - width / 2
        y: cylRoot.cy - height / 2
        z: Math.round(c * 1000)
        opacity: vis
        transform: Scale {
          origin.x: slot.width / 2
          origin.y: slot.height / 2
          xScale: Math.max(0.02, slot.c) * slot.depth
          yScale: slot.depth
        }

        Repeater {
          model: v.cylRows
          delegate: Item {
            id: cc
            required property int index
            readonly property int idx: slot.col * v.cylRows + index
            readonly property bool exists: slot.col >= 0 && idx < v.count
            readonly property var item: exists && v.model ? v.model.get(idx) : null
            readonly property bool selected: v.currentIndex === idx
            readonly property bool isCurrent: v.isApplied(item)
            visible: exists
            width: v.cylCardW
            height: v.cylCardH
            y: index * (v.cylCardH + v._cylGap)

            Item {
              id: ccard
              anchors.fill: parent
              opacity: v.liftedIndex === cc.idx ? 0 : 1

              Rectangle {
                id: cframe
                anchors.fill: parent
                radius: v.cardRadius
                antialiasing: true
                color: v.colors ? v.colors.surfaceContainerHigh : "#2a2a2b"
              }
              Item {
                id: cimgBox
                anchors.fill: parent
                visible: !v.fx
                layer.enabled: v.fx
                layer.smooth: true
                Image {
                  id: cimg
                  anchors.fill: parent
                  source: cc.item && cc.item.thumb ? ImageService.fileUrl(cc.item.thumb) : ""
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  cache: false
                  smooth: true
                  sourceSize.width: 480
                  sourceSize.height: 270
                }
              }
              Rectangle {
                id: cimgMask
                anchors.fill: parent
                radius: cframe.radius
                visible: false
                layer.enabled: v.fx
              }
              MultiEffect {
                visible: v.fx
                anchors.fill: parent
                source: cimgBox
                maskEnabled: true
                maskSource: cimgMask
                opacity: cimg.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
              }
              // the drum's sides fall into shadow
              Rectangle {
                anchors.fill: parent
                radius: cframe.radius
                antialiasing: true
                color: "#000000"
                opacity: Math.min(0.75, (1 - slot.c) * 0.75)
              }
              Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: cframe.radius + 3
                antialiasing: true
                color: "transparent"
                border.width: cc.selected ? 3 : (cc.isCurrent ? 2 : 0)
                border.color: !v.colors ? "#9499b2"
                  : cc.selected ? v.colors.primary
                  : v.colors.alpha(v.colors.tertiary, 0.9)
                Behavior on border.width { NumberAnimation { duration: 140 } }
              }
              ThumbBadges {
                anchors.fill: parent
                opacity: Math.max(0, (slot.c - 0.4) / 0.6)
                colors: v.colors
                kind: v.kindOf(cc.item)
                favourite: v.isFavourite(cc.item)
                applied: cc.isCurrent
              }
            }

            // left: the selected card applies, others turn the drum to them; right: flip
            MouseArea {
              id: ccMouse
              objectName: cc.exists ? "card-" + cc.idx : ""   // WallView.cardRect() finds it
              anchors.fill: parent
              enabled: cc.exists && slot.c > 0
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              onClicked: function(mouse) {
                if (mouse.button === Qt.LeftButton && !cc.selected) {
                  v.keyboardNav = false
                  v.currentIndex = cc.idx
                } else {
                  v.click(ccMouse, mouse, cc.idx)
                }
              }
            }
          }
        }
      }
    }

    // caption: name of the selected card
    Rectangle {
      visible: v.isCyl && !!v.currentItem
      anchors.horizontalCenter: parent.horizontalCenter
      y: cylRoot.cy + v._colH / 2 + 12
      width: Math.min(v.width * 0.6, capText.implicitWidth + 28)
      height: 26
      radius: 13
      color: v.colors ? v.colors.alpha(v.colors.surface, 0.72) : "#b8131315"
      Text {
        id: capText
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 28)
        text: v.currentItem ? (v.currentItem.name || "") : ""
        elide: Text.ElideMiddle
        font.family: v.colors ? v.colors.font : "monospace"
        font.pixelSize: 12
        color: v.colors ? v.colors.surfaceText : "#e4e4e6"
      }
    }

    // wheel / touchpad: one notch turns the drum one column
    RowWheel {
      anchors.fill: parent
      z: 5
      enabled: v.isCyl
      onStep: function(n) {
        if (v.count === 0) return
        v.keyboardNav = false
        const from = v.currentIndex < 0 ? 0 : v.currentIndex
        v.currentIndex = Math.max(0, Math.min(v.count - 1, from + n * v.cylRows))
      }
    }
  }
}
