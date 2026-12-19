pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../services"
import "MinimalLogic.js" as L

// A sideways row of skewed wallpaper slices (minimalUi.view "slices"). The selected slice
// widens to a 16:9-ish window and the row glides to keep it centred. See WallView.
WallView {
  id: sv

  readonly property real stripHeight: Math.round(Math.min(availHeight * 0.55, 560))
  readonly property real captionHeight: 40
  readonly property real narrowWidth: 78       // visible top edge of an idle slice
  readonly property real gap: 8
  readonly property real skew: Math.round(stripHeight * Math.tan(13 * Math.PI / 180))
  readonly property real expandedWidth: Math.round(Math.min(stripHeight * 16 / 9, availWidth * 0.62))
  property real fade: Math.min(260, width * 0.18)  // px at left and right that blur, then fade out
  property bool _instant: false              // positionAt: no width / scroll animation

  implicitWidth: availWidth                  // the ends fade out, so use the whole width
  implicitHeight: stripHeight + captionHeight
  framed: false                              // sits straight on the wallpaper
  cardRadius: 6
  cardShape: "slant"
  cardSlant: skew / Math.max(1, stripHeight)
  navHint: "←→ browse"
  busy: list.moving || list.scrolling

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
    list.currentIndex = idx
    list.positionViewAtIndex(idx, ListView.Center)
    Qt.callLater(() => { sv._instant = false })
  }

  // the view's currentIndex is the truth; the list follows it (and reports back if it clamps)
  onCurrentIndexChanged: if (list.currentIndex !== currentIndex) list.currentIndex = currentIndex


  Item {
    id: content
    // soft ends: the strip blurs, then fades out, towards both sides (GPU path)
    layer.enabled: sv.fx
    layer.effect: EdgeFade { fade: sv.fade }
    width: parent.width
    height: sv.stripHeight

    ListView {
      id: list
      anchors.fill: parent
      orientation: ListView.Horizontal
      model: sv.model
      interactive: false
      clip: true
      // neighbours interlock along their slanted edges, `gap` apart
      spacing: sv.gap - sv.skew
      cacheBuffer: Math.round(sv.expandedWidth * 1.5)
      keyNavigationEnabled: false
      highlight: Item {}
      highlightFollowsCurrentItem: true
      highlightMoveDuration: sv._instant ? 0 : 260
      highlightResizeDuration: 0
      highlightRangeMode: ListView.StrictlyEnforceRange
      preferredHighlightBegin: (width - sv.expandedWidth - sv.skew) / 2
      preferredHighlightEnd: (width + sv.expandedWidth + sv.skew) / 2
      header: Item { width: Math.max(0, (list.width - sv.expandedWidth - sv.skew) / 2); height: 1 }
      footer: Item { width: Math.max(0, (list.width - sv.expandedWidth - sv.skew) / 2); height: 1 }

      onCurrentIndexChanged: if (currentIndex >= 0 && sv.currentIndex !== currentIndex) sv.currentIndex = currentIndex

      // the highlight glide doesn't count as `moving`; treat any recent contentX change as busy
      property bool scrolling: false
      onContentXChanged: { scrolling = true; scrollStop.restart() }
      Timer { id: scrollStop; interval: 90; onTriggered: list.scrolling = false }

      delegate: Item {
        id: slice
        required property int index
        required property var model

        readonly property bool selected: sv.currentIndex === index
        readonly property bool isCurrent: sv.isApplied(model)
        readonly property real s: sv.skew
        readonly property real h: height
        // parallelogram leaning right: top edge from s..width, bottom edge from 0..width-s
        width: (selected ? sv.expandedWidth : sv.narrowWidth) + s
        height: list.height
        z: selected ? 2 : 1
        opacity: sv.liftedIndex === slice.index ? 0 : 1
        Behavior on width {
          enabled: !sv._instant
          NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
        }

        // fx: anti-aliased skewed mask
        Shape {
          id: maskShape
          anchors.fill: parent
          visible: false
          layer.enabled: sv.fx
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            strokeWidth: -1
            fillColor: "white"
            startX: slice.s; startY: 0
            PathLine { x: slice.width; y: 0 }
            PathLine { x: slice.width - slice.s; y: slice.h }
            PathLine { x: 0; y: slice.h }
            PathLine { x: slice.s; y: 0 }
          }
        }
        // backing so a slice reads before its image loads
        Shape {
          anchors.fill: parent
          ShapePath {
            strokeWidth: -1
            fillColor: sv.colors ? sv.colors.alpha(sv.colors.surfaceContainerHigh, 0.9) : "#2a2a2b"
            startX: slice.s; startY: 0
            PathLine { x: slice.width; y: 0 }
            PathLine { x: slice.width - slice.s; y: slice.h }
            PathLine { x: 0; y: slice.h }
            PathLine { x: slice.s; y: 0 }
          }
        }
        Item {
          anchors.fill: parent
          // software renderer culls whatever an opaque image's bounding box hides, sheared clip
          // or not: keep it a hair translucent so the neighbours' slanted ends still paint
          opacity: img.status === Image.Ready ? (slice.selected ? (sv.fx ? 1 : 0.999) : 0.72) : 0
          Behavior on opacity { NumberAnimation { duration: 200 } }

          MultiEffect {
            visible: sv.fx
            anchors.fill: parent
            source: img
            maskEnabled: true
            maskSource: maskShape
          }

          // software renderer: shear a clipping box, counter-shear the image inside it
          // (with fx the image only feeds the MultiEffect above, through its layer)
          Item {
            width: slice.width - slice.s
            height: slice.h
            clip: !sv.fx
            transform: Matrix4x4 {
              matrix: Qt.matrix4x4(1, -slice.s / Math.max(1, slice.h), 0, slice.s, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            WallThumb {
              id: img
              width: slice.width
              height: slice.h
              item: slice.model
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
              sourceSize.height: Math.min(540, sv.stripHeight)
              visible: !sv.fx
              layer.enabled: sv.fx
              transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, slice.s / Math.max(1, slice.h), 0, -slice.s, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
              }
            }
          }
        }

        // ring: selected = primary, applied = tertiary (thinner, always on)
        Shape {
          anchors.fill: parent
          visible: slice.selected || slice.isCurrent
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            fillColor: "transparent"
            strokeWidth: slice.selected ? 2.5 : 2
            strokeColor: !sv.colors ? "#9499b2"
              : slice.selected ? sv.colors.primary
              : sv.colors.alpha(sv.colors.tertiary, 0.9)
            joinStyle: ShapePath.MiterJoin
            startX: slice.s; startY: 0
            PathLine { x: slice.width; y: 0 }
            PathLine { x: slice.width - slice.s; y: slice.h }
            PathLine { x: 0; y: slice.h }
            PathLine { x: slice.s; y: 0 }
          }
        }

        ThumbBadges {
          anchors.fill: parent
          opacity: slice.selected ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 180 } }
          colors: sv.colors
          kind: sv.kindOf(slice.model)
          favourite: sv.isFavourite(slice.model)
          applied: slice.isCurrent
          // the slanted sides cut into the corners: push the badges in
          leftInset: 10 + slice.s * 0.12
          rightInset: 10 + slice.s
        }

        MouseArea {
          id: sliceMouse
          objectName: "card-" + slice.index   // WallView.cardRect() finds it
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          // only the parallelogram, so overlapping neighbours don't steal the pointer
          containmentMask: QtObject {
            function contains(p: point): bool {
              const left = slice.s * (1 - p.y / Math.max(1, slice.h))
              return p.y >= 0 && p.y <= slice.h && p.x >= left && p.x <= left + slice.width - slice.s
            }
          }
          onContainsMouseChanged: if (containsMouse) sv.hoverSelect(sliceMouse, sliceMouse.mouseX, sliceMouse.mouseY, slice.index)
          onPositionChanged: function(mouse) { sv.hoverSelect(sliceMouse, mouse.x, mouse.y, slice.index) }
          onClicked: function(mouse) { sv.click(sliceMouse, mouse, slice.index) }
        }
      }
    }
  }

  // selected wallpaper's name
  Text {
    anchors.top: content.bottom
    anchors.topMargin: 12
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - 40, sv.expandedWidth)
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideMiddle
    text: sv.currentItem ? (sv.currentItem.name || "") : ""
    font.family: sv.colors ? sv.colors.font : "monospace"
    font.pixelSize: 13
    color: sv.colors ? sv.colors.alpha(sv.colors.surfaceText, 0.9) : "#ccc"
    style: Text.Raised                       // no card behind it: keep it readable on any wallpaper
    styleColor: "#90000000"
  }

  // wheel / touchpad, either axis: one notch = one slice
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
