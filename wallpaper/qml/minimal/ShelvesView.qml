pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../services"

// Shelves (minimalUi.view "shelves"): a streaming-app style browser. Stacked horizontal
// shelves, each a title above a sideways-scrolling row of 16:9 cards: Recently added,
// Most used, Favourites, Scenes, Videos, Pictures, then one shelf per colour group.
// A wallpaper can sit on several shelves; the three type shelves together hold every one.
//
// The selection is (shelf, position); currentIndex is the model index under it. Set from
// outside, it is shown on the current shelf if that holds it, else on the first that does.
// Keys: ←→ along the shelf, ↑↓ to the shelf above/below (the card nearest the same x on
// screen), PgUp/PgDn three shelves, Home/End the shelf's first/last card. Every shelf
// keeps its own horizontal scroll (keyed by shelf, so it survives rebuilds and delegates
// being recycled), like a TV UI. Both axes are virtualised ListViews.
WallView {
  id: v

  // ── options / geometry ──
  readonly property int cardH: Math.round(Math.max(110, Math.min(280, Number(opt("size", 170)) || 170)))
  readonly property int cardW: Math.round(cardH * 16 / 9)
  readonly property int gap: Math.round(Math.max(10, Math.min(20, cardH * 0.09)))
  readonly property int stepX: cardW + gap
  readonly property int ringPad: Math.round(Math.max(8, cardH * 0.045))   // room for the scaled card + ring
  readonly property int titleH: Math.round(Math.max(30, Math.min(42, cardH * 0.2)))
  readonly property int shelfGap: Math.round(Math.max(10, cardH * 0.08))
  readonly property int rowH: cardH + 2 * ringPad
  readonly property int shelfH: titleH + rowH + shelfGap
  readonly property int sidePad: Math.round(Math.max(28, Math.min(64, width * 0.03)))
  readonly property real peek: Math.min(cardW * 0.45, Math.max(0, (width - 2 * sidePad - cardW) / 2))
  readonly property real big: 1.035

  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, Math.max(2 * shelfH, Math.round(availHeight * 0.9)))
  framed: true
  navHint: "←→ browse · ↑↓ shelves · PgUp/PgDn ×3"
  busy: vAnim.running || _hRun > 0
  cardRadius: colors ? colors.radiusThumb : 12

  // ── shelves ──
  // shelves: [{ key, title, idx: [model indices] }]; _posIn[s]: { modelIndex: position }
  property var shelves: []
  property var _posIn: []
  property int _rev: 0
  property int _shelf: 0
  property int _pos: 0
  property var _xs: ({})          // shelf key -> horizontal scroll target (contentX)
  property int _hRun: 0           // shelves whose scroll animation is running
  property bool _internal: false
  property var _pending: null     // { idx, s, p } while a card's mouse handler sets currentIndex

  readonly property var hueNames: ["Red", "Orange", "Yellow", "Lime", "Green", "Teal",
                                   "Cyan", "Azure", "Blue", "Violet", "Magenta", "Pink", "Mono"]

  function _rebuild() {
    const n = count
    const oldKey = (_shelf >= 0 && _shelf < shelves.length) ? shelves[_shelf].key : ""
    const out = []
    const add = function(key, title, idx) { if (idx.length) out.push({ key: key, title: title, idx: idx }) }
    if (n > 0 && model) {
      const all = [], used = [], fav = [], we = [], vid = [], pic = []
      const hues = []
      for (let h = 0; h <= 12; h++) hues.push([])
      for (let i = 0; i < n; i++) {
        const m = model.get(i)
        all.push({ i: i, t: Number(m.mtime) || 0, a: Number(m.applyCount) || 0 })
        if ((Number(m.applyCount) || 0) > 0) used.push(i)
        if (isFavourite(m)) fav.push(i)
        if (m.type === "we") we.push(i)
        else if (m.type === "video" || m.videoFile) vid.push(i)
        else pic.push(i)
        const hu = Number(m.hue)
        hues[(isFinite(hu) && hu >= 0 && hu <= 12) ? Math.round(hu) : 12].push(i)
      }
      const recent = all.slice().sort(function(a, b) { return b.t - a.t || a.i - b.i })
        .slice(0, 30).map(function(e) { return e.i })
      const most = used.slice().sort(function(a, b) {
        return (Number(model.get(b).applyCount) || 0) - (Number(model.get(a).applyCount) || 0) || a - b
      }).slice(0, 30)
      add("recent", "Recently added", recent)
      add("used", "Most used", most)
      add("fav", "Favourites", fav)
      add("we", "Scenes", we)
      add("video", "Videos", vid)
      add("static", "Pictures", pic)
      for (let h = 0; h <= 12; h++) add("hue" + h, hueNames[h], hues[h])
    }
    const posIn = []
    for (let s = 0; s < out.length; s++) {
      const map = {}
      for (let p = 0; p < out[s].idx.length; p++) map[out[s].idx[p]] = p
      posIn.push(map)
    }
    _posIn = posIn
    shelves = out
    _rev++
    // keep the selection: same shelf (by key) if it still holds currentIndex, else the first that does
    let s0 = 0
    for (let s = 0; s < out.length; s++) if (out[s].key === oldKey) { s0 = s; break }
    _shelf = s0
    _pos = 0
    if (!out.length) return
    const cur = Math.max(-1, Math.min(n - 1, currentIndex))
    if (cur < 0) { _shelf = 0; _pos = 0; _scrollAll(false); return }
    _selectModel(cur, false)
  }
  Timer { id: rebuildTimer; interval: 40; onTriggered: v._rebuild() }
  function _queue() { rebuildTimer.restart() }
  Component.onCompleted: _rebuild()
  // the host (and its model) can arrive after we are built: the views menu sets it in onLoaded
  onModelChanged: _queue()
  Connections {
    target: v.model
    ignoreUnknownSignals: true
    function onCountChanged() { v._queue() }
    function onRowsInserted() { v._queue() }
    function onRowsRemoved() { v._queue() }
    function onRowsMoved() { v._queue() }
    function onModelReset() { v._queue() }
    function onDataChanged() { v._queue() }
  }
  Connections {
    target: v.service
    ignoreUnknownSignals: true
    function onFavouritesDbChanged() { v._queue() }
  }

  // ── selection ──
  function _len(s) { return (s >= 0 && s < shelves.length) ? shelves[s].idx.length : 0 }
  function _contains(s, i) { return s >= 0 && s < _posIn.length && _posIn[s][i] !== undefined }
  // the model index i, shown on the current shelf if it holds it, else the first shelf that does
  function _selectModel(i, animate) {
    if (i < 0 || !shelves.length) return
    let s = _contains(_shelf, i) ? _shelf : -1
    for (let q = 0; s < 0 && q < shelves.length; q++) if (_contains(q, i)) s = q
    if (s < 0) return
    _select(s, _posIn[s][i], animate ? "key" : "jump")
  }
  // mode: "key" (animated, TV-style scroll), "jump" (no animation), "mouse" (only scroll
  // what is out of view, so the shelf under the cursor doesn't slide away)
  function _select(s, p, mode) {
    if (!shelves.length) return
    s = Math.max(0, Math.min(shelves.length - 1, s))
    p = Math.max(0, Math.min(_len(s) - 1, p))
    _shelf = s
    _pos = p
    const idx = shelves[s].idx[p]
    if (currentIndex !== idx) { _internal = true; currentIndex = idx; _internal = false }
    _scrollY(s, mode)
    _scrollX(s, p, mode)
  }
  onCurrentIndexChanged: {
    if (_internal) return
    const pend = _pending
    if (pend && pend.idx === currentIndex && _contains(pend.s, currentIndex)) { _select(pend.s, pend.p, "mouse"); return }
    if (currentIndex >= 0 && currentIndex < count) _selectModel(currentIndex, false)
  }
  function positionAt(i) {
    if (i < 0 || !shelves.length) return
    if (_contains(_shelf, i) && shelves[_shelf].idx[_pos] === i) { _select(_shelf, _pos, "jump"); return }
    _selectModel(i, false)
  }
  onWidthChanged: if (shelves.length) Qt.callLater(function() { v._scrollAll(false) })
  onHeightChanged: if (shelves.length) Qt.callLater(function() { v._scrollAll(false) })
  onCardHChanged: if (shelves.length) Qt.callLater(function() { v._scrollAll(false) })
  function _scrollAll(animate) {
    if (!shelves.length) return
    const xs = {}
    _xs = xs                         // card size / width changed: re-derive every shelf's scroll
    _select(_shelf, _pos, animate ? "key" : "jump")
  }

  // ── horizontal scroll (per shelf) ──
  function _xLo() { return -sidePad }
  function _xHi(s) { return Math.max(_xLo(), _len(s) * stepX - gap + sidePad - width) }
  function _xOf(s) {
    if (s < 0 || s >= shelves.length) return _xLo()
    const x = _xs[shelves[s].key]
    return x === undefined ? _xLo() : Math.max(_xLo(), Math.min(_xHi(s), x))
  }
  function _scrollX(s, p, mode) {
    const cur = _xOf(s)
    const left = p * stepX
    let target = cur
    if (mode === "mouse") {
      // only pull a clipped card fully in
      if (left - cur < 0) target = left - sidePad
      else if (left + cardW - cur > width) target = left + cardW + sidePad - width
    } else {
      if (left - cur < sidePad + peek) target = left - sidePad - peek
      else if (left + cardW - cur > width - sidePad - peek) target = left + cardW + sidePad + peek - width
    }
    target = Math.max(_xLo(), Math.min(_xHi(s), target))
    _xs[shelves[s].key] = target
    const it = outer.itemAtIndex(s)
    if (it) it.glide(target, mode !== "jump")
  }

  // ── vertical scroll: the focused shelf rests about one shelf from the top ──
  function _yFor(s) {
    const maxY = Math.max(0, shelves.length * shelfH - outer.height)
    return outer.originY + Math.max(0, Math.min(maxY, (s - 1) * shelfH))
  }
  function _scrollY(s, mode) {
    const cur = vAnim.running ? vAnim.to : outer.contentY
    let target = _yFor(s)
    if (mode === "mouse") {
      // keep still unless the shelf is cut off
      const top = outer.originY + s * shelfH, bottom = top + shelfH - shelfGap
      if (top >= cur && bottom <= cur + outer.height) return
    }
    if (mode === "jump") { vAnim.stop(); outer.contentY = target; return }
    if (Math.abs(target - cur) < 0.5) return
    vAnim.stop()
    vAnim.to = target
    vAnim.start()
  }

  // ── keyboard ──
  function _nearest(from, to) {
    // the card on shelf `to` nearest the same on-screen x as the selection on `from`
    const sx = _pos * stepX - _xOf(from) + cardW / 2
    return Math.round((sx + _xOf(to) - cardW / 2) / stepX)
  }
  function navigate(key) {
    keyboardNav = true
    if (!shelves.length) return true
    if (currentIndex < 0 || shelves[_shelf].idx[_pos] !== currentIndex) {
      if (currentIndex < 0) { _select(0, 0, "key"); return true }
      _selectModel(currentIndex, true)
    }
    const s = _shelf, p = _pos, last = shelves.length - 1
    let t
    switch (key) {
    case "left": _select(s, p - 1, "key"); break
    case "right": _select(s, p + 1, "key"); break
    case "home": _select(s, 0, "key"); break
    case "end": _select(s, _len(s) - 1, "key"); break
    case "up": case "down": case "pageup": case "pagedown":
      t = s + (key === "up" ? -1 : key === "down" ? 1 : key === "pageup" ? -3 : 3)
      t = Math.max(0, Math.min(last, t))
      if (t !== s) _select(t, _nearest(s, t), "key")
      break
    default: return false
    }
    return true
  }

  // ── view ──
  NumberAnimation { id: vAnim; target: outer; property: "contentY"; duration: 260; easing.type: Easing.OutCubic }

  ListView {
    id: outer
    anchors.fill: parent
    clip: true
    model: v.shelves
    interactive: false
    keyNavigationEnabled: false
    highlightFollowsCurrentItem: false
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: v.shelfH
    reuseItems: false

    delegate: Item {
      id: shelf
      required property int index
      required property var modelData
      width: outer.width
      height: v.shelfH
      readonly property bool focused: index === v._shelf
      readonly property var ids: modelData ? modelData.idx : []

      function glide(x, animate) {
        hAnim.stop()
        if (!animate) { row.contentX = x; return }
        hAnim.to = x
        hAnim.start()
      }

      // title (bright on the focused shelf), card count, and the selected wallpaper's name
      Item {
        id: head
        x: v.sidePad
        width: parent.width - 2 * v.sidePad
        height: v.titleH
        Text {
          id: title
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 2
          text: shelf.modelData ? shelf.modelData.title : ""
          font.family: v.colors ? v.colors.font : "sans"
          font.pixelSize: Math.round(Math.max(16, Math.min(22, v.cardH * 0.11)))
          font.weight: Font.DemiBold
          color: !v.colors ? "#ddd" : shelf.focused ? v.colors.surfaceText : v.colors.alpha(v.colors.surfaceText, 0.45)
          Behavior on color { ColorAnimation { duration: 180 } }
        }
        Text {
          anchors.left: title.right
          anchors.leftMargin: 10
          anchors.baseline: title.baseline
          text: shelf.focused ? (v._pos + 1) + " / " + shelf.ids.length : String(shelf.ids.length)
          font.family: v.colors ? v.colors.font : "sans"
          font.pixelSize: 12
          color: !v.colors ? "#999" : shelf.focused ? v.colors.alpha(v.colors.primary, 0.9) : v.colors.alpha(v.colors.surfaceText, 0.3)
        }
        Text {
          anchors.right: parent.right
          anchors.baseline: title.baseline
          width: Math.min(parent.width * 0.5, implicitWidth)
          visible: shelf.focused
          horizontalAlignment: Text.AlignRight
          elide: Text.ElideMiddle
          text: v.currentItem ? (v.currentItem.name || "") : ""
          font.family: v.colors ? v.colors.font : "sans"
          font.pixelSize: 13
          font.weight: Font.Medium
          color: v.colors ? v.colors.alpha(v.colors.surfaceText, 0.75) : "#ccc"
        }
      }

      ListView {
        id: row
        y: v.titleH
        width: parent.width
        height: v.rowH
        orientation: ListView.Horizontal
        model: shelf.ids
        spacing: v.gap
        leftMargin: v.sidePad
        rightMargin: v.sidePad
        interactive: false
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: v.cardW * 2
        clip: false

        NumberAnimation {
          id: hAnim
          target: row; property: "contentX"; duration: 230; easing.type: Easing.OutCubic
          onRunningChanged: v._hRun = Math.max(0, v._hRun + (running ? 1 : -1))
        }
        Component.onCompleted: {
          contentX = v._xOf(shelf.index)
          // ListView may settle its own start position after completion: restore once more
          Qt.callLater(function() { if (!hAnim.running) row.contentX = v._xOf(shelf.index) })
        }
        Component.onDestruction: if (hAnim.running) v._hRun = Math.max(0, v._hRun - 1)

        delegate: Item {
          id: cell
          required property int index      // position on this shelf
          required property var modelData  // model index
          width: v.cardW
          height: row.height
          readonly property var m: (v._rev, v.model && cell.modelData < v.model.count ? v.model.get(cell.modelData) : null)
          readonly property bool selected: shelf.focused && v._pos === cell.index
          readonly property bool isCurrent: v.isApplied(cell.m)
          z: selected ? 2 : 1

          Item {
            id: card
            width: v.cardW
            height: v.cardH
            anchors.centerIn: parent
            opacity: (shelf.focused && v.liftedIndex === cell.modelData) ? 0 : 1
            scale: cell.selected ? v.big : 1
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
              source: cell.m && cell.m.thumb ? ImageService.fileUrl(cell.m.thumb) : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
              sourceSize.width: v.cardW > 320 ? 640 : 320
              sourceSize.height: v.cardW > 320 ? 360 : 180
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
            // dim: other shelves more than the focused one; the selection at full brightness
            Rectangle {
              anchors.fill: parent
              radius: frame.radius
              color: "black"
              opacity: cell.selected ? 0 : shelf.focused ? 0.12 : 0.38
              Behavior on opacity { NumberAnimation { duration: 180 } }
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
            }
            ThumbBadges {
              anchors.fill: parent
              colors: v.colors
              kind: v.kindOf(cell.m)
              favourite: (v._rev, v.isFavourite(cell.m))
              applied: cell.isCurrent
            }
          }

          MouseArea {
            id: cellMouse
            // only the focused shelf's copy is tagged, so cardRect() finds the card that's lifted
            objectName: shelf.focused ? "card-" + cell.modelData : ""
            anchors.fill: card
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            function _hover(mx, my) {
              v._pending = { idx: cell.modelData, s: shelf.index, p: cell.index }
              v.hoverSelect(cellMouse, mx, my, cell.modelData)
              v._pending = null
              // same wallpaper on another shelf: move the focus here
              if (!v.keyboardNav && !v.busy && v.currentIndex === cell.modelData && !cell.selected)
                v._select(shelf.index, cell.index, "mouse")
            }
            onContainsMouseChanged: if (containsMouse) _hover(mouseX, mouseY)
            onPositionChanged: function(mouse) { _hover(mouse.x, mouse.y) }
            onClicked: function(mouse) {
              if (!cell.selected) {
                v._pending = { idx: cell.modelData, s: shelf.index, p: cell.index }
                if (v.currentIndex === cell.modelData) v._select(shelf.index, cell.index, "mouse")
              }
              v.click(cellMouse, mouse, cell.modelData)
              v._pending = null
            }
          }
        }
      }
    }
  }

  // wheel: vertical = shelves, horizontal = along the shelf (one notch = one step)
  Item {
    anchors.fill: parent
    z: 5
    property real _ay: 0
    property real _ax: 0
    function _feed(ev, horizontal) {
      const ang = horizontal ? ev.angleDelta.x : ev.angleDelta.y
      if (horizontal) _ax += -ang / 120; else _ay += -ang / 120
      const acc = horizontal ? _ax : _ay
      const n = acc > 0 ? Math.floor(acc) : Math.ceil(acc)
      if (n === 0) return
      if (horizontal) _ax -= n; else _ay -= n
      if (!v.shelves.length) return
      v.keyboardNav = true
      if (horizontal) v._select(v._shelf, v._pos + n, "key")
      else {
        const t = Math.max(0, Math.min(v.shelves.length - 1, v._shelf + n))
        if (t !== v._shelf) v._select(t, v._nearest(v._shelf, t), "key")
      }
    }
    WheelHandler {
      orientation: Qt.Vertical
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(ev) { parent._feed(ev, false) }
    }
    WheelHandler {
      orientation: Qt.Horizontal
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(ev) { parent._feed(ev, true) }
    }
  }
}
