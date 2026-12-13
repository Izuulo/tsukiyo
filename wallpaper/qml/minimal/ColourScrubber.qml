import QtQuick

// A thin bar under every view: one sliver per wallpaper in list order, coloured by its colour
// group (the same 12 hues + mono as the filter dots), so in colour sort the library reads as
// a gradient. Click or drag to jump; the marker is the selected card. Works for any view
// through WallView's currentIndex / positionAt, so a new view gets it for free.
Item {
  id: cs

  property var colors
  property var model
  property int currentIndex: -1
  signal jump(int index)

  readonly property int count: model ? model.count : 0
  implicitHeight: 14
  visible: count > 1

  function _colourOf(it) {
    const h = it ? it.hue : -1
    if (typeof h !== "number" || h < 0 || h >= 12) return Qt.hsla(0, 0, 0.55, 1)
    return Qt.hsla(h / 12, 0.62, 0.56, 1)
  }

  Canvas {
    id: canvas
    anchors.left: parent.left; anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    height: 6
    renderStrategy: Canvas.Cooperative
    onPaint: {
      const ctx = getContext("2d")
      ctx.reset()
      const n = cs.count
      if (n === 0) return
      const w = width / n
      for (let i = 0; i < n; i++) {
        ctx.fillStyle = cs._colourOf(cs.model.get(i))
        ctx.fillRect(Math.floor(i * w), 0, Math.ceil(w) + 1, height)
      }
    }
    layer.enabled: true
    layer.smooth: true
    Connections {
      target: cs.model
      ignoreUnknownSignals: true
      function onCountChanged() { canvas.requestPaint() }
      function onDataChanged() { canvas.requestPaint() }
    }
    onWidthChanged: requestPaint()
    Component.onCompleted: requestPaint()
  }
  // rounded ends over the canvas
  Rectangle {
    anchors.fill: canvas
    radius: 3
    color: "transparent"
    border.width: 1
    border.color: cs.colors ? cs.colors.alpha(cs.colors.surface, 0.5) : "#40000000"
  }

  Rectangle {
    visible: cs.currentIndex >= 0 && cs.count > 0
    width: 4; height: 14
    radius: 2
    y: 0
    x: cs.count > 0 ? (cs.currentIndex + 0.5) / cs.count * cs.width - width / 2 : 0
    color: cs.colors ? cs.colors.surfaceText : "white"
    border.width: 1
    border.color: "#80000000"
    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
  }

  MouseArea {
    anchors.fill: parent
    anchors.topMargin: -6; anchors.bottomMargin: -6
    cursorShape: Qt.PointingHandCursor
    function _at(mx) { return Math.max(0, Math.min(cs.count - 1, Math.floor(mx / cs.width * cs.count))) }
    onPressed: function(m) { cs.jump(_at(m.x)) }
    onPositionChanged: function(m) { if (pressed) cs.jump(_at(m.x)) }
  }
}
