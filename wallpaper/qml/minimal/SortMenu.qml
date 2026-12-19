pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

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

  // A Popup, drawn in the window's overlay: as a plain child it stuck out above the dock, and Qt (6.12) doesn't
  // deliver clicks to the part of a child outside its parents' bounds, so they went to the wallpapers under it.
  Popup {
    id: list
    parent: chip
    visible: sm.open
    onClosed: sm.open = false
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    padding: 6
    x: (chip.width - width) / 2
    y: -height - 8
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 120 } }
    background: Rectangle {
      radius: 12
      color: sm.colors ? sm.colors.alpha(sm.colors.surface, 0.96) : "#f0131315"
      border.width: 1
      border.color: sm.colors ? sm.colors.alpha(sm.colors.outline, 0.25) : "#33ffffff"
      HoverHandler { id: listHover }
    }

    contentItem: Column {
      id: col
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
          MouseArea { anchors.fill: parent; onClicked: sm.choose(row.modelData.v) }
        }
      }
    }
  }
}
