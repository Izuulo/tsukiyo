pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"

// The library laid out by date added (minimalUi.view "timeline"): newest first, whatever
// the model's own sort. A thin axis runs across the middle of the view with a labelled tick
// per month (or year, options.bucket); each bucket's cards sit in a block of two rows, one
// above and one below the axis, filled column by column, so the timeline scrolls sideways.
// Undated cards (mtime 0) collect in an "Undated" bucket at the end.
//
// Internally: _order[pos] = model index, _posOf[model index] = pos; position p sits in
// column _colOf[p], row _rowOf[p] (0 top, 1 bottom). Columns are drawn by a fixed pool of
// recycled slots covering the visible range only, so thousands of cards stay cheap.
WallView {
  id: v

  readonly property real cardH: Math.max(100, Math.min(260, Number(opt("size", 150))))
  readonly property real cardW: Math.round(cardH * 16 / 9)
  readonly property string bucketMode: String(opt("bucket", "month")) === "year" ? "year" : "month"
  readonly property real gap: 14
  readonly property real bucketGap: Math.round(Math.max(56, cardW * 0.32))
  readonly property real band: 80          // room between the rows for the axis + labels
  readonly property real pad: 18           // above / below the rows, for the ring and scale
  readonly property real captionHeight: 30
  readonly property real fade: Math.min(260, width * 0.12)
  readonly property real sidePad: Math.round(fade * 0.9)
  readonly property real axisY: pad + cardH + band / 2

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, 2 * cardH + band + 2 * pad + captionHeight)
  framed: true
  navHint: "←→ browse · ↑↓ row · PgUp/PgDn " + (bucketMode === "year" ? "year" : "month")
  busy: scrollAnim.running || flick.moving

  // ══════════════════════════ ordering ══════════════════════════
  property var _order: []      // pos -> model index
  property var _posOf: []      // model index -> pos
  property var _colOf: []      // pos -> column
  property var _rowOf: []      // pos -> 0 (top) | 1 (bottom)
  property var _bucketOfPos: [] // pos -> bucket
  property var _cols: []       // column -> { top, bot, bucket } (model indices, bot -1 = none)
  property var _colX: []       // column -> x of its left edge
  property var _buckets: []    // { label, count, firstPos, firstCol, lastCol }
  property real _contentW: 0
  property int _rev: 0

  readonly property int currentBucket: {
    _rev
    const p = (currentIndex >= 0 && currentIndex < _posOf.length && _posOf[currentIndex] !== undefined) ? _posOf[currentIndex] : -1
    const b = p >= 0 ? _bucketOfPos[p] : undefined
    return b === undefined ? -1 : b
  }

  readonly property var _monthNames: ["January", "February", "March", "April", "May", "June", "July",
    "August", "September", "October", "November", "December"]
  function _secs(t) { t = Number(t) || 0; return t > 1e12 ? t / 1000 : t }
  function _bucketKey(t) {
    if (!(t > 0)) return -1
    const d = new Date(t * 1000)
    return bucketMode === "year" ? d.getFullYear() : d.getFullYear() * 12 + d.getMonth()
  }
  function _bucketLabel(key) {
    if (key < 0) return "Undated"
    if (bucketMode === "year") return String(key)
    return _monthNames[key % 12] + " " + Math.floor(key / 12)
  }

  function _rebuild() {
    const n = model ? model.count : 0
    // keep the selected card where it is on screen across the rebuild
    const ci = currentIndex
    const op = (ci >= 0 && ci < _posOf.length) ? _posOf[ci] : undefined
    const oldX = op !== undefined && _colX.length ? _colX[_colOf[op]] - flick.contentX : NaN
    const items = new Array(n)
    for (let i = 0; i < n; i++) items[i] = { i: i, t: _secs(model.get(i).mtime) }
    // newest first; undated (0) sink to the end; ties keep the model's order
    items.sort(function(a, b) {
      const ua = a.t > 0 ? 0 : 1, ub = b.t > 0 ? 0 : 1
      if (ua !== ub) return ua - ub
      if (a.t !== b.t) return b.t - a.t
      return a.i - b.i
    })
    const order = new Array(n), posOf = new Array(n), colOf = new Array(n), rowOf = new Array(n)
    const bOf = new Array(n)
    const cols = [], colX = [], buckets = []
    let x = sidePad, lastKey = null, k = 0
    for (let p = 0; p < n; p++) {
      const it = items[p]
      order[p] = it.i
      posOf[it.i] = p
      const key = _bucketKey(it.t)
      if (key !== lastKey) {
        if (buckets.length) x += bucketGap - gap
        buckets.push({ label: _bucketLabel(key), count: 0, firstPos: p, firstCol: cols.length, lastCol: cols.length })
        lastKey = key
        k = 0
      }
      const b = buckets.length - 1
      if (k % 2 === 0) {
        colX.push(x)
        cols.push({ top: it.i, bot: -1, bucket: b })
        x += cardW + gap
      } else {
        cols[cols.length - 1].bot = it.i
      }
      colOf[p] = cols.length - 1
      rowOf[p] = k % 2
      bOf[p] = b
      buckets[b].count++
      buckets[b].lastCol = cols.length - 1
      k++
    }
    _order = order; _posOf = posOf; _colOf = colOf; _rowOf = rowOf; _bucketOfPos = bOf
    _cols = cols; _colX = colX; _buckets = buckets
    _contentW = cols.length ? x - gap + sidePad : 0
    _rev++
    if (currentIndex >= n) currentIndex = n - 1
    if (currentIndex >= 0 && currentIndex === ci && !isNaN(oldX) && !scrollAnim.running) {
      flick.contentX = _clampX(colX[colOf[posOf[ci]]] - oldX)
      _updateRange()
    } else if (currentIndex >= 0) positionAt(currentIndex)
    else _updateRange()
  }
  property bool _queued: false
  function _queue() {
    if (_queued) return
    _queued = true
    Qt.callLater(function() { v._queued = false; v._rebuild() })
  }
  Component.onCompleted: _rebuild()
  onModelChanged: _queue()
  onBucketModeChanged: _queue()
  onCardHChanged: _queue()
  onWidthChanged: _queue()
  Connections {
    target: v.model
    ignoreUnknownSignals: true
    function onCountChanged() { v._queue() }
    function onRowsMoved() { v._queue() }
    function onDataChanged() { v._queue() }
  }

  // ══════════════════════════ navigation ══════════════════════════
  function _idxAt(col, row) {
    const c = _cols[col]
    if (!c) return -1
    return row === 1 && c.bot >= 0 ? c.bot : c.top
  }
  function navigate(key) {
    keyboardNav = true
    if (count <= 0 || !_cols.length) return true
    if (currentIndex < 0 || currentIndex >= count || _posOf[currentIndex] === undefined) {
      _select(_order[0]); return true
    }
    const p = _posOf[currentIndex], col = _colOf[p], row = _rowOf[p]
    let n = -1
    switch (key) {
    case "left": if (col > 0) n = _idxAt(col - 1, row); break
    case "right": if (col < _cols.length - 1) n = _idxAt(col + 1, row); break
    case "up": if (row === 1) n = _cols[col].top; break
    case "down": if (row === 0 && _cols[col].bot >= 0) n = _cols[col].bot; break
    case "home": n = _order[0]; break
    case "end": n = _order[_order.length - 1]; break
    case "pageup": {
      const b = _bucketOfPos[p]
      n = _order[_buckets[Math.max(0, b - 1)].firstPos]
      break
    }
    case "pagedown": {
      const b = _bucketOfPos[p]
      if (b < _buckets.length - 1) n = _order[_buckets[b + 1].firstPos]
      break
    }
    }
    if (n >= 0 && n !== currentIndex) _select(n)
    return true
  }
  function _select(idx) {
    currentIndex = idx
    scrollTo(idx, true)
  }

  // contentX that puts card idx's centre a third in from the left edge
  function _xFor(idx) {
    const p = _posOf[idx]
    if (p === undefined) return flick.contentX
    return _clampX(_colX[_colOf[p]] + cardW / 2 - flick.width / 3)
  }
  function _clampX(x) { return Math.max(0, Math.min(Math.max(0, _contentW - flick.width), x)) }
  function scrollTo(idx, animate) {
    if (idx < 0 || idx >= count) return
    const x = _xFor(idx)
    if (!animate) { scrollAnim.stop(); flick.contentX = x; _updateRange(); return }
    // retarget from wherever the running animation is heading: held keys stay smooth
    const cur = scrollAnim.running ? scrollAnim.to : flick.contentX
    if (Math.abs(x - cur) < 0.5) return
    scrollAnim.stop()
    scrollAnim.to = x
    scrollAnim.start()
  }
  function positionAt(idx) { scrollTo(idx, false) }

  // ══════════════════════════ virtualisation ══════════════════════════
  property int _lo: 0
  property int _hi: -1
  readonly property int _pool: Math.max(4, Math.ceil((width + 2 * (cardW + gap)) / (cardW + gap)) + 3)
  function _colAtX(x) {   // last column whose left edge is <= x
    let lo = 0, hi = _colX.length - 1, r = 0
    while (lo <= hi) {
      const m = (lo + hi) >> 1
      if (_colX[m] <= x) { r = m; lo = m + 1 } else hi = m - 1
    }
    return r
  }
  function _updateRange() {
    if (!_colX.length) { _lo = 0; _hi = -1; return }
    const lo = Math.max(0, _colAtX(flick.contentX - cardW) - 1)
    const hi = Math.min(_colX.length - 1, lo + _pool - 1)
    if (lo !== _lo) _lo = lo
    if (hi !== _hi) _hi = hi
  }

  // ══════════════════════════ drawing ══════════════════════════
  Item {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: 2 * v.cardH + v.band + 2 * v.pad
    layer.enabled: v.fx
    layer.effect: EdgeFade { fade: v.fade }
    clip: !v.fx

    Flickable {
      id: flick
      anchors.fill: parent
      contentWidth: Math.max(width, v._contentW)
      contentHeight: height
      flickableDirection: Flickable.HorizontalFlick
      boundsBehavior: Flickable.StopAtBounds
      flickDeceleration: 3000
      maximumFlickVelocity: 12000
      onContentXChanged: v._updateRange()
      onWidthChanged: v._updateRange()

      NumberAnimation { id: scrollAnim; target: flick; property: "contentX"; duration: 260; easing.type: Easing.OutCubic }

      // the axis
      Rectangle {
        x: 0
        width: flick.contentWidth
        y: v.axisY
        height: 1
        color: v.colors ? v.colors.alpha(v.colors.surfaceText, 0.22) : "#40ffffff"
      }

      // a tick + label + count per bucket (only the ones near the viewport are shown)
      Repeater {
        model: v._buckets.length
        delegate: Item {
          id: tick
          required property int index
          readonly property var b: { v._rev; return v._buckets[index] }
          readonly property bool here: v.currentBucket === index
          readonly property real bx: b ? v._colX[b.firstCol] : 0
          readonly property real bw: b ? v._colX[b.lastCol] + v.cardW - bx : 0
          visible: !!b && bx + bw >= flick.contentX - 50 && bx <= flick.contentX + flick.width + 50
          x: bx
          y: v.axisY - v.band / 2
          width: bw
          height: v.band

          Rectangle {   // the tick on the axis
            x: -1
            y: v.band / 2 - height / 2
            width: tick.here ? 3 : 2
            height: tick.here ? 18 : 12
            radius: width / 2
            color: !v.colors ? "#ccc" : tick.here ? v.colors.primary : v.colors.alpha(v.colors.surfaceText, 0.45)
          }
          Rectangle {   // where the bucket runs along the axis
            x: 0
            y: v.band / 2 - 0.5
            width: tick.bw
            height: tick.here ? 2 : 1
            color: !v.colors ? "#888" : tick.here ? v.colors.alpha(v.colors.primary, 0.7) : v.colors.alpha(v.colors.surfaceText, 0.3)
          }
          // the label sticks to the left edge while its bucket scrolls past
          readonly property real labelX: Math.max(10, Math.min(tick.bw - 160, flick.contentX + v.sidePad * 0.6 - tick.bx))
          Text {
            x: tick.labelX
            anchors.bottom: parent.verticalCenter
            anchors.bottomMargin: 6
            width: Math.max(60, tick.bw - tick.labelX)
            elide: Text.ElideRight
            text: tick.b ? tick.b.label : ""
            font.family: v.colors ? v.colors.font : "monospace"
            font.pixelSize: 15
            font.weight: tick.here ? Font.DemiBold : Font.Medium
            color: !v.colors ? "#ddd" : tick.here ? v.colors.primary : v.colors.alpha(v.colors.surfaceText, 0.5)
          }
          Text {
            x: tick.labelX
            anchors.top: parent.verticalCenter
            anchors.topMargin: 6
            width: Math.max(60, tick.bw - tick.labelX)
            elide: Text.ElideRight
            text: tick.b ? tick.b.count + (tick.b.count === 1 ? " wallpaper" : " wallpapers") : ""
            font.family: v.colors ? v.colors.font : "monospace"
            font.pixelSize: 11
            color: v.colors ? v.colors.alpha(v.colors.surfaceText, tick.here ? 0.7 : 0.38) : "#999"
          }
        }
      }

      // a recycled pool of columns: slot k shows column c with c ≡ k (mod pool) in [_lo, _lo + pool)
      Repeater {
        model: v._pool
        delegate: Item {
          id: slot
          required property int index
          readonly property int col: {
            const p = v._pool
            return v._lo + (((index - v._lo) % p) + p) % p
          }
          readonly property var c: { v._rev; return col <= v._hi ? v._cols[col] : null }
          visible: !!c
          x: c ? v._colX[col] : 0
          y: 0
          width: v.cardW
          height: flick.height

          Repeater {
            model: 2
            delegate: Item {
              id: cell
              required property int index
              readonly property int mi: !slot.c ? -1 : index === 0 ? slot.c.top : slot.c.bot
              readonly property var item: { v._rev; return mi >= 0 && mi < v.count ? v.model.get(mi) : null }
              readonly property bool selected: mi >= 0 && v.currentIndex === mi
              readonly property bool isCurrent: v.isApplied(item)
              visible: !!item
              x: 0
              y: index === 0 ? v.pad : v.pad + v.cardH + v.band
              width: v.cardW
              height: v.cardH
              z: selected ? 2 : 1

              Item {
                id: card
                anchors.fill: parent
                opacity: v.liftedIndex === cell.mi ? 0 : 1
                scale: cell.selected ? 1.05 : 1
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Rectangle {
                  id: frame
                  anchors.fill: parent
                  radius: v.colors ? v.colors.radiusThumb : 12
                  color: v.colors ? v.colors.alpha(v.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
                }
                Image {
                  id: img
                  anchors.fill: parent
                  source: cell.item && cell.item.thumb ? ImageService.fileUrl(cell.item.thumb) : ""
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  cache: false
                  sourceSize.width: 640
                  sourceSize.height: 360
                  visible: !v.fx
                  layer.enabled: v.fx
                }
                Rectangle {
                  id: imgMask
                  anchors.fill: parent
                  radius: frame.radius
                  visible: false
                  layer.enabled: v.fx
                }
                Loader {
                  anchors.fill: parent
                  active: v.fx
                  sourceComponent: MultiEffect {
                    source: img
                    maskEnabled: true
                    maskSource: imgMask
                    opacity: img.status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                  }
                }
                // cards outside the current bucket are dimmed a little; the selection is bright
                Rectangle {
                  anchors.fill: parent
                  radius: frame.radius
                  color: "black"
                  opacity: cell.selected ? 0 : (slot.c && slot.c.bucket === v.currentBucket ? 0.18 : 0.4)
                  Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                Rectangle {
                  anchors.fill: parent
                  anchors.margins: -3
                  radius: frame.radius + 3
                  color: "transparent"
                  border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
                  border.color: !v.colors ? "#9499b2"
                    : cell.selected ? v.colors.primary
                    : v.colors.alpha(v.colors.tertiary, 0.9)
                }
                ThumbBadges {
                  anchors.fill: parent
                  colors: v.colors
                  kind: v.kindOf(cell.item)
                  favourite: v.isFavourite(cell.item)
                  applied: cell.isCurrent
                }
              }

              MouseArea {
                id: cellMouse
                objectName: "card-" + cell.mi       // WallView.cardRect() finds it
                anchors.fill: parent
                enabled: cell.mi >= 0
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onContainsMouseChanged: if (containsMouse) v.hoverSelect(cellMouse, cellMouse.mouseX, cellMouse.mouseY, cell.mi)
                onPositionChanged: function(mouse) { v.hoverSelect(cellMouse, mouse.x, mouse.y, cell.mi) }
                onClicked: function(mouse) { v.click(cellMouse, mouse, cell.mi) }
              }
            }
          }
        }
      }
    }
  }

  // name + date of the selected wallpaper
  Text {
    anchors.top: content.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - 2 * v.fade, 720)
    height: v.captionHeight
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideMiddle
    text: {
      const it = v.currentItem
      if (!it) return ""
      const t = v._secs(it.mtime)
      return (it.name || "") + (t > 0 ? "  ·  " + Qt.formatDate(new Date(t * 1000), "d MMM yyyy") : "")
    }
    font.family: v.colors ? v.colors.font : "monospace"
    font.pixelSize: 14
    font.weight: Font.Medium
    color: v.colors ? v.colors.alpha(v.colors.surfaceText, 0.85) : "#ddd"
  }

  // wheel / touchpad: one notch = one column, keeping the row
  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (v.count === 0 || !v._cols.length) return
      if (v.currentIndex < 0 || v._posOf[v.currentIndex] === undefined) { v._select(v._order[0]); return }
      const p = v._posOf[v.currentIndex]
      const col = Math.max(0, Math.min(v._cols.length - 1, v._colOf[p] + n))
      const i = v._idxAt(col, v._rowOf[p])
      if (i >= 0 && i !== v.currentIndex) v._select(i)
    }
  }
}
