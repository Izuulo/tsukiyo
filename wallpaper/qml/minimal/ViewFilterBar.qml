pragma ComponentBehavior: Bound
import QtQuick

// One-line search + filters that sits under every picker view, above the key hints:
// search field, type chips, colour dots, favourites, the sort, and a reset when anything is on.
// Drives WallpaperSelectorService directly (same properties as FilterPanel).
Item {
  id: fb

  property var colors
  property var service
  property bool backed: false          // own frosted pill (when the view has no card behind it)
  readonly property bool searchFocused: search.activeFocus
  readonly property bool menuOpen: sortMenu.open      // the sort list (keeps the dock up)
  // Esc on an empty field / Tab: hand the keyboard back to the scene
  signal searchDone()
  // while typing: a browse key for the view, and ↵ (ctrl: pick monitors)
  signal navKey(string key)
  signal applyRequested(bool pickMonitors)

  function focusSearch() { search.forceActiveFocus(); search.selectAll() }

  readonly property bool _active: !!service && (service.nameQuery !== "" || service.selectedTypeFilter !== ""
    || service.selectedColorFilter !== -1 || service.favouriteFilterActive)
  readonly property var _types: [
    { v: "", t: "All" }, { v: "static", t: "Pictures" }, { v: "video", t: "Videos" }, { v: "we", t: "Engine" }
  ]

  implicitWidth: row.implicitWidth + (backed ? 20 : 0)
  implicitHeight: backed ? 42 : 30

  Rectangle {
    anchors.fill: parent
    visible: fb.backed
    radius: 14
    color: fb.colors ? fb.colors.alpha(fb.colors.surface, 0.78) : "#c8131315"
    border.width: 1
    border.color: fb.colors ? fb.colors.alpha(fb.colors.outline, 0.18) : "#33ffffff"
  }

  function _reset() {
    const s = service
    if (!s) return
    search.text = ""
    s.nameQuery = ""
    s.selectedTypeFilter = ""
    s.selectedColorFilter = -1
    s.favouriteFilterActive = false
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 12

    // search
    Rectangle {
      width: search.activeFocus ? 320 : 250
      Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
      height: 30
      radius: 10
      color: fb.colors ? fb.colors.alpha(fb.colors.surfaceText, search.activeFocus ? 0.08 : 0.05) : "#10ffffff"
      border.width: 1
      border.color: !fb.colors ? "#555" : search.activeFocus ? fb.colors.alpha(fb.colors.primary, 0.7)
        : fb.colors.alpha(fb.colors.outline, 0.25)
      Text {
        id: searchIcon
        anchors.left: parent.left; anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0349}"
        font.family: fb.colors ? fb.colors.iconFont : "Symbols Nerd Font"
        font.pixelSize: 13
        color: fb.colors ? fb.colors.alpha(fb.colors.surfaceText, 0.55) : "#aaa"
      }
      TextInput {
        id: search
        anchors.left: searchIcon.right; anchors.leftMargin: 8
        anchors.right: clearQ.visible ? clearQ.left : parent.right; anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        font.family: fb.colors ? fb.colors.font : "monospace"
        font.pixelSize: 12
        color: fb.colors ? fb.colors.surfaceText : "#ddd"
        selectionColor: fb.colors ? fb.colors.alpha(fb.colors.primary, 0.4) : "#555"
        selectByMouse: true
        text: fb.service ? fb.service.nameQuery : ""
        onTextEdited: if (fb.service) fb.service.nameQuery = text
        // Esc clears the search; on an empty field it leaves the field (a second Esc closes)
        Keys.onEscapePressed: function(e) {
          if (text !== "") { text = ""; if (fb.service) fb.service.nameQuery = "" }
          else fb.searchDone()
          e.accepted = true
        }
        // Browsing while typing: arrows and page keys move the selection in the view and the
        // field keeps the keyboard, so you can type, look, refine. shift + ←/→ still moves
        // the text cursor. ↵ applies the selected wallpaper, Tab hands the keyboard back.
        Keys.onPressed: function(e) {
          const shift = e.modifiers & Qt.ShiftModifier
          const k = e.key === Qt.Key_Up ? "up" : e.key === Qt.Key_Down ? "down"
            : e.key === Qt.Key_PageUp ? "pageup" : e.key === Qt.Key_PageDown ? "pagedown"
            : (e.key === Qt.Key_Left && !shift) ? "left" : (e.key === Qt.Key_Right && !shift) ? "right" : ""
          if (k !== "") { fb.navKey(k); e.accepted = true; return }
          if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            fb.applyRequested(!!(e.modifiers & Qt.ControlModifier)); e.accepted = true; return
          }
          if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) { fb.searchDone(); e.accepted = true; return }
        }
        Text {
          visible: !search.text
          anchors.verticalCenter: parent.verticalCenter
          text: search.activeFocus ? "type to filter · arrows browse · ↵ apply" : "Search   /"
          font: search.font
          color: fb.colors ? fb.colors.alpha(fb.colors.surfaceText, 0.4) : "#777"
        }
      }
      Text {
        id: clearQ
        visible: search.text !== ""
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0156}"
        font.family: fb.colors ? fb.colors.iconFont : "Symbols Nerd Font"
        font.pixelSize: 13
        color: fb.colors ? fb.colors.alpha(fb.colors.surfaceText, 0.6) : "#aaa"
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { search.text = ""; if (fb.service) fb.service.nameQuery = "" } }
      }
    }

    // type
    Row {
      anchors.verticalCenter: parent.verticalCenter
      spacing: 4
      Repeater {
        model: fb._types
        Chip {
          required property var modelData
          colors: fb.colors
          implicitHeight: 28
          text: modelData.t
          checked: fb.service ? fb.service.selectedTypeFilter === modelData.v : false
          onClicked: if (fb.service) fb.service.selectedTypeFilter = modelData.v
        }
      }
    }

    // colour: 12 hues + mono; tap again to clear
    Row {
      anchors.verticalCenter: parent.verticalCenter
      spacing: 5
      Repeater {
        model: 13
        Rectangle {
          id: dot
          required property int index
          readonly property int value: index < 12 ? index : 99
          readonly property bool sel: fb.service ? fb.service.selectedColorFilter === value : false
          anchors.verticalCenter: parent.verticalCenter
          width: 18; height: 18; radius: 9
          color: index < 12 ? Qt.hsla(index / 12, 0.6, 0.55, 1) : "#8a8a8a"
          border.width: sel ? 2 : 1
          border.color: sel ? (fb.colors ? fb.colors.surfaceText : "white") : "#30000000"
          opacity: !fb.service || fb.service.selectedColorFilter === -1 || sel ? 1 : 0.45
          scale: sel ? 1.18 : (dotHover.hovered ? 1.1 : 1)
          Behavior on scale { NumberAnimation { duration: 120 } }
          Behavior on opacity { NumberAnimation { duration: 120 } }
          HoverHandler { id: dotHover; cursorShape: Qt.PointingHandCursor }
          TapHandler { onTapped: if (fb.service) fb.service.selectedColorFilter = dot.sel ? -1 : dot.value }
        }
      }
    }

    Chip {
      anchors.verticalCenter: parent.verticalCenter
      colors: fb.colors
      implicitHeight: 28
      icon: "\u{f02d1}"
      checked: fb.service ? fb.service.favouriteFilterActive : false
      onClicked: if (fb.service) fb.service.favouriteFilterActive = !fb.service.favouriteFilterActive
    }

    SortMenu {
      id: sortMenu
      anchors.verticalCenter: parent.verticalCenter
      colors: fb.colors
      service: fb.service
    }

    Chip {
      anchors.verticalCenter: parent.verticalCenter
      visible: fb._active
      colors: fb.colors
      implicitHeight: 28
      icon: "\u{f0156}"
      text: "Reset"
      onClicked: fb._reset()
    }
  }
}
