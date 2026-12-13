pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "MinimalLogic.js" as L

// Body of the minimal "Settings" side panel. Writes minimalUi.* keys via Config.saveKey.
Flickable {
  id: sb

  property var colors
  property var cfg                      // Config.minimalUi (normalized)
  signal advancedRequested()

  contentHeight: col.implicitHeight
  clip: true
  boundsBehavior: Flickable.StopAtBounds

  readonly property var _railToggles: [
    { k: "filter", t: "Filter & search", i: "\u{f0349}" },
    { k: "wallhaven", t: "Wallhaven", i: "\u{f01da}" },
    { k: "steam", t: "Steam Workshop", i: "\u{f04d3}" },
    { k: "random", t: "Random", i: "\u{f049d}" },
    { k: "lightDark", t: "Light / dark", i: "\u{f0594}" },
    { k: "effects", t: "Effects", i: "\u{f0a0e}" },
    { k: "audio", t: "Audio", i: "\u{f057e}" }
  ]

  function _set(key, v) { Config.saveKey("minimalUi." + key, v) }

  Column {
    id: col
    width: sb.width
    spacing: 10

    SectionLabel { colors: sb.colors; text: "View" }
    Flow {
      width: parent.width; spacing: 6
      Repeater {
        model: L.VIEWS
        Chip {
          required property string modelData
          colors: sb.colors
          text: L.VIEW_LABELS[modelData]
          checked: (sb.cfg ? sb.cfg.view : "grid") === modelData
          onClicked: sb._set("view", modelData)
        }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: sb.colors; text: "Search bar" }
    Flow {
      width: parent.width; spacing: 6
      Chip {
        colors: sb.colors
        text: "Auto-hide at the bottom"
        checked: !sb.cfg || sb.cfg.dockAutoHide !== false
        onClicked: sb._set("dockAutoHide", !checked)
      }
      Chip {
        colors: sb.colors
        text: "Ripple from the card on apply"
        checked: !sb.cfg || sb.cfg.rippleApply !== false
        onClicked: sb._set("rippleApply", !checked)
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: sb.colors; text: "Rail buttons" }
    Flow {
      width: parent.width; spacing: 6
      Repeater {
        model: sb._railToggles
        Chip {
          required property var modelData
          colors: sb.colors
          icon: modelData.i
          text: modelData.t
          checked: sb.cfg && sb.cfg.rail ? sb.cfg.rail[modelData.k] : true
          onClicked: sb._set("rail." + modelData.k, !checked)
        }
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: sb.colors; text: "Rail side" }
    Flow {
      width: parent.width; spacing: 6
      Chip { colors: sb.colors; text: "Left"; checked: !sb.cfg || sb.cfg.rail.side !== "right"; onClicked: sb._set("rail.side", "left") }
      Chip { colors: sb.colors; text: "Right"; checked: !!sb.cfg && sb.cfg.rail.side === "right"; onClicked: sb._set("rail.side", "right") }
      Chip {
        colors: sb.colors
        text: "Auto-hide"
        checked: !!sb.cfg && sb.cfg.rail.autoHide
        onClicked: sb._set("rail.autoHide", !checked)
      }
    }

    Item { width: 1; height: 2 }
    SectionLabel { colors: sb.colors; text: "Behaviour" }
    Flow {
      width: parent.width; spacing: 6
      Chip {
        colors: sb.colors
        text: "Preview on hover"
        checked: sb.cfg ? sb.cfg.previewOnSelect : true
        onClicked: sb._set("previewOnSelect", !checked)
      }
      Chip {
        colors: sb.colors
        text: "Hide windows"
        checked: sb.cfg ? sb.cfg.hideWindows : true
        onClicked: sb._set("hideWindows", !checked)
      }
      Chip {
        colors: sb.colors
        text: "Wait for transition"
        visible: !sb.cfg || sb.cfg.hideWindows
        checked: sb.cfg ? sb.cfg.waitForTransition : false
        onClicked: sb._set("waitForTransition", !checked)
      }
    }

    Item { width: 1; height: 2; visible: gridCols.visible }
    SectionLabel { colors: sb.colors; text: "Grid columns"; visible: gridCols.visible }
    Row {
      id: gridCols
      visible: !sb.cfg || sb.cfg.view === "grid"
      spacing: 6
      Chip {
        colors: sb.colors; icon: "\u{f0374}"
        onClicked: if (sb.cfg) sb._set("grid.columns", Math.max(2, sb.cfg.grid.columns - 1))
      }
      Text {
        width: 34
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: sb.cfg ? sb.cfg.grid.columns : 5
        font.family: sb.colors ? sb.colors.font : "monospace"
        font.pixelSize: 14
        color: sb.colors ? sb.colors.surfaceText : "#ddd"
      }
      Chip {
        colors: sb.colors; icon: "\u{f0415}"
        onClicked: if (sb.cfg) sb._set("grid.columns", Math.min(10, sb.cfg.grid.columns + 1))
      }
    }

    Item { width: 1; height: 8 }
    Chip {
      colors: sb.colors
      icon: "\u{f0493}"
      text: "All settings…"
      onClicked: sb.advancedRequested()
    }
    Chip {
      colors: sb.colors
      icon: "\u{f0e4e}"
      text: "Switch to classic picker"
      onClicked: Config.saveKey("selectorUi", "classic")
    }
    Text {
      width: parent.width
      wrapMode: Text.WordWrap
      text: "The classic picker takes effect the next time you open it. Set \"selectorUi\": \"minimal\" in config.json to come back."
      font.family: sb.colors ? sb.colors.font : "monospace"
      font.pixelSize: 11
      lineHeight: 1.2
      color: sb.colors ? sb.colors.alpha(sb.colors.surfaceText, 0.5) : "#888"
    }
  }
}
