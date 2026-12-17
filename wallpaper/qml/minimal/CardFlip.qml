pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell.Io
import ".."
import "../services"

// Right-click on a picker card: the card lifts out of the view and turns over. Its back is
// a dimmed, blurred copy of the wallpaper with the details, the tags (click to search, x to
// remove, + to add, re-tag with Ollama) and the actions that used to live in the right-click
// menu. Big cards turn over in place; smaller ones fly to the middle of the screen while
// they turn and grow. Hex cards stay hexagons. Esc, a click outside or another right-click
// turns it back into its slot.
Item {
  id: cf

  property var colors
  property var service
  property var upscaler                // Upscaler: the back's upscale button
  readonly property bool fx: GraphicsInfo.api !== GraphicsInfo.Software

  // "", "opening", "open", "closing"
  property string _phase: ""
  readonly property bool open: _phase !== ""
  // the view hides this card while it is lifted out
  readonly property int liftIndex: _phase !== "" ? index : -1

  property var item: null          // { name, type, thumb, path, weId, videoFile, mtime, applyCount, hue, saturation }
  property int index: -1
  property string shape: "rect"     // "rect" | "hex" | "slant"
  property real radius: 12
  property real slant: 0            // "slant": horizontal lean per px of height (WallView.cardSlant)
  readonly property real lean: shape === "slant" ? slant * card.height : 0   // px, at the current size
  property bool inPlace: false
  property real fromX; property real fromY; property real fromW; property real fromH
  property real toX; property real toY; property real toW; property real toH
  property real t: 0                // 0 = in the slot, face up; 1 = turned over

  signal action(string what, var item)
  signal tagSearch(string tag)

  // r: the card's rect in our coordinates
  function show(it, idx, r, cardShape, cardRadius, cardSlant) {
    if (!it || !r) return
    flipAnim.stop()
    item = it
    index = idx
    slant = cardSlant > 0 ? cardSlant : 0
    shape = cardShape === "hex" ? "hex" : (cardShape === "slant" && slant > 0) ? "slant" : "rect"
    radius = cardRadius > 0 ? cardRadius : 12
    fromX = r.x; fromY = r.y; fromW = Math.max(40, r.width); fromH = Math.max(40, r.height)
    const k = shape === "slant" ? slant : 0
    // big cards turn over where they are, unless they are (partly) off screen, e.g. a
    // list still scrolling to them
    inPlace = shape !== "hex" && fromW - k * fromH >= 600 && fromH >= 340
      && fromX >= 0 && fromY >= 0 && fromX + fromW <= width && fromY + fromH <= height
    if (inPlace) {
      toX = fromX; toY = fromY; toW = fromW; toH = fromH
    } else if (shape === "hex") {
      toH = Math.min(700, height * 0.78)
      toW = toH * fromW / fromH
      toX = (width - toW) / 2; toY = (height - toH) / 2
    } else {
      // the parallelogram's width matches a rect card's; its bounding box is wider by the lean
      const w = Math.min(800, width * 0.56)
      toH = Math.round(w * 0.6)
      toW = w + k * toH
      toX = (width - toW) / 2; toY = (height - toH) / 2
    }
    cardBack.reset()
    _metaRev++
    FileMetadataService.probeIfNeeded(_key, item.type === "static" ? item.path : (item.videoFile || ""), item.type)
    t = 0
    _phase = "opening"
    flipAnim.to = 1
    flipAnim.duration = inPlace ? 420 : 560
    flipAnim.start()
  }

  function hide() {
    if (_phase === "" || _phase === "closing") return
    cardBack.reset()
    action("focus", null)          // keys back to the picker (the tag field may have had them)
    _phase = "closing"
    flipAnim.stop()
    flipAnim.to = 0
    flipAnim.duration = inPlace ? 360 : 480
    flipAnim.start()
  }

  NumberAnimation {
    id: flipAnim
    target: cf
    property: "t"
    easing.type: Easing.InOutCubic
    onFinished: {
      if (cf._phase === "closing") { cf._phase = ""; cf.item = null; cf.index = -1 }
      else if (cf._phase === "opening") cf._phase = "open"
    }
  }

  function _lerp(a, b) { return a + (b - a) * t }

  // ── data for the back ──
  readonly property string _key: !item ? "" : (item.weId ? item.weId
    : (item.thumb ? ImageService.thumbKey(item.thumb, item.name) : item.name))
  // the service swaps tagsDb / favouritesDb for a new object on every change; read them
  // here so these re-evaluate
  readonly property var tags: {
    if (!service || !item) return []
    void service.tagsDb
    return service.getWallpaperTags(item.name, item.weId, item.thumb)
  }
  readonly property bool favourite: {
    if (!service || !item) return false
    void service.favouritesDb
    return service.isFavourite(item.name, item.weId)
  }
  property int _metaRev: 0
  Connections {
    target: FileMetadataService
    function onMetadataReady(key) { if (key === cf._key) cf._metaRev++ }
  }
  readonly property var _meta: {
    void _metaRev
    return _key ? FileMetadataService.getMetadata(_key) : null
  }

  // Workshop items: title and Steam tags from project.json
  property var _project: null
  FileView {
    path: (cf.item && cf.item.weId && Config.weDir) ? Config.weDir + "/" + cf.item.weId + "/project.json" : ""
    onLoaded: { try { cf._project = JSON.parse(text().replace(/^﻿/, "")) } catch (e) { cf._project = null } }
    onLoadFailed: cf._project = null
    onPathChanged: cf._project = null
  }

  readonly property string title: {
    if (!item) return ""
    if (_project && _project.title) return _project.title
    return item.name.replace(/\.[^.\/]+$/, "")
  }
  readonly property string typeLabel: !item ? "" : item.type === "we" ? "Wallpaper Engine scene"
    : item.type === "video" ? (item.weId ? "Workshop video" : "Video") : "Picture"
  readonly property string infoLine: {
    if (!item) return ""
    var p = [typeLabel]
    if (_meta && _meta.width > 0) p.push(_meta.width + " × " + _meta.height)
    if (_meta && _meta.filesize > 0) p.push(FileMetadataService.formatSize(_meta.filesize))
    var ext = item.type === "static" ? FileMetadataService.formatExt(item.name)
      : (item.videoFile ? FileMetadataService.formatExt(item.videoFile) : "")
    if (ext) p.push(ext)
    return p.join("   ·   ")
  }
  readonly property string historyLine: {
    if (!item) return ""
    var p = []
    if (item.mtime > 0) {
      const d = new Date(item.mtime > 1e12 ? item.mtime : item.mtime * 1000)
      p.push("Added " + d.toLocaleDateString(Qt.locale(), "d MMM yyyy"))
    }
    var n = item.applyCount || 0
    p.push(n === 0 ? "Never applied" : n === 1 ? "Applied once" : "Applied " + n + " times")
    if (item.weId) p.push("Workshop " + item.weId)
    return p.join("   ·   ")
  }

  // ── tags ──
  function _norm(s) { return s.trim().toLowerCase().replace(/\s+/g, "-").replace(/[^\p{L}\p{N}\-_]/gu, "") }
  function addTags(text) {
    if (!item || !service) return
    var cur = tags.slice()
    var parts = text.split(",")
    for (let i = 0; i < parts.length; i++) {
      const tg = _norm(parts[i])
      if (tg && cur.indexOf(tg) < 0) cur.push(tg)
    }
    if (cur.length !== tags.length) service.setWallpaperTags(item.name, item.weId, cur, item.thumb)
  }
  function removeTag(tg) {
    if (!item || !service) return
    service.setWallpaperTags(item.name, item.weId, tags.filter(function(x) { return x !== tg }), item.thumb)
  }
  property bool retagging: false
  function retag() {
    if (!_key || retagging) return
    retagging = true
    retagTimeout.restart()
    DaemonClient.retagOne(_key, function(res, err) {
      if (err) { cf.retagging = false; cf.action("toast", { text: "Re-tag failed: " + (err.message || "error") }) }
    })
  }
  onTagsChanged: if (retagging) retagging = false
  Timer { id: retagTimeout; interval: 45000; onTriggered: cf.retagging = false }

  // ── outside the card ──
  visible: open
  // how dark the scrim is; the selector dims the bar strip (outside our window) to match.
  // No compositor blur: Hyprland can only switch it on/off, which popped mid-flip.
  readonly property real scrim: (inPlace ? 0.38 : 0.5) * t
  Rectangle {
    anchors.fill: parent
    color: "black"
    opacity: cf.scrim
  }
  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    onPressed: cf.hide()
    onWheel: function(w) { w.accepted = true }
  }

  // ── the card ──
  Flipable {
    id: card
    x: cf._lerp(cf.fromX, cf.toX)
    y: cf._lerp(cf.fromY, cf.toY)
    width: cf._lerp(cf.fromW, cf.toW)
    height: cf._lerp(cf.fromH, cf.toH)
    // lifts a little towards the viewer mid-turn
    scale: 1 + (cf.inPlace ? 0.05 : 0.08) * Math.sin(Math.PI * cf.t)
    transform: Rotation {
      origin.x: card.width / 2
      origin.y: card.height / 2
      axis { x: 0; y: 1; z: 0 }
      angle: 180 * cf.t
    }

    // under both faces: eats clicks that miss the controls (so they don't reach the
    // scrim), right-click turns it back
    MouseArea {
      z: -1
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onClicked: function(m) { if (m.button === Qt.RightButton) cf.hide() }
      onWheel: function(w) { w.accepted = true }
    }

    front: Item {
      anchors.fill: parent
      layer.enabled: cf.fx
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: cf.cardMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }
      clip: !cf.fx
      Rectangle {
        anchors.fill: parent
        color: cf.colors ? cf.colors.surfaceContainerHigh : "#2a2a2b"
      }
      Image {
        id: frontImg
        anchors.fill: parent
        source: cf.item && cf.item.thumb ? ImageService.fileUrl(cf.item.thumb) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: 960
        sourceSize.height: 540
      }
      CardOutline { anchors.fill: parent; flip: cf; colors: cf.colors }
    }

    back: CardBack {
      id: cardBack
      anchors.fill: parent
      flip: cf
      colors: cf.colors
      layer.enabled: cf.fx
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: cf.cardMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }
      clip: !cf.fx
    }
  }

  // alpha masks for both faces: a rounded rectangle the card's size, or a hexagon drawn
  // once at the final size and stretched by MultiEffect (so the path is not rebuilt on
  // every animation frame). Separate items: a Shape toggled by `visible` inside a hidden
  // layer never got drawn into it.
  readonly property Item cardMask: shape === "hex" ? hexMask : shape === "slant" ? slantMask : rectMask
  Item {
    id: rectMask
    width: card.width
    height: card.height
    visible: false
    layer.enabled: true
    Rectangle {
      anchors.fill: parent
      radius: cf.radius
      color: "white"
    }
  }
  // "/" parallelogram: a rounded rect sheared so its top edge starts `lean` in from the
  // left and its bottom edge ends `lean` short of the right (as the coverflow draws it)
  Item {
    id: slantMask
    width: card.width
    height: card.height
    visible: false
    layer.enabled: true
    layer.smooth: true
    SlantRect {
      flip: cf
      color: "white"
    }
  }
  Item {
    id: hexMask
    width: Math.max(1, cf.toW)
    height: Math.max(1, cf.toH)
    visible: false
    layer.enabled: true
    layer.smooth: true
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      HexPath { w: hexMask.width; h: hexMask.height; fillColor: "white"; strokeColor: "transparent" }
    }
  }

  component HexPath: ShapePath {
    id: hp
    property real w
    property real h
    startX: w / 2; startY: 0
    PathLine { x: hp.w;     y: hp.h / 4 }
    PathLine { x: hp.w;     y: hp.h * 3 / 4 }
    PathLine { x: hp.w / 2; y: hp.h }
    PathLine { x: 0;        y: hp.h * 3 / 4 }
    PathLine { x: 0;        y: hp.h / 4 }
    PathLine { x: hp.w / 2; y: 0 }
  }
}
