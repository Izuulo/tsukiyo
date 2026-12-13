pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"

// Spectrum (minimalUi.view "spectrum"): the library sorted into colour columns. One
// vertical column per hue group present (item.hue 0-11 red round the wheel to pink,
// 12 = mono, last), each headed by a swatch in its hue and a count. Cards are 16:9 and
// stack downwards in model order. The selected column glows in its own colour, the
// others sit back a little.
// Keys: ↑↓ within the column, ←→ to the neighbouring column (a column you have been in
// returns to where you were, a new one lands on the same row), PgUp/PgDn ~4 cards,
// Home/End top/bottom of the column. Each column is its own ListView scrolling on its own;
// the row of columns scrolls sideways when there are more than fit.
// Wheel: scrolls the hovered column; shift-wheel / horizontal wheel moves between columns.
WallView {
  id: v

  // ── options / geometry ──
  readonly property int cardH: Math.max(90, Math.min(220, Math.round(Number(opt("size", 130)) || 130)))
  readonly property int cardW: Math.round(cardH * 16 / 9)
  readonly property int spacing: 12                    // between cards in a column
  readonly property int colPad: 14                     // column side padding (ring + scale room)
  readonly property int colW: cardW + 2 * colPad
  readonly property int colGap: 10
  readonly property int headerH: 44
  readonly property int sidePad: 18
  readonly property int step: cardH + spacing
  readonly property real totalW: columns.length > 0 ? columns.length * colW + (columns.length - 1) * colGap : 0
  readonly property bool overflow: totalW > width - 2 * sidePad + 0.5
  readonly property real hfade: Math.min(colW * 0.6, width * 0.1)      // sideways fade when overflowing
  readonly property real listH: Math.max(cardH, height - headerH - 12)
  readonly property real vfade: Math.min(72, listH * 0.12)              // top/bottom fade of each column
  readonly property int pageStep: 4

  implicitWidth: Math.min(availWidth, Math.max(totalW + 2 * sidePad, cardW * 3 + 2 * sidePad))
  implicitHeight: Math.min(availHeight, Math.max(560, headerH + 12 + Math.round(5.6 * step)))
  framed: true
  navHint: "↑↓ in colour · ←→ colours"
  busy: hAnim.running || _scrolls > 0

  readonly property var hueNames: ["Red", "Orange", "Yellow", "Lime", "Green", "Mint",
                                   "Cyan", "Azure", "Blue", "Violet", "Magenta", "Pink", "Mono"]
  function hueColor(h) {
    return h >= 12 ? Qt.hsla(0, 0, 0.62, 1) : Qt.hsla(h / 12, 0.6, 0.55, 1)
  }

  // ── columns ──
  // columns: [{ hue, idx: [model indices] }]; _colOf / _rowOf: model index -> column / row
  property var columns: []
  property var _colOf: []
  property var _rowOf: []
  property int _rev: 0
  property int _scrolls: 0                  // column scroll animations running
  readonly property int selCol: _valid(currentIndex) ? _colOf[currentIndex] : -1
  readonly property int selRow: _valid(currentIndex) && _rowOf[currentIndex] !== undefined ? _rowOf[currentIndex] : -1

  property var _rowMem: ({})                // hue -> last row the selection was on there
  property int _wantRow: 0                  // sticky row for ←→ into a column not yet visited
  property bool _fromHover: false

  function _valid(i) { return i >= 0 && i < _colOf.length && _colOf[i] !== undefined }
  function _hueOf(m) {
    const h = Math.round(Number(m ? m.hue : NaN))
    return (isFinite(h) && h >= 0 && h <= 12) ? h : 12
  }
  function _at(c, r) {
    const col = columns[Math.max(0, Math.min(columns.length - 1, c))]
    return col.idx[Math.max(0, Math.min(col.idx.length - 1, r))]
  }

  function _rebuild() {
    const n = count
    const buckets = []
    for (let h = 0; h <= 12; h++) buckets.push([])
    for (let i = 0; i < n; i++) buckets[_hueOf(model.get(i))].push(i)
    const out = []
    const colOf = new Array(n)
    const rowOf = new Array(n)
    for (let h = 0; h <= 12; h++) {
      const b = buckets[h]
      if (!b.length) continue
      const c = out.length
      for (let r = 0; r < b.length; r++) { colOf[b[r]] = c; rowOf[b[r]] = r }
      out.push({ hue: h, idx: b })
    }
    _rev++
    // same grouping as before (a thumb or play count changed): keep the built columns
    // and their scroll, the cards re-read their items through _rev
    if (out.length === columns.length && JSON.stringify(out) === JSON.stringify(columns)) return
    _rowOf = rowOf
    columns = out
    _colOf = colOf
    if (currentIndex >= n) currentIndex = n > 0 ? n - 1 : -1
    if (_valid(currentIndex)) Qt.callLater(function() { v.positionAt(v.currentIndex) })
  }
  // debounced: a filter or sort refills the model one row at a time
  Timer { id: rebuildTimer; interval: 30; onTriggered: v._rebuild() }
  function _queue() { rebuildTimer.restart() }
  Component.onCompleted: _rebuild()
  // the host (and its model) can arrive after we are built: the views menu sets it in onLoaded
  onModelChanged: _queue()
  Connections {
    target: v.model
    ignoreUnknownSignals: true
    function onCountChanged() { v._queue() }
    function onRowsMoved() { v._queue() }
    function onModelReset() { v._queue() }
    function onDataChanged() { v._queue() }
  }

  // the selection moved (keys, hover, scrubber, scene): remember the row for this colour
  // (not when ←→ only passed through it), and scroll it into view unless the mouse picked
  // it (it is already under the cursor)
  property bool _transit: false
  onCurrentIndexChanged: {
    if (!_valid(currentIndex)) return
    // (selCol / selRow may not have caught up yet inside this handler)
    const c = _colOf[currentIndex], r = _rowOf[currentIndex]
    if (!_transit && r !== undefined) { _rowMem[columns[c].hue] = r; _wantRow = r }
    if (!_fromHover) ensureVisible(currentIndex, true)
  }
  onCardHChanged: if (_valid(currentIndex)) Qt.callLater(function() { v.positionAt(v.currentIndex) })
  onWidthChanged: if (_valid(currentIndex) && !hAnim.running) _showCol(selCol, false)

  // ── navigation ──
  function _goCol(c) {
    if (c < 0 || c >= columns.length) return
    const mem = _rowMem[columns[c].hue]
    const len = columns[c].idx.length
    let r
    if (mem !== undefined) { r = Math.min(mem, len - 1); _wantRow = r }
    else r = Math.min(_wantRow, len - 1)
    _transit = true
    currentIndex = columns[c].idx[r]
    _transit = false
  }
  function _goRow(r) {
    const len = columns[selCol].idx.length
    r = Math.max(0, Math.min(len - 1, r))
    _wantRow = r
    _rowMem[columns[selCol].hue] = r
    currentIndex = columns[selCol].idx[r]
  }
  function navigate(key) {
    keyboardNav = true
    if (count === 0 || !columns.length) return true
    if (!_valid(currentIndex)) { currentIndex = columns[0].idx[0]; _wantRow = 0; return true }
    switch (key) {
    case "left": _goCol(selCol - 1); break
    case "right": _goCol(selCol + 1); break
    case "up": _goRow(selRow - 1); break
    case "down": _goRow(selRow + 1); break
    case "pageup": _goRow(selRow - pageStep); break
    case "pagedown": _goRow(selRow + pageStep); break
    case "home": _goRow(0); break
    case "end": _goRow(columns[selCol].idx.length - 1); break
    default: return false
    }
    return true
  }
  function stepCol(n) {
    if (!columns.length) return
    if (!_valid(currentIndex)) { currentIndex = columns[0].idx[0]; return }
    _goCol(Math.max(0, Math.min(columns.length - 1, selCol + n)))
  }

  // ── scrolling ──
  readonly property real _minX: -strip.leftMargin
  readonly property real _maxX: Math.max(_minX, totalW - strip.width + strip.rightMargin)
  function _showCol(c, animate) {
    if (c < 0) return
    const left = c * (colW + colGap)
    const right = left + colW
    const pad = overflow ? hfade * 0.9 : 0
    const cur = hAnim.running ? hAnim.to : strip.contentX
    let target = cur
    if (left - pad < cur) target = left - pad
    else if (right + pad > cur + strip.width) target = right + pad - strip.width
    target = Math.max(_minX, Math.min(_maxX, target))
    if (!animate) { hAnim.stop(); strip.contentX = target; return }
    if (Math.abs(target - cur) < 0.5) return
    hAnim.stop()
    hAnim.to = target
    hAnim.start()
  }
  function _colItem(c) {
    let it = strip.itemAtIndex(c)
    if (!it) { strip.forceLayout(); it = strip.itemAtIndex(c) }
    return it
  }
  function ensureVisible(i, animate) {
    if (!_valid(i)) return
    const c = _colOf[i]
    _showCol(c, animate)
    const it = _colItem(c)
    if (it) it.showRow(_rowOf[i], animate)
  }
  function positionAt(i) { ensureVisible(i, false) }

  // ── row of columns ──
  Item {
    id: content
    anchors.fill: parent
    anchors.leftMargin: v.sidePad
    anchors.rightMargin: v.sidePad
    anchors.topMargin: 6
    anchors.bottomMargin: 6
    // overflowing: the row blurs, then fades out, towards both sides (GPU path)
    layer.enabled: v.fx && v.overflow
    layer.effect: EdgeFade { fade: v.hfade }
    clip: !v.fx && v.overflow

    ListView {
      id: strip
      width: Math.min(parent.width, v.totalW)
      height: parent.height
      anchors.horizontalCenter: parent.horizontalCenter
      orientation: ListView.Horizontal
      model: v.columns
      spacing: v.colGap
      leftMargin: v.overflow ? v.hfade * 0.6 : 0
      rightMargin: leftMargin
      // at most 13 columns: keep them all built so each keeps its own scroll
      cacheBuffer: Math.max(0, Math.round(v.totalW))
      interactive: false
      keyNavigationEnabled: false
      highlightFollowsCurrentItem: false
      boundsBehavior: Flickable.StopAtBounds
      clip: false

      NumberAnimation { id: hAnim; target: strip; property: "contentX"; duration: 240; easing.type: Easing.OutCubic }

      delegate: Item {
        id: col
        required property int index
        required property var modelData
        width: v.colW
        height: strip.height
        readonly property int hue: modelData.hue
        readonly property color tint: v.hueColor(hue)
        readonly property bool selected: v.selCol === index
        z: selected ? 2 : 1

        // scroll just enough that row r sits clear of the faded ends; held keys work
        // from the running animation's target so they don't stutter
        readonly property real _minY: list.originY - list.topMargin
        readonly property real _maxY: Math.max(_minY, list.originY + col.modelData.idx.length * v.step - v.spacing
                                                         + list.bottomMargin - list.height)
        function showRow(r, animate) {
          if (r < 0) return
          const top = list.originY + r * v.step
          const bottom = top + v.cardH
          const pad = v.vfade * 0.8
          const cur = vAnim.running ? vAnim.to : list.contentY
          let target = cur
          if (top - pad < cur) target = top - pad
          else if (bottom + pad > cur + list.height) target = bottom + pad - list.height
          target = Math.max(_minY, Math.min(_maxY, target))
          wheelAnim.stop()
          if (!animate) { vAnim.stop(); list.contentY = target; return }
          if (Math.abs(target - cur) < 0.5) return
          vAnim.stop()
          vAnim.to = target
          vAnim.start()
        }
        // a rebuilt column comes back where the selection last was in it
        Component.onCompleted: Qt.callLater(function() {
          if (!col || !list) return
          const mem = v._rowMem[col.hue]
          if (v.selCol === col.index) col.showRow(v.selRow, false)
          else if (mem !== undefined) col.showRow(Math.min(mem, col.modelData.idx.length - 1), false)
        })

        opacity: v.selCol < 0 || selected ? 1 : 0.68
        Behavior on opacity { NumberAnimation { duration: 200 } }

        // soft glow of the column's own colour behind the selected column
        Item {
          anchors.fill: parent
          anchors.margins: 4
          opacity: col.selected ? 1 : 0
          visible: opacity > 0.01
          Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
          RectangularShadow {
            visible: v.fx
            anchors.fill: parent
            radius: v.cardRadius + 8
            blur: 34
            spread: 2
            color: v.colors ? v.colors.alpha(col.tint, 0.28) : Qt.alpha(col.tint, 0.28)
          }
          Rectangle {
            anchors.fill: parent
            radius: v.cardRadius + 8
            color: v.colors ? v.colors.alpha(col.tint, 0.12) : Qt.alpha(col.tint, 0.12)
            border.width: 1
            border.color: v.colors ? v.colors.alpha(col.tint, 0.32) : Qt.alpha(col.tint, 0.32)
          }
        }

        // header: swatch, colour name, count
        Item {
          id: header
          width: parent.width
          height: v.headerH
          Row {
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: 22; height: 22; radius: 7
              color: col.tint
              border.width: col.selected ? 2 : 0
              border.color: v.colors ? v.colors.alpha(v.colors.surfaceText, 0.85) : "#e4e4e6"
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: v.hueNames[col.hue]
              font.family: v.colors ? v.colors.font : "monospace"
              font.pixelSize: 13
              font.weight: col.selected ? Font.DemiBold : Font.Normal
              color: v.colors ? v.colors.surfaceText : "#e4e4e6"
            }
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(height, countText.implicitWidth + 12)
              height: 20
              radius: 10
              color: v.colors ? v.colors.alpha(col.tint, col.selected ? 0.9 : 0.35) : col.tint
              Text {
                id: countText
                anchors.centerIn: parent
                text: col.modelData.idx.length
                font.family: v.colors ? v.colors.font : "monospace"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: !v.colors ? "#131315" : col.selected ? v.colors.surface : v.colors.surfaceText
              }
            }
          }
        }

        // the cards; top and bottom fade out (GPU path), clipped on the software renderer
        Item {
          id: body
          anchors.top: header.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          height: v.listH
          clip: !v.fx
          layer.enabled: v.fx
          layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
          }

          ListView {
            id: list
            anchors.fill: parent
            model: col.modelData.idx
            spacing: v.spacing
            topMargin: v.vfade * 0.6
            bottomMargin: v.vfade * 0.6
            cacheBuffer: v.step * 3
            interactive: false
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            clip: false

            NumberAnimation {
              id: vAnim; target: list; property: "contentY"; duration: 220; easing.type: Easing.OutCubic
              onRunningChanged: v._scrolls = Math.max(0, v._scrolls + (running ? 1 : -1))
            }
            NumberAnimation {
              id: wheelAnim; target: list; property: "contentY"; duration: 160; easing.type: Easing.OutQuad
              onRunningChanged: v._scrolls = Math.max(0, v._scrolls + (running ? 1 : -1))
            }
            property real _wheelTarget: 0

            delegate: Item {
              id: cell
              required property int index
              required property var modelData            // the model index
              readonly property int mi: modelData
              readonly property var item: { v._rev; return mi >= 0 && mi < v.count ? v.model.get(mi) : null }
              readonly property bool selected: v.currentIndex === mi
              readonly property bool isCurrent: v.isApplied(item)
              width: list.width
              height: v.cardH
              z: selected ? 2 : 1

              Item {
                id: card
                width: v.cardW
                height: v.cardH
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: v.liftedIndex === cell.mi ? 0 : 1
                scale: cell.selected ? 1.04 : 1.0
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Rectangle {
                  id: frame
                  anchors.fill: parent
                  radius: v.cardRadius
                  color: v.colors ? v.colors.alpha(v.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
                }
                Image {
                  id: img
                  anchors.fill: parent
                  source: cell.item && cell.item.thumb ? ImageService.fileUrl(cell.item.thumb) : ""
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  cache: false
                  sourceSize.width: 480
                  sourceSize.height: 270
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
                MultiEffect {
                  visible: v.fx
                  anchors.fill: parent
                  source: img
                  maskEnabled: true
                  maskSource: imgMask
                  opacity: img.status === Image.Ready ? 1 : 0
                  Behavior on opacity { NumberAnimation { duration: 200 } }
                }

                // ring: selected = primary, applied = tertiary
                Rectangle {
                  anchors.fill: parent
                  anchors.margins: -3
                  radius: frame.radius + 3
                  color: "transparent"
                  border.width: cell.selected ? 2.5 : (cell.isCurrent ? 2 : 0)
                  border.color: !v.colors ? "#9499b2"
                    : cell.selected ? v.colors.primary
                    : v.colors.alpha(v.colors.tertiary, 0.9)
                  Behavior on border.width { NumberAnimation { duration: 140 } }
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
                anchors.fill: card
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                function hover(x, y) {
                  v._fromHover = true
                  v.hoverSelect(cellMouse, x, y, cell.mi)
                  v._fromHover = false
                }
                onContainsMouseChanged: if (containsMouse) hover(mouseX, mouseY)
                onPositionChanged: function(mouse) { hover(mouse.x, mouse.y) }
                onClicked: function(mouse) { v.click(cellMouse, mouse, cell.mi) }
              }
            }
          }
        }

        // plain wheel over a column scrolls that column: one notch = 1.5 cards, glided;
        // notches that arrive mid-glide add to the target. Touchpads scroll by pixels.
        WheelHandler {
          orientation: Qt.Vertical
          acceptedModifiers: Qt.NoModifier
          acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
          onWheel: function(ev) {
            if (ev.angleDelta.y === 0 && ev.pixelDelta.y === 0) return
            vAnim.stop()
            if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
              wheelAnim.stop()
              list.contentY = Math.max(col._minY, Math.min(col._maxY, list.contentY - ev.pixelDelta.y * 2.5))
              return
            }
            const from = wheelAnim.running ? list._wheelTarget : list.contentY
            list._wheelTarget = Math.max(col._minY, Math.min(col._maxY, from - ev.angleDelta.y / 120 * v.step * 1.5))
            wheelAnim.stop()
            wheelAnim.to = list._wheelTarget
            wheelAnim.start()
          }
        }
      }
    }
  }

  // shift-wheel / horizontal wheel: one notch = one column
  property real _hAcc: 0
  function _feedCols(ang) {
    _hAcc += -ang / 120
    const n = _hAcc > 0 ? Math.floor(_hAcc) : Math.ceil(_hAcc)
    if (n !== 0) { _hAcc -= n; keyboardNav = false; stepCol(n) }
  }
  WheelHandler {
    orientation: Qt.Horizontal
    acceptedModifiers: Qt.KeyboardModifierMask
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(ev) { v._feedCols(ev.angleDelta.x) }
  }
  WheelHandler {
    orientation: Qt.Vertical
    acceptedModifiers: Qt.ShiftModifier
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(ev) { v._feedCols(ev.angleDelta.y) }
  }

  // vertical alpha mask shared by every column body: transparent -> opaque over vfade px
  Item {
    id: fadeMask
    width: v.colW
    height: v.listH
    layer.enabled: true
    visible: false
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: Math.min(0.45, v.vfade / Math.max(1, v.listH)); color: "white" }
        GradientStop { position: Math.max(0.55, 1 - v.vfade / Math.max(1, v.listH)); color: "white" }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
  }
}
