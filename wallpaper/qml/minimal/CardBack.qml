pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "../services"

// Back of a turned-over card (see CardFlip): the wallpaper blurred and dimmed, its details,
// tags and actions. Hex cards keep everything inside the hexagon's middle band,
// slanted ones inside the parallelogram.
Item {
  id: cb

  property var flip                 // the CardFlip (item, tags, favourite, info, actions)
  property var colors
  readonly property bool hex: flip && flip.shape === "hex"
  readonly property var it: flip ? flip.item : null

  property bool editing: false
  property bool confirmDelete: false
  property bool confirmUpscale: false
  property bool confirmWiden: false
  property string hoverLabel: ""

  function reset() { tagInput.focus = false; editing = false; confirmDelete = false; confirmUpscale = false; confirmWiden = false; widenNote = null; hoverLabel = ""; tagInput.text = "" }

  // upscale (pictures): the first click asks the script what it would do, the second does it
  readonly property var _up: flip ? flip.upscaler : null
  readonly property bool canUpscale: !!_up && !!it && it.type === "static"
  readonly property bool upscaling: canUpscale && _up.busy[it.path] === true
  readonly property var upNote: canUpscale ? (_up.notes[it.path] || null) : null
  // widen (yoake: Config.yoakeWiden names its command): a portrait picture shown as it is on portrait screens
  // and widened (FLUX Outpainting, which costs) on landscape ones. The first click asks the command what it
  // would do and cost, the second starts it in the background; the command notifies if it fails.
  readonly property var _meta: flip ? flip._meta : null
  readonly property bool canWiden: Config.yoakeWiden !== "" && !!it && it.type === "static" && !widened
    && !(_meta && _meta.width > 0 && _meta.width >= _meta.height)
  property var widenNote: null
  // a widened picture (`CMD pair PATH` prints its original): the Expanded tag and Show original
  property bool widened: false
  onItChanged: {
    widened = false
    if (Config.yoakeWiden === "" || !it || it.type !== "static") return
    pairCheck.forPath = it.path
    pairCheck.command = [Config.yoakeWiden, "pair", it.path]
    pairCheck.running = true
  }
  Process {
    id: pairCheck
    property string forPath: ""
    stdout: StdioCollector { id: pairOut }
    onExited: function(code) { if (cb.it && cb.it.path === forPath) cb.widened = code === 0 && pairOut.text.trim() !== "" }
  }
  function showOriginal() {
    Quickshell.execDetached([Config.yoakeWiden, "original", it.path])
    flip.action("toast", { text: "Showing the original of " + it.name + " on every screen" })
    flip.action("dismiss", it)        // closes the card
  }
  Process {
    id: widenCheck
    property string forPath: ""
    stdout: StdioCollector { id: widenOut }
    stderr: StdioCollector { id: widenErr }
    onExited: function(code) {
      if (!cb.it || cb.it.path !== forPath) return
      cb.widenNote = code === 0 ? { ok: true, text: widenOut.text.trim() }
        : { ok: false, text: widenErr.text.trim() || "Can't widen this picture" }
    }
  }
  function widen() {
    if (!confirmWiden) {
      confirmWiden = true; confirmUpscale = false; confirmDelete = false; widenNote = null
      widenCheck.forPath = it.path
      widenCheck.command = [Config.yoakeWiden, "widen", "--check", it.path]
      widenCheck.running = true
      return
    }
    if (!widenNote || !widenNote.ok) return
    Quickshell.execDetached([Config.yoakeWiden, "widen", it.path])
    flip.action("toast", { text: "Widening " + it.name + "… the bar shows its progress (about 30 s)" })
    flip.action("dismiss", it)        // closes the card; the picker isn't needed while it runs
  }
  readonly property bool customSort: !!flip && !!flip.service && flip.service.sortMode === "custom"
  readonly property string statusText: confirmDelete ? "Click again to delete permanently"
    : upscaling ? "Upscaling…"
    : confirmUpscale ? (!upNote ? "Checking…" : upNote.ok ? "Click again to upscale  " + upNote.text : upNote.text)
    : confirmWiden ? (!widenNote ? "Checking…" : widenNote.ok ? "Click again to widen  " + widenNote.text : widenNote.text)
    : hoverLabel
  readonly property color statusColor: confirmDelete || (confirmUpscale && upNote && !upNote.ok)
      || (confirmWiden && widenNote && !widenNote.ok) ? danger
    : confirmUpscale || upscaling || confirmWiden ? accent : dimText

  readonly property color textCol: colors ? colors.surfaceText : "#e4e4e6"
  readonly property color dimText: colors ? colors.alpha(colors.surfaceText, 0.66) : "#a8a8ab"
  readonly property color accent: colors ? colors.primary : "#d4d4d6"
  readonly property color danger: colors && colors.error !== undefined ? colors.error : "#ff6a5d"
  readonly property string font: colors ? colors.font : "sans-serif"
  readonly property string iconFont: colors ? colors.iconFont : "Symbols Nerd Font"

  // ── dimmed, blurred wallpaper ──
  Rectangle { anchors.fill: parent; color: cb.colors ? cb.colors.surface : "#131315" }
  Image {
    id: bgImg
    anchors.fill: parent
    source: cb.it && cb.it.thumb ? ImageService.fileUrl(cb.it.thumb) : ""
    fillMode: Image.PreserveAspectCrop
    sourceSize.width: 480
    sourceSize.height: 270
    visible: false
  }
  MultiEffect {
    anchors.fill: parent
    visible: cb.flip && cb.flip.fx
    source: bgImg
    blurEnabled: true
    blur: 1.0
    blurMax: 40
    saturation: -0.15
  }
  Rectangle {
    anchors.fill: parent
    color: cb.colors ? cb.colors.surface : "#131315"
    opacity: cb.flip && cb.flip.fx ? 0.62 : 0.9
  }
  CardOutline { anchors.fill: parent; flip: cb.flip; colors: cb.colors }

  // ── content ──
  Item {
    id: area
    // slant: inset by the lean on both sides so the slanted edges miss the content
    readonly property real lean: cb.flip ? cb.flip.lean : 0
    x: cb.hex ? cb.width * 0.13 : 28 + lean
    y: cb.hex ? cb.height * 0.2 : 24
    width: cb.hex ? cb.width * 0.74 : cb.width - 56 - 2 * lean
    height: cb.hex ? cb.height * 0.6 : cb.height - 48

    // title + favourite
    Item {
      id: header
      width: parent.width
      height: Math.max(titleText.implicitHeight, 36)
      Text {
        id: titleText
        anchors.left: parent.left
        anchors.right: favBtn.left; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: cb.flip ? cb.flip.title : ""
        font.family: cb.font
        font.pixelSize: cb.hex ? 17 : 19
        font.weight: Font.DemiBold
        color: cb.textCol
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
      }
      IconButton {
        id: favBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        icon: cb.flip && cb.flip.favourite ? "\u{f02d1}" : "\u{f02d5}"
        tint: cb.flip && cb.flip.favourite ? cb.danger : cb.textCol
        label: cb.flip && cb.flip.favourite ? "Remove from favourites" : "Add to favourites"
        onClicked: cb.flip.service.toggleFavourite(cb.it.name, cb.it.weId)
      }
    }

    Column {
      id: info
      anchors.top: header.bottom; anchors.topMargin: 6
      width: parent.width
      spacing: 3
      Text {
        width: parent.width
        text: cb.flip ? cb.flip.infoLine : ""
        font.family: cb.font; font.pixelSize: 12
        color: cb.dimText
        elide: Text.ElideRight
      }
      Row {
        visible: cb.widened
        spacing: 6
        Rectangle {
          width: expandedText.implicitWidth + 12; height: 16; radius: 8
          color: Qt.alpha(cb.accent, 0.2)
          border.width: 1; border.color: Qt.alpha(cb.accent, 0.5)
          Text {
            id: expandedText
            anchors.centerIn: parent
            text: "Expanded"
            font.family: cb.font; font.pixelSize: 10; font.weight: Font.Medium
            color: cb.accent
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: "widened by FLUX; portrait screens show the original"
          font.family: cb.font; font.pixelSize: 11
          color: cb.dimText
        }
      }
      Text {
        width: parent.width
        text: cb.flip ? cb.flip.historyLine : ""
        font.family: cb.font; font.pixelSize: 12
        color: cb.dimText
        elide: Text.ElideRight
      }
    }

    // tags
    Item {
      id: tagsHead
      anchors.top: info.bottom; anchors.topMargin: cb.hex ? 12 : 18
      width: parent.width
      height: 18
      Text {
        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
        text: "TAGS"
        font.family: cb.font; font.pixelSize: 10; font.letterSpacing: 1.6; font.weight: Font.DemiBold
        color: cb.dimText
      }
      Text {
        id: retagLink
        visible: Config.ollamaEnabled
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
        text: cb.flip && cb.flip.retagging ? "tagging…" : "\u{f0674}  re-tag"
        font.family: cb.font; font.pixelSize: 11
        color: retagHover.hovered ? cb.accent : cb.dimText
        HoverHandler { id: retagHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: cb.flip.retag() }
      }
    }

    Flickable {
      id: tagScroll
      anchors.top: tagsHead.bottom; anchors.topMargin: 8
      anchors.bottom: actions.top; anchors.bottomMargin: 10
      width: parent.width
      contentHeight: tagFlow.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height

      Flow {
        id: tagFlow
        width: tagScroll.width
        spacing: 6
        Repeater {
          model: cb.flip ? cb.flip.tags : []
          Rectangle {
            id: chip
            required property string modelData
            height: 26
            width: chipText.implicitWidth + 20 + (chipHover.hovered ? 18 : 0)
            Behavior on width { NumberAnimation { duration: 120 } }
            radius: 13
            color: cb.colors ? cb.colors.alpha(cb.colors.surfaceText, chipHover.hovered ? 0.18 : 0.1) : "#30ffffff"
            Text {
              id: chipText
              x: 10
              anchors.verticalCenter: parent.verticalCenter
              text: chip.modelData
              font.family: cb.font; font.pixelSize: 12
              color: cb.textCol
            }
            Text {
              visible: chipHover.hovered
              anchors.right: parent.right; anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              text: "\u{f0156}"
              font.family: cb.iconFont; font.pixelSize: 12
              color: xHover.hovered ? cb.danger : cb.dimText
              HoverHandler { id: xHover }
              TapHandler { onTapped: cb.flip.removeTag(chip.modelData) }
            }
            HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
            // click the tag itself: search for it
            TapHandler {
              onTapped: function(ev) {
                if (ev.position.x < chipText.x + chipText.width + 6) cb.flip.tagSearch(chip.modelData)
              }
            }
          }
        }

        // + add tag (turns into a text field)
        Rectangle {
          id: addChip
          height: 26
          width: cb.editing ? Math.max(120, tagInput.contentWidth + 34) : addLabel.implicitWidth + 20
          radius: 13
          color: "transparent"
          border.width: 1
          border.color: cb.colors ? cb.colors.alpha(cb.editing ? cb.colors.primary : cb.colors.surfaceText, cb.editing ? 0.8 : 0.28) : "#50ffffff"
          Text {
            id: addLabel
            visible: !cb.editing
            anchors.centerIn: parent
            text: "\u{f0415}  tag"
            font.family: cb.font; font.pixelSize: 12
            color: addHover.hovered ? cb.accent : cb.dimText
          }
          HoverHandler { id: addHover; cursorShape: cb.editing ? Qt.IBeamCursor : Qt.PointingHandCursor }
          TapHandler {
            enabled: !cb.editing
            onTapped: { cb.editing = true; tagInput.forceActiveFocus() }
          }
          TextInput {
            id: tagInput
            visible: cb.editing
            anchors.left: parent.left; anchors.leftMargin: 12
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            font.family: cb.font; font.pixelSize: 12
            color: cb.textCol
            selectionColor: cb.colors ? cb.colors.alpha(cb.colors.primary, 0.4) : "#555"
            clip: true
            Text {
              visible: !tagInput.text
              anchors.verticalCenter: parent.verticalCenter
              text: "new tag, ↵"
              font: tagInput.font
              color: cb.dimText
            }
            // Enter adds and keeps the field open for the next one; Esc stops
            Keys.onReturnPressed: function(e) { cb._commit(); e.accepted = true }
            Keys.onEnterPressed: function(e) { cb._commit(); e.accepted = true }
            Keys.onEscapePressed: function(e) {
              if (text !== "") text = ""
              else cb._stopEditing()
              e.accepted = true
            }
            onActiveFocusChanged: if (!activeFocus && text === "") cb.editing = false
          }
        }
      }
    }

    // actions
    Item {
      id: actions
      anchors.bottom: parent.bottom
      width: parent.width
      height: 40

      Text {
        anchors.left: parent.left
        anchors.right: actionRow.left; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: !cb.hex
        text: cb.statusText
        font.family: cb.font; font.pixelSize: 12
        color: cb.statusColor
        elide: Text.ElideRight
      }

      Row {
        id: actionRow
        anchors.right: cb.hex ? undefined : parent.right
        anchors.horizontalCenter: cb.hex ? parent.horizontalCenter : undefined
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        IconButton {
          icon: "\u{f012c}"; label: "Apply"; filled: true
          onClicked: cb.flip.action("apply", cb.it)
        }
        IconButton {
          icon: "\u{f0379}"; label: "Apply to monitors…"
          onClicked: cb.flip.action("monitors", cb.it)
        }
        IconButton {
          visible: cb.it && cb.it.type === "static"
          icon: "\u{f0a0e}"; label: "Effects…"
          onClicked: cb.flip.action("effects", cb.it)
        }
        IconButton {
          visible: cb.canUpscale
          icon: "\u{f0a68}"; label: cb.upscaling ? "Upscaling…" : "Upscale (Upscayl, in place)…"
          filled: cb.confirmUpscale && !!cb.upNote && cb.upNote.ok
          onClicked: {
            if (cb.upscaling) return
            if (!cb.confirmUpscale) { cb.confirmUpscale = true; cb.confirmDelete = false; cb.confirmWiden = false; cb.flip.action("upscale-check", cb.it); return }
            if (cb.upNote && cb.upNote.ok) cb.flip.action("upscale", cb.it)
          }
        }
        IconButton {
          visible: cb.widened
          icon: "\u{f02e9}"; label: "Show original (portrait) on every screen"
          onClicked: cb.showOriginal()
        }
        IconButton {
          visible: cb.canWiden
          icon: "\u{f084e}"; label: "Widen for landscape screens (FLUX)…"
          filled: cb.confirmWiden && !!cb.widenNote && cb.widenNote.ok
          onClicked: cb.widen()
        }
        IconButton {
          visible: cb.customSort
          icon: "\u{f0600}"; label: "Move to the front"
          onClicked: cb.flip.action("front", cb.it)
        }
        IconButton {
          visible: cb.customSort
          icon: "\u{f0601}"; label: "Move to the back"
          onClicked: cb.flip.action("back", cb.it)
        }
        IconButton {
          visible: cb.it && !!cb.it.weId
          icon: "\u{f04d3}"; label: "Open Steam page"
          onClicked: cb.flip.action("steam", cb.it)
        }
        IconButton {
          icon: "\u{f0770}"; label: "Open folder"
          onClicked: cb.flip.action("folder", cb.it)
        }
        IconButton {
          icon: "\u{f0a7a}"; label: "Delete permanently…"; tint: cb.danger
          armed: cb.confirmDelete
          onClicked: {
            if (!cb.confirmDelete) { cb.confirmDelete = true; cb.confirmUpscale = false; cb.confirmWiden = false; return }
            cb.flip.action("delete", cb.it)
          }
        }
      }
    }

    // hex: the hover label sits under the buttons, centred
    Text {
      visible: cb.hex
      anchors.top: actions.bottom; anchors.topMargin: 2
      anchors.horizontalCenter: parent.horizontalCenter
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: cb.statusText
      font.family: cb.font; font.pixelSize: 11
      color: cb.statusColor
      elide: Text.ElideRight
    }
  }

  function _commit() {
    if (tagInput.text.trim() !== "") flip.addTags(tagInput.text)
    tagInput.text = ""
  }
  function _stopEditing() {
    // drop focus first: the scene is a FocusScope and would hand focus straight back to
    // the input it remembers, so Esc would never reach it again
    tagInput.focus = false
    editing = false
    tagInput.text = ""
    flip.action("focus", null)
  }

  component IconButton: Rectangle {
    id: btn
    property string icon
    property string label
    property bool filled: false
    property bool armed: false
    property color tint: cb.textCol
    signal clicked()
    width: 38; height: 38; radius: 19
    color: btn.filled ? (btnHover.hovered ? Qt.lighter(cb.accent, 1.12) : cb.accent)
      : btn.armed ? (cb.colors ? cb.colors.alpha(cb.danger, 0.28) : "#60ff6a5d")
      : (cb.colors ? cb.colors.alpha(cb.colors.surfaceText, btnHover.hovered ? 0.18 : 0.08) : "#20ffffff")
    Behavior on color { ColorAnimation { duration: 120 } }
    Text {
      anchors.centerIn: parent
      text: btn.icon
      font.family: cb.iconFont
      font.pixelSize: 17
      color: btn.filled ? (cb.colors ? cb.colors.primaryText : "#141414") : btn.tint
    }
    HoverHandler {
      id: btnHover
      cursorShape: Qt.PointingHandCursor
      onHoveredChanged: {
        if (hovered) cb.hoverLabel = btn.label
        else if (cb.hoverLabel === btn.label) cb.hoverLabel = ""
      }
    }
    TapHandler { onTapped: btn.clicked() }
  }
}
