pragma ComponentBehavior: Bound
import QtQuick

// The sort, in the dock's filter bar: a chip with the current order that opens a short list
// above it. "Custom" is the order you arranged (shift + ←/→ moves the selected wallpaper,
// the card's back has front / back). The choice is saved (minimalUi.sort).
Item {
  id: sm

  property var colors
  property var service
  property bool open: false
  readonly property string mode: service ? service.sortMode : "color"

  readonly property var sorts: [
    { v: "date", t: "Newest", i: "\u{f00f0}" },
    { v: "color", t: "Colour", i: "\u{f03d8}" },
    { v: "pop", t: "Pop", i: "\u{f0238}" },
    { v: "richness", t: "Colourful", i: "\u{f0b74}" },
    { v: "minimalist", t: "Minimal", i: "\u{f0764}" },
    { v: "applied", t: "Most used", i: "\u{f04c5}" },
    { v: "custom", t: "Custom", i: "\u{f04e1}", hint: "shift ← → to move" }
  ]
  readonly property var current: sorts.find(function(s) { return s.v === sm.mode }) || sorts[1]

  implicitWidth: chip.implicitWidth
  implicitHeight: chip.implicitHeight

  function choose(v) {
    open = false
    if (service) service.setSort(v)
  }

  Chip {
    id: chip
    colors: sm.colors
    implicitHeight: 28
    icon: sm.current.i
    text: "Sort: " + sm.current.t
    checked: sm.open
    onClicked: sm.open = !sm.open
  }

  // closes a moment after the cursor leaves the chip and the list
  HoverHandler { id: chipHover }
  readonly property bool _hovered: chipHover.hovered || listHover.hovered
  on_HoveredChanged: if (_hovered) leaveTimer.stop(); else if (open) leaveTimer.restart()
  Timer { id: leaveTimer; interval: 700; onTriggered: sm.open = false }

  Rectangle {
    id: list
    visible: opacity > 0
    opacity: sm.open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 120 } }
    anchors.bottom: chip.top; anchors.bottomMargin: 8
    anchors.horizontalCenter: chip.horizontalCenter
    width: col.implicitWidth + 12
    height: col.implicitHeight + 12
    radius: 12
    color: sm.colors ? sm.colors.alpha(sm.colors.surface, 0.96) : "#f0131315"
    border.width: 1
    border.color: sm.colors ? sm.colors.alpha(sm.colors.outline, 0.25) : "#33ffffff"
    HoverHandler { id: listHover }

    Column {
      id: col
      x: 6; y: 6
      spacing: 2
      Repeater {
        model: sm.sorts
        Rectangle {
          id: row
          required property var modelData
          readonly property bool sel: sm.mode === modelData.v
          width: Math.max(180, rowContent.implicitWidth + 24)
          height: 30
          radius: 8
          color: !sm.colors ? "transparent"
            : sel ? sm.colors.alpha(sm.colors.primary, 0.2)
            : rowHover.hovered ? sm.colors.alpha(sm.colors.surfaceText, 0.08) : "transparent"
          Row {
            id: rowContent
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.i
              font.family: sm.colors ? sm.colors.iconFont : "Symbols Nerd Font"
              font.pixelSize: 14
              color: !sm.colors ? "#ddd" : row.sel ? sm.colors.primary : sm.colors.surfaceText
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.t
              font.family: sm.colors ? sm.colors.font : "monospace"
              font.pixelSize: 12
              color: !sm.colors ? "#ddd" : row.sel ? sm.colors.primary : sm.colors.surfaceText
            }
            Text {
              visible: !!row.modelData.hint
              anchors.verticalCenter: parent.verticalCenter
              text: row.modelData.hint || ""
              font.family: sm.colors ? sm.colors.font : "monospace"
              font.pixelSize: 11
              color: sm.colors ? sm.colors.alpha(sm.colors.surfaceText, 0.45) : "#888"
            }
          }
          HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
          TapHandler { onTapped: sm.choose(row.modelData.v) }
        }
      }
    }
  }
}
