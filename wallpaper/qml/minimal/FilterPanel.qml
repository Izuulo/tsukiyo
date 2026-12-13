pragma ComponentBehavior: Bound
import QtQuick

// Body of the "Filter" side panel: search, type, sort, colour, favourites, folders.
// Drives WallpaperSelectorService properties directly.
Flickable {
  id: fp

  property var colors
  property var service
  readonly property bool searchFocused: search.activeFocus
  signal escapePressed()
  signal navKey(string key)
  signal applyRequested(bool pickMonitors)

  function focusSearch() { search.forceActiveFocus() }

  contentHeight: col.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds

  readonly property var _types: [
    { v: "", t: "All" }, { v: "static", t: "Pictures" }, { v: "video", t: "Videos" }, { v: "we", t: "Engine" }
  ]
  readonly property var _sorts: [
    { v: "date", t: "Newest", i: "\u{f00f0}" },
    { v: "color", t: "Colour", i: "\u{f03d8}" },
    { v: "pop", t: "Pop", i: "\u{f0238}" },
    { v: "richness", t: "Colourful", i: "\u{f0b74}" },
    { v: "minimalist", t: "Minimal", i: "\u{f0764}" },
    { v: "applied", t: "Most used", i: "\u{f04c5}" }
  ]
  readonly property var _folders: {
    var f = service ? (service.availableFolders || []) : []
    if (f.length === 0) return []
    var out = [{ v: "", t: "Main" }, { v: "*", t: "All folders" }]
    for (var i = 0; i < f.length; i++) out.push({ v: f[i], t: f[i] })
    return out
  }

  Column {
    id: col
    width: fp.width
    spacing: 10

    // search
    Rectangle {
      width: parent.width
      height: 38
      radius: 12
      color: fp.colors ? fp.colors.alpha(fp.colors.surfaceText, 0.05) : "#10ffffff"
      border.width: 1
      border.color: !fp.colors ? "#555" : search.activeFocus ? fp.colors.alpha(fp.colors.primary, 0.7)
        : fp.colors.alpha(fp.colors.outline, 0.3)
      Text {
        id: searchIcon
        anchors.left: parent.left; anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0349}"
        font.family: fp.colors ? fp.colors.iconFont : "Symbols Nerd Font"
        font.pixelSize: 15
        color: fp.colors ? fp.colors.alpha(fp.colors.surfaceText, 0.6) : "#aaa"
      }
      TextInput {
        id: search
        anchors.left: searchIcon.right; anchors.leftMargin: 10
        anchors.right: clearQ.left; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        font.family: fp.colors ? fp.colors.font : "monospace"
        font.pixelSize: 13
        color: fp.colors ? fp.colors.surfaceText : "#ddd"
        selectionColor: fp.colors ? fp.colors.alpha(fp.colors.primary, 0.4) : "#555"
        text: fp.service ? fp.service.nameQuery : ""
        onTextEdited: if (fp.service) fp.service.nameQuery = text
        // Esc clears the search; on an empty field it falls through to the
        // scene, which closes this panel
        Keys.onEscapePressed: function(e) {
          if (text !== "") { text = ""; if (fp.service) fp.service.nameQuery = ""; e.accepted = true }
          else { fp.escapePressed(); e.accepted = false }
        }
        // Browsing while typing: arrows and page keys move the selection in the view and the
        // field keeps the keyboard, so you can type, look, refine. shift + ←/→ still moves
        // the text cursor. ↵ applies the selected wallpaper, Tab hands the keyboard back.
        Keys.onPressed: function(e) {
          const shift = e.modifiers & Qt.ShiftModifier
          const k = e.key === Qt.Key_Up ? "up" : e.key === Qt.Key_Down ? "down"
            : e.key === Qt.Key_PageUp ? "pageup" : e.key === Qt.Key_PageDown ? "pagedown"
            : (e.key === Qt.Key_Left && !shift) ? "left" : (e.key === Qt.Key_Right && !shift) ? "right" : ""
          if (k !== "") { fp.navKey(k); e.accepted = true; return }
          if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            fp.applyRequested(!!(e.modifiers & Qt.ControlModifier)); e.accepted = true; return
          }
          if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) { fp.escapePressed(); e.accepted = true; return }
        }
        Text {
          visible: !search.text && !search.activeFocus
          anchors.verticalCenter: parent.verticalCenter
          text: "Search names and tags"
          font: search.font
          color: fp.colors ? fp.colors.alpha(fp.colors.surfaceText, 0.4) : "#777"
        }
      }
      Text {
        id: clearQ
        visible: search.text !== ""
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{f0156}"
        font.family: fp.colors ? fp.colors.iconFont : "Symbols Nerd Font"
        font.pixelSize: 14
        color: fp.colors ? fp.colors.alpha(fp.colors.surfaceText, 0.6) : "#aaa"
        TapHandler { onTapped: { search.text = ""; if (fp.service) fp.service.nameQuery = "" } }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: fp.colors; text: "Type" }
    Flow {
      width: parent.width; spacing: 6
      Repeater {
        model: fp._types
        Chip {
          required property var modelData
          colors: fp.colors
          text: modelData.t
          checked: fp.service ? fp.service.selectedTypeFilter === modelData.v : false
          onClicked: if (fp.service) fp.service.selectedTypeFilter = modelData.v
        }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: fp.colors; text: "Sort" }
    Flow {
      width: parent.width; spacing: 6
      Repeater {
        model: fp._sorts
        Chip {
          required property var modelData
          colors: fp.colors
          icon: modelData.i
          text: modelData.t
          checked: fp.service ? fp.service.sortMode === modelData.v : false
          onClicked: {
            if (!fp.service || fp.service.sortMode === modelData.v) return
            fp.service.sortMode = modelData.v
            fp.service.updateFilteredModel()
          }
        }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: fp.colors; text: "Colour" }
    Flow {
      width: parent.width; spacing: 7
      Repeater {
        model: 13
        Rectangle {
          required property int index
          readonly property int value: index < 12 ? index : 99
          readonly property bool sel: fp.service ? fp.service.selectedColorFilter === value : false
          width: 26; height: 26; radius: 13
          color: index === 12 ? Qt.hsla(0, 0, 0.55, 1) : Qt.hsla(index / 12.0, 0.6, 0.55, 1)
          border.width: sel ? 2 : 0
          border.color: fp.colors ? fp.colors.surfaceText : "white"
          scale: sel ? 1.12 : (swHover.hovered ? 1.06 : 1)
          Behavior on scale { NumberAnimation { duration: 120 } }
          HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
          TapHandler {
            onTapped: if (fp.service) fp.service.selectedColorFilter = parent.sel ? -1 : parent.value
          }
        }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: fp.colors; text: "Show" }
    Flow {
      width: parent.width; spacing: 6
      Chip {
        colors: fp.colors
        icon: "\u{f02d1}"
        text: "Favourites"
        checked: fp.service ? fp.service.favouriteFilterActive : false
        onClicked: if (fp.service) fp.service.favouriteFilterActive = !fp.service.favouriteFilterActive
      }
    }

    Item { width: 1; height: 2; visible: fp._folders.length > 0 }
    SectionLabel { colors: fp.colors; text: "Folder"; visible: fp._folders.length > 0 }
    Flow {
      width: parent.width; spacing: 6
      visible: fp._folders.length > 0
      Repeater {
        model: fp._folders
        Chip {
          required property var modelData
          colors: fp.colors
          text: modelData.t
          checked: fp.service ? fp.service.selectedFolder === modelData.v : false
          onClicked: if (fp.service) fp.service.selectedFolder = modelData.v
        }
      }
    }

    Item { width: 1; height: 6 }
    Text {
      text: "Reset filters"
      font.family: fp.colors ? fp.colors.font : "monospace"
      font.pixelSize: 12
      font.underline: resetHover.hovered
      color: fp.colors ? fp.colors.alpha(fp.colors.primary, 0.9) : "#f2f2f2"
      HoverHandler { id: resetHover; cursorShape: Qt.PointingHandCursor }
      TapHandler {
        onTapped: {
          var s = fp.service
          if (!s) return
          search.text = ""
          s.nameQuery = ""
          s.selectedTypeFilter = ""
          s.selectedColorFilter = -1
          s.favouriteFilterActive = false
          if (s.selectedTags.length > 0) { s.selectedTags = []; s.updateFilteredModel() }
        }
      }
    }
  }
}
