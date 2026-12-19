pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import "../services"
import "MinimalLogic.js" as L

// Sandy (minimalUi.view "sandy"): a row of skewed slices like SlicesView, the selected one
// open wide, but only `slices` of them, centred on the selection. Moving on, the slices that
// leave the row crumble into sand that falls away on a little wind, the slice that was open
// sheds its wide picture as sand while it narrows, and the slices that arrive assemble out
// of flying grains (shaders/sand.frag, the same crumble run backwards).
//
// Virtualised: a fixed pool of slots. Each slot is free, `live` (in the row), `dying`
// (crumbling away) or `ghost` (the wide picture of the slice that just closed). Slots sit
// at their model index's offset from `pos`, which glides towards currentIndex.
// Software renderer (fx false): no shader, the sand becomes a plain opacity fade.
WallView {
  id: sv

  readonly property int slices: Math.max(3, Math.round(opt("slices", 9)))
  readonly property int half: Math.floor(slices / 2)
  readonly property real grain: Math.max(0.2, opt("grain", 1))

  readonly property real stripHeight: Math.round(Math.min(availHeight * 0.55, 560))
  readonly property real captionHeight: 40
  readonly property real gap: 8
  readonly property real skew: Math.round(stripHeight * Math.tan(13 * Math.PI / 180))
  readonly property real expandedWidth: Math.round(Math.min(stripHeight * 16 / 9, availWidth * 0.5))
  // idle slices share what the open one leaves of the width
  readonly property real narrowWidth: Math.round(Math.max(34, Math.min(190,
    (availWidth * 0.94 - expandedWidth - skew) / Math.max(1, slices - 1) - gap)))
  readonly property real pitch: narrowWidth + gap
  readonly property real firstStep: expandedWidth / 2 + gap + narrowWidth / 2
  property real fade: Math.min(220, width * 0.12)

  // sand
  readonly property real cell: Math.max(2, Math.round(4 * grain))
  readonly property real fall: Math.min(stripHeight * 0.45, 60 * cell)
  readonly property real windRatio: 0.35
  readonly property int crumbleMs: 720

  implicitWidth: availWidth
  implicitHeight: stripHeight + captionHeight
  framed: false
  cardRadius: 6
  cardShape: "slant"
  cardSlant: skew / Math.max(1, stripHeight)
  navHint: "←→ ↑↓ browse · PgUp/PgDn ±5"
  busy: posAnim.running

  // the row's scroll position, in cards; glides to currentIndex
  property real pos: 0
  property bool _instant: false
  Behavior on pos {
    enabled: !sv._instant
    NumberAnimation { id: posAnim; duration: 300; easing.type: Easing.OutCubic }
  }

  function navigate(key) {
    const n = L.rowNav(currentIndex, key, count)
    if (n >= 0) {
      keyboardNav = true
      currentIndex = n
    }
    return true
  }

  function positionAt(idx) {
    if (idx < 0 || idx >= count) return
    _instant = true
    if (currentIndex !== idx) currentIndex = idx
    pos = idx
    _prev = idx
    _sync(true)
    _instant = false
  }

  // body centre of the slice at offset o (cards from the open one), and its body width
  function centreAt(o) {
    const a = Math.abs(o)
    const d = a <= 1 ? a * firstStep : firstStep + (a - 1) * pitch
    return o < 0 ? -d : d
  }
  function bodyAt(o) { return narrowWidth + (expandedWidth - narrowWidth) * Math.max(0, 1 - Math.abs(o)) }

  // ---- the pool -------------------------------------------------------------------------
  readonly property int poolSize: Math.min(48, slices * 2 + 14)
  property int _prev: -1
  property int _stamp: 0

  function _slot(i) { return pool.itemAt(i) }
  // a slot to (re)use: a free one, else the crumble that is furthest along
  function _grab() {
    let best = null, bestScore = -1
    for (let i = 0; i < pool.count; i++) {
      const s = _slot(i)
      if (!s) continue
      if (s.kind === "free") return s
      if (s.kind === "live") continue
      const score = (s.kind === "ghost" ? 1 : 0) + s.progress + (_stamp - s.stamp) * 0.001
      if (score > bestScore) { bestScore = score; best = s }
    }
    return best
  }

  function _sync(hard) {
    if (!pool.count) return
    const c = currentIndex
    const lo = c < 0 ? 0 : Math.max(0, c - half)
    const hi = c < 0 ? -1 : Math.min(count - 1, c + half)
    const have = {}
    for (let i = 0; i < pool.count; i++) {
      const s = _slot(i)
      if (!s || s.kind === "free") continue
      if (hard) { s.release(); continue }
      if (s.kind !== "live") continue
      if (s.idx < lo || s.idx > hi) s.crumble(s.idx < c ? -1 : 1)
      else have[s.idx] = true
    }
    for (let k = lo; k <= hi; k++) {
      if (have[k]) continue
      const s = _grab()
      if (!s) break
      _stamp++
      s.assemble(k, hard ? false : true, k < c ? -1 : 1, _stamp)
    }
  }

  onCurrentIndexChanged: {
    if (_instant) return
    const p = _prev
    _prev = currentIndex
    // the slice that was open sheds its wide picture as sand while it narrows
    if (p >= 0 && p < count && p !== currentIndex && currentIndex >= 0 && fx) {
      const g = _grab()
      if (g) { _stamp++; g.shed(p, currentIndex > p ? 1 : -1, _stamp) }
    }
    if (currentIndex >= 0) pos = currentIndex
    _sync(false)
  }
  onSlicesChanged: _sync(false)
  onCountChanged: {
    if (currentIndex >= count) positionAt(Math.max(0, count - 1))
    else Qt.callLater(sv._rebuild)
  }

  // filter / sort / search: indices mean other wallpapers now, start the row over
  property int _rev: 0
  function _rebuild() { if (currentIndex >= 0 && currentIndex < count) positionAt(currentIndex); else _sync(true) }
  Connections {
    target: sv.model
    function onRowsInserted() { sv._rev++; Qt.callLater(sv._rebuild) }
    function onRowsRemoved() { sv._rev++; Qt.callLater(sv._rebuild) }
    function onRowsMoved() { sv._rev++; Qt.callLater(sv._rebuild) }
    function onDataChanged() { sv._rev++ }
    function onModelReset() { sv._rev++; Qt.callLater(sv._rebuild) }
  }
  Component.onCompleted: Qt.callLater(function() {
    if (sv.currentIndex < 0 && sv.count > 0) sv.currentIndex = 0
    if (sv.currentIndex >= 0) sv.positionAt(sv.currentIndex)
  })

  Item {
    id: content
    // grains fall below the strip: the layer has room for them
    width: parent.width
    height: sv.stripHeight + sv.fall + sv.cell * 2
    layer.enabled: sv.fx
    layer.effect: EdgeFade { fade: sv.fade }

    Repeater {
      id: pool
      model: sv.poolSize
      onItemAdded: Qt.callLater(sv._rebuild)

      delegate: Item {
        id: slot
        required property int index

        property string kind: "free"         // free | live | dying | ghost
        property int idx: -1
        property real progress: 0            // 0 whole .. 1 sand, gone
        property real side: 1                // the side that breaks off first
        property real windSide: 1            // the way the wind blows the grains
        property int stamp: 0

        readonly property bool valid: kind !== "free" && idx >= 0 && idx < sv.count
        readonly property var item: { sv._rev; return valid && sv.model ? sv.model.get(idx) : null }
        readonly property url thumbUrl: item && item.thumb ? ImageService.fileUrl(item.thumb) : ""
        readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
        readonly property real off: idx - sv.pos
        readonly property bool selected: kind === "live" && idx === sv.currentIndex
        readonly property bool isCurrent: kind === "live" && sv.isApplied(item)
        readonly property real s: sv.skew
        readonly property real h: sv.stripHeight
        readonly property real body: kind === "ghost" ? sv.expandedWidth : sv.bodyAt(off)

        visible: valid
        width: body + s
        height: h
        x: sv.width / 2 + sv.centreAt(off) - width / 2
        y: 0
        // the open slice over everything; the closing ghost under it, over its neighbours
        z: selected ? 3 : kind === "ghost" ? 2 : kind === "live" ? 1 : 0

        function release() { anim.stop(); kind = "free"; idx = -1; progress = 0 }
        function assemble(i, animate, sd, st) {
          anim.stop()
          idx = i; kind = "live"; side = sd; windSide = sd; stamp = st
          if (animate && sv.fx) {
            progress = 1
            anim.from = 1; anim.to = 0; anim.duration = sv.crumbleMs
            anim.start()
          } else if (animate) {
            progress = 1
            anim.from = 1; anim.to = 0; anim.duration = 260
            anim.start()
          } else progress = 0
        }
        function crumble(sd) {
          anim.stop()
          kind = "dying"; side = sd; windSide = sd; stamp = sv._stamp
          anim.from = progress; anim.to = 1
          anim.duration = sv.fx ? sv.crumbleMs * (1 - progress) + 40 : 220
          anim.start()
        }
        function shed(i, sd, st) {
          anim.stop()
          idx = i; kind = "ghost"; side = sd; windSide = -sd; stamp = st
          progress = 0
          anim.from = 0; anim.to = 1; anim.duration = sv.crumbleMs
          anim.start()
        }

        NumberAnimation {
          id: anim
          target: slot
          property: "progress"
          easing.type: Easing.Linear
          onFinished: if (slot.kind === "dying" || slot.kind === "ghost") slot.release()
        }

        readonly property real baseOpacity: sv.liftedIndex === idx && kind === "live" ? 0
          : (selected || kind === "ghost") ? 1 : 0.72
        opacity: baseOpacity
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Image {
          id: img
          width: slot.width
          height: slot.h
          visible: false                       // only feeds the shader
          source: sv.fx ? slot.thumbUrl : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 640
        }
        // the full-size picture (HiRes) takes over from the thumbnail once it is decoded
        Image {
          id: hiImg
          width: slot.width
          height: slot.h
          visible: false
          source: sv.fx && slot.item && slot.width * slot._dpr >= 200 ? HiRes.source(slot.item) : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: Math.min(7680, Math.ceil(slot.width * slot._dpr * 1.25 / 128) * 128)
        }
        readonly property Image _tex: hiImg.status === Image.Ready ? hiImg : img

        // ---- GPU: the slice drawn (and crumbled) by the sand shader ----
        Loader {
          id: fxLoader
          active: sv.fx && slot.valid
          // room for the grains: below, and sideways where the wind takes them
          readonly property real mx: sv.windRatio * sv.fall + sv.cell * 2
          x: -mx
          y: 0
          width: slot.width + mx * 2
          height: slot.h + sv.fall + sv.cell * 2
          sourceComponent: ShaderEffect {
            readonly property real iw: Math.max(1, slot._tex.implicitWidth)
            readonly property real ih: Math.max(1, slot._tex.implicitHeight)
            property var source: slot._tex
            property real progress: slot.progress
            property real cell: sv.cell
            property real qw: width
            property real qh: height
            property real sx: fxLoader.mx
            property real sy: 0
            property real sw: slot.width
            property real sh: slot.h
            property real skew: slot.s
            property real fall: sv.fall
            property real wind: sv.windRatio * slot.windSide
            property real dir: slot.side
            property real ready: img.status === Image.Ready ? 1 : 0
            property real seed: (slot.idx % 97) * 0.731
            property vector4d crop: {
              const a = iw / ih, b = sw / Math.max(1, sh)
              return b < a ? Qt.vector4d(0.5 - 0.5 * b / a, 0, b / a, 1)
                           : Qt.vector4d(0, 0.5 - 0.5 * a / b, 1, a / b)
            }
            property color base: sv.colors ? sv.colors.surfaceContainerHigh : "#2a2a2b"
            fragmentShader: Qt.resolvedUrl("shaders/sand.frag.qsb")
          }
        }

        // ---- software renderer: shear a clipping box, counter-shear the image; sand = fade ----
        Item {
          visible: !sv.fx
          anchors.fill: parent
          opacity: 1 - slot.progress
          Shape {
            anchors.fill: parent
            ShapePath {
              strokeWidth: -1
              fillColor: sv.colors ? sv.colors.alpha(sv.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
              startX: slot.s; startY: 0
              PathLine { x: slot.width; y: 0 }
              PathLine { x: slot.width - slot.s; y: slot.h }
              PathLine { x: 0; y: slot.h }
              PathLine { x: slot.s; y: 0 }
            }
          }
          Item {
            width: slot.width - slot.s
            height: slot.h
            clip: true
            // keep it a hair translucent: the software renderer culls behind opaque images
            opacity: swImg.status === Image.Ready ? 0.999 : 0
            transform: Matrix4x4 {
              matrix: Qt.matrix4x4(1, -slot.s / Math.max(1, slot.h), 0, slot.s, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            Image {
              id: swImg
              width: slot.width
              height: slot.h
              source: !sv.fx ? slot.thumbUrl : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              sourceSize.width: 640
              transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, slot.s / Math.max(1, slot.h), 0, -slot.s, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
              }
            }
          }
        }

        // ring: selected = primary, applied = tertiary; it goes with the sand
        Shape {
          anchors.fill: parent
          visible: slot.selected || slot.isCurrent
          opacity: Math.max(0, 1 - slot.progress * 2.5)
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            fillColor: "transparent"
            strokeWidth: slot.selected ? 2.5 : 2
            strokeColor: !sv.colors ? "#9499b2"
              : slot.selected ? sv.colors.primary
              : sv.colors.alpha(sv.colors.tertiary, 0.9)
            joinStyle: ShapePath.MiterJoin
            startX: slot.s; startY: 0
            PathLine { x: slot.width; y: 0 }
            PathLine { x: slot.width - slot.s; y: slot.h }
            PathLine { x: 0; y: slot.h }
            PathLine { x: slot.s; y: 0 }
          }
        }

        ThumbBadges {
          anchors.fill: parent
          opacity: slot.selected && slot.progress < 0.3 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 180 } }
          colors: sv.colors
          kind: sv.kindOf(slot.item)
          favourite: sv.isFavourite(slot.item)
          applied: slot.isCurrent
          leftInset: 10 + slot.s * 0.12
          rightInset: 10 + slot.s
        }

        MouseArea {
          id: sliceMouse
          objectName: slot.kind === "live" ? "card-" + slot.idx : ""
          anchors.fill: parent
          enabled: slot.kind === "live"
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          containmentMask: QtObject {
            function contains(p: point): bool {
              const left = slot.s * (1 - p.y / Math.max(1, slot.h))
              return p.y >= 0 && p.y <= slot.h && p.x >= left && p.x <= left + slot.width - slot.s
            }
          }
          onContainsMouseChanged: if (containsMouse) sv.hoverSelect(sliceMouse, sliceMouse.mouseX, sliceMouse.mouseY, slot.idx)
          onPositionChanged: function(mouse) { sv.hoverSelect(sliceMouse, mouse.x, mouse.y, slot.idx) }
          onClicked: function(mouse) { sv.click(sliceMouse, mouse, slot.idx) }
        }
      }
    }
  }

  // selected wallpaper's name
  Text {
    y: sv.stripHeight + 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - 40, sv.expandedWidth)
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideMiddle
    text: sv.currentItem ? (sv.currentItem.name || "") : ""
    font.family: sv.colors ? sv.colors.font : "monospace"
    font.pixelSize: 13
    color: sv.colors ? sv.colors.alpha(sv.colors.surfaceText, 0.9) : "#ccc"
    style: Text.Raised
    styleColor: "#90000000"
  }

  RowWheel {
    anchors.fill: parent
    z: 5
    onStep: function(n) {
      if (sv.count === 0) return
      sv.keyboardNav = true
      const from = sv.currentIndex < 0 ? 0 : sv.currentIndex
      sv.currentIndex = Math.max(0, Math.min(sv.count - 1, from + n))
    }
  }
}
