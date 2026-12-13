pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "MinimalLogic.js" as L

// The view switcher (sheet "views"; v, or the rail's Views button).
//
//   ┌ list of views ┐ ┌ big live preview of the focused view ─────────────┐
//   │ Strip         │ │  (the real view over ~40 of your wallpapers,       │
//   │  ▸ Coverflow  │ │   stepping through them on its own)                │
//   │    Filmstrip  │ ├ name · description ────────────────────────────────┤
//   │ Cards …       │ │ options (sliders / choices / toggles)              │
//   └───────────────┘ │ presets                                            │
//                     └────────────────────────────────────────────────────┘
//
// Keyboard first. Three places the keyboard can be (`zone`), Tab / shift Tab move between them:
//   list     ↑↓ (jk) move · PgUp/PgDn group · Home/End · ↵ use the view · → options · 1–9 group
//   options  ↑↓ row · ←→ change the value (applies live to the preview) · ↵ use the view
//   presets  ←→ move · ↵ apply · Del removes your own preset
// s saves the focused view's options as a preset; Esc steps back to the list, then closes.
// Changing options here saves them for that view, even if you don't switch to it.
Item {
  id: vs

  property var colors
  property var scene                       // MinimalScene: model, service, cfg, currentPath ...
  readonly property var cfg: scene ? scene.cfg : null
  readonly property string current: cfg ? cfg.view : "grid"
  signal picked(string id)                 // a view (or "caelestia")
  signal closeRequested()

  implicitWidth: Math.min(1260, scene ? scene.width - 160 : 1260)
  implicitHeight: Math.min(780, scene ? scene.height - 160 : 780)

  // list order: grouped like the registry's groups
  readonly property var entries: {
    const out = []
    for (let g = 0; g < L.VIEW_GROUPS.length; g++)
      for (let i = 0; i < L.VIEW_REGISTRY.length; i++)
        if (L.VIEW_REGISTRY[i].group === L.VIEW_GROUPS[g]) out.push(L.VIEW_REGISTRY[i])
    return out
  }
  property int focusIdx: Math.max(0, entries.findIndex(function(e) { return e.id === vs.current }))
  readonly property var focused: entries[focusIdx] || null
  readonly property var params: focused && focused.params ? focused.params : []
  readonly property var focusedOptions: focused ? L.viewOptions(focused.id, ((cfg && cfg.viewOptions) || {})[focused.id]) : ({})

  // "list" | "options" | "presets"
  property string zone: "list"
  property int optIdx: 0
  property int presetIdx: 0

  // presets: built-in, then the user's own, then "save"
  readonly property var presetList: {
    const out = []
    for (let i = 0; i < L.PRESETS.length; i++) out.push({ kind: "builtin", p: L.PRESETS[i] })
    const mine = cfg ? (cfg.presets || []) : []
    for (let j = 0; j < mine.length; j++) out.push({ kind: "mine", p: mine[j], at: j })
    out.push({ kind: "save" })
    return out
  }

  function _save(key, v) { Config.saveKey("minimalUi." + key, v) }
  function setOption(id, key, v) {
    const all = JSON.parse(JSON.stringify(cfg.viewOptions || {}))
    const mine = all[id] || {}
    mine[key] = v
    all[id] = mine
    _save("viewOptions", all)
  }
  function applyPreset(p) {
    const all = JSON.parse(JSON.stringify(cfg.viewOptions || {}))
    all[p.view] = JSON.parse(JSON.stringify(p.options || {}))
    _save("viewOptions", all)
    picked(p.view)
  }
  function savePreset() {
    if (!focused || focused.external) return
    const id = focused.id
    const list = (cfg.presets || []).slice()
    const label = L.VIEW_LABELS[id] + " " + (list.filter(function(p) { return p.view === id }).length + 1)
    list.push({ label: label, view: id, options: L.viewOptions(id, (cfg.viewOptions || {})[id]) })
    _save("presets", list)
    if (scene) scene.toast("Saved preset " + label)
  }
  function deletePreset(at) {
    const list = (cfg.presets || []).slice()
    const gone = list[at]
    list.splice(at, 1)
    _save("presets", list)
    if (scene && gone) scene.toast("Removed preset " + gone.label)
  }
  function usePreset(i) {
    const e = presetList[i]
    if (!e) return
    if (e.kind === "save") savePreset()
    else applyPreset(e.p)
  }

  // one step of a param: number ±step, choice prev/next, bool toggles
  function stepParam(p, dir) {
    if (!focused) return
    const cur = focusedOptions[p.key]
    if (p.type === "number") {
      const st = p.step || 1
      const v = Math.max(p.from, Math.min(p.to, Math.round((cur + dir * st) / st) * st))
      setOption(focused.id, p.key, Number(v.toFixed(4)))
    } else if (p.type === "choice") {
      const n = p.choices.length
      let i = p.choices.findIndex(function(c) { return c[0] === cur })
      i = Math.max(0, Math.min(n - 1, i + dir))
      setOption(focused.id, p.key, p.choices[i][0])
    } else if (p.type === "bool") {
      setOption(focused.id, p.key, !cur)
    }
  }

  function moveList(n) {
    focusIdx = Math.max(0, Math.min(entries.length - 1, n))
    optIdx = 0
  }
  // first entry of the group `step` groups away
  function jumpGroup(step) {
    const g = L.VIEW_GROUPS.indexOf(entries[focusIdx].group) + step
    if (g < 0) { moveList(0); return }
    if (g >= L.VIEW_GROUPS.length) { moveList(entries.length - 1); return }
    moveList(entries.findIndex(function(e) { return e.group === L.VIEW_GROUPS[g] }))
  }
  function nextZone(dir) {
    const zones = ["list"]
    if (params.length > 0) zones.push("options")
    zones.push("presets")
    const i = Math.max(0, zones.indexOf(zone))
    zone = zones[(i + dir + zones.length) % zones.length]
    if (zone === "presets") {
      // land on the first preset of the focused view, if it has one
      const p = presetList.findIndex(function(e) { return e.p && focused && e.p.view === focused.id })
      presetIdx = p >= 0 ? p : 0
    }
  }

  // ── a few dozen wallpapers around the selection, shared by the preview ──
  ListModel { id: mini }
  function _fillMini() {
    mini.clear()
    const m = scene ? scene.model : null
    if (!m || m.count === 0) return
    const at = scene.view && scene.view.currentIndex >= 0 ? scene.view.currentIndex : 0
    const n = Math.min(40, m.count)
    const start = Math.max(0, Math.min(m.count - n, at - Math.floor(n / 2)))
    for (let i = start; i < start + n; i++) {
      const it = m.get(i)
      const d = scene.plain(it)
      d.mtime = it.mtime || 0
      d.hue = it.hue !== undefined ? it.hue : 12
      d.saturation = it.saturation || 0
      d.richness = it.richness || 0
      d.applyCount = it.applyCount || 0
      mini.append(d)
    }
  }
  Component.onCompleted: { _fillMini(); forceActiveFocus() }

  // what the preview sees as its host (WallView's `host` interface)
  QtObject {
    id: miniHost
    readonly property var colors: vs.colors
    readonly property var model: mini
    readonly property var service: vs.scene ? vs.scene.service : null
    readonly property var cfg: vs.cfg
    readonly property string currentPath: vs.scene ? vs.scene.currentPath : ""
    readonly property string currentWeId: vs.scene ? vs.scene.currentWeId : ""
    readonly property real viewAvailWidth: 1600
    readonly property real viewAvailHeight: 780
    readonly property int liftedIndex: -1
  }

  focus: true
  Keys.onPressed: function(e) {
    const k = e.key
    const ctrl = e.modifiers & Qt.ControlModifier
    // anywhere
    if (k === Qt.Key_Tab || k === Qt.Key_Backtab) {
      nextZone((k === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier)) ? -1 : 1)
      e.accepted = true; return
    }
    if (k === Qt.Key_Escape) {
      if (zone !== "list") zone = "list"
      else closeRequested()
      e.accepted = true; return
    }
    if (k === Qt.Key_S && !ctrl) { savePreset(); e.accepted = true; return }
    const up = k === Qt.Key_Up || k === Qt.Key_K
    const down = k === Qt.Key_Down || k === Qt.Key_J
    const left = k === Qt.Key_Left || k === Qt.Key_H
    const right = k === Qt.Key_Right || k === Qt.Key_L
    const enter = k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space

    if (zone === "list") {
      if (up) moveList(focusIdx - 1)
      else if (down) moveList(focusIdx + 1)
      else if (k === Qt.Key_PageUp) jumpGroup(-1)
      else if (k === Qt.Key_PageDown) jumpGroup(1)
      else if (k === Qt.Key_Home) moveList(0)
      else if (k === Qt.Key_End) moveList(entries.length - 1)
      else if (right) nextZone(1)
      else if (enter) picked(focused.id)
      else if (k === Qt.Key_V) closeRequested()
      else if (k >= Qt.Key_1 && k <= Qt.Key_9 && k - Qt.Key_1 < L.VIEW_GROUPS.length) {
        const g = L.VIEW_GROUPS[k - Qt.Key_1]
        moveList(entries.findIndex(function(x) { return x.group === g }))
      }
      else return
    } else if (zone === "options") {
      const p = params[optIdx]
      if (up) { if (optIdx > 0) optIdx--; else zone = "list" }
      else if (down) { if (optIdx < params.length - 1) optIdx++; else nextZone(1) }
      else if (left && p) stepParam(p, -1)
      else if (right && p) stepParam(p, 1)
      else if (k === Qt.Key_PageUp && p) { for (let i = 0; i < 5; i++) stepParam(p, -1) }
      else if (k === Qt.Key_PageDown && p) { for (let j = 0; j < 5; j++) stepParam(p, 1) }
      else if (enter) picked(focused.id)
      else return
    } else {
      if (left) presetIdx = Math.max(0, presetIdx - 1)
      else if (right) presetIdx = Math.min(presetList.length - 1, presetIdx + 1)
      else if (up) nextZone(-1)
      else if (k === Qt.Key_Home) presetIdx = 0
      else if (k === Qt.Key_End) presetIdx = presetList.length - 1
      else if (enter) usePreset(presetIdx)
      else if ((k === Qt.Key_Delete || k === Qt.Key_X) && presetList[presetIdx] && presetList[presetIdx].kind === "mine") {
        deletePreset(presetList[presetIdx].at)
        presetIdx = Math.min(presetIdx, presetList.length - 2)
      }
      else return
    }
    e.accepted = true
  }

  readonly property color _text: colors ? colors.surfaceText : "#eee"
  function _a(c, a) { return colors ? colors.alpha(c, a) : Qt.rgba(1, 1, 1, a) }

  // ── left: the list ──
  Rectangle {
    id: listPane
    width: 270
    height: parent.height
    radius: 14
    color: vs._a(vs._text, 0.03)
    border.width: vs.zone === "list" ? 1 : 0
    border.color: vs.colors ? vs.colors.alpha(vs.colors.primary, 0.35) : "#555"

    ListView {
      id: list
      anchors.fill: parent
      anchors.margins: 8
      clip: true
      model: vs.entries
      currentIndex: vs.focusIdx
      preferredHighlightBegin: height * 0.3
      preferredHighlightEnd: height * 0.7
      highlightRangeMode: ListView.ApplyRange
      boundsBehavior: Flickable.StopAtBounds
      delegate: Item {
        id: row
        required property var modelData
        required property int index
        readonly property bool isCurrent: modelData.id === vs.current
        // a group heading above the first view of each group
        readonly property real head: (index === 0 || vs.entries[index - 1].group !== modelData.group) ? 30 : 0
        width: list.width
        height: 34 + head
        Rectangle {
          visible: row.index === vs.focusIdx
          y: row.head
          width: parent.width; height: 34
          radius: 9
          color: vs.colors ? vs.colors.alpha(vs.colors.primary, vs.zone === "list" ? 0.2 : 0.1) : "#333"
          border.width: vs.zone === "list" ? 1 : 0
          border.color: vs.colors ? vs.colors.alpha(vs.colors.primary, 0.6) : "#777"
        }
        Text {
          visible: row.head > 0
          anchors.left: parent.left; anchors.leftMargin: 10
          y: 10
          text: (L.VIEW_GROUPS.indexOf(row.modelData.group) + 1) + "  " + row.modelData.group.toUpperCase()
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 10
          font.letterSpacing: 1.2
          font.weight: Font.DemiBold
          color: vs._a(vs._text, 0.4)
        }
        Text {
          anchors.left: parent.left; anchors.leftMargin: 14
          y: row.head + (34 - height) / 2
          text: row.modelData.label
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 13
          font.weight: row.index === vs.focusIdx ? Font.DemiBold : Font.Normal
          color: row.index === vs.focusIdx ? vs._text : vs._a(vs._text, 0.75)
        }
        // the view in use
        Rectangle {
          visible: row.isCurrent
          anchors.right: parent.right; anchors.rightMargin: 12
          y: row.head + 8
          width: inUse.implicitWidth + 12; height: 18; radius: 9
          color: vs.colors ? vs.colors.alpha(vs.colors.tertiary, 0.2) : "#333"
          Text {
            id: inUse
            anchors.centerIn: parent
            text: "in use"
            font.family: vs.colors ? vs.colors.font : "monospace"
            font.pixelSize: 10
            color: vs.colors ? vs.colors.tertiary : "#ccc"
          }
        }
        MouseArea {
          anchors.fill: parent
          anchors.topMargin: row.head
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          // hover only moves the list focus while the mouse really moves (not while keys scroll)
          onPositionChanged: if (vs.focusIdx !== row.index) { vs.moveList(row.index); vs.zone = "list" }
          onClicked: { vs.moveList(row.index); vs.picked(row.modelData.id) }
        }
      }
    }
  }

  // ── right: preview, details, options, presets ──
  Item {
    id: right
    anchors.left: listPane.right; anchors.leftMargin: 22
    anchors.right: parent.right
    height: parent.height

    Rectangle {
      id: stage
      width: parent.width
      height: Math.min(Math.round(width * 780 / 1600), parent.height - details.implicitHeight - keyHint.height - 40)
      radius: 14
      color: vs._a(vs.colors ? vs.colors.surface : "#000", 0.65)
      clip: true
      // rendered into its own texture: nothing a view draws can leave the stage
      layer.enabled: true

      // the wallpaper the view would float over
      Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: vs.scene && vs.scene.currentPath && vs.scene.currentType === "static" ? "file://" + vs.scene.currentPath : ""
        sourceSize.width: 800
        asynchronous: true
        opacity: 0.35
      }

      // the view at a desktop-like size, scaled down to the stage; the view keeps its own
      // (implicit) size inside it, centred, as it would be on screen
      Item {
        id: box
        width: 1600; height: 780
        scale: Math.min(stage.width / 1600, stage.height / 780)
        transformOrigin: Item.TopLeft
        x: (stage.width - 1600 * scale) / 2
        y: (stage.height - 780 * scale) / 2
        Loader {
          id: pv
          anchors.centerIn: parent
          active: !!vs.focused && !vs.focused.external && vs.visible
          asynchronous: true
          source: vs.focused && !vs.focused.external ? vs.focused.file : ""
          enabled: false
          opacity: status === Loader.Ready ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 160 } }
          onLoaded: {
            item.host = miniHost
            item.options = Qt.binding(function() { return vs.focusedOptions })
            item.width = Qt.binding(function() { return Math.min(1600, pv.item ? pv.item.implicitWidth : 0) })
            item.height = Qt.binding(function() { return Math.min(780, pv.item ? pv.item.implicitHeight : 0) })
            const mid = Math.floor(mini.count / 3)
            item.currentIndex = mid
            item.positionAt(mid)
            demo.restart()
          }
        }
      }
      // the preview steps through the wallpapers on its own, so you see how the view moves
      Timer {
        id: demo
        interval: 1500
        repeat: true
        running: pv.status === Loader.Ready && vs.visible
        property int dir: 1
        onTriggered: {
          const v = pv.item
          if (!v || mini.count === 0) return
          if (v.currentIndex >= mini.count - 2) dir = -1
          else if (v.currentIndex <= 1) dir = 1
          v.keyboardNav = true
          v.navigate(dir > 0 ? "right" : "left")
        }
      }

      // the Caelestia strip: a strip of cards along the bottom of a screen
      Column {
        visible: !!vs.focused && !!vs.focused.external
        anchors.centerIn: parent
        spacing: 18
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: "\u{f10a9}"
          font.family: vs.colors ? vs.colors.iconFont : "Symbols Nerd Font"
          font.pixelSize: 64
          color: vs._a(vs._text, 0.7)
        }
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: 10
          Repeater {
            model: Math.min(5, mini.count)
            Rectangle {
              required property int index
              width: index === 2 ? 150 : 104; height: index === 2 ? 84 : 58
              anchors.verticalCenter: parent.verticalCenter
              radius: 10
              clip: true
              color: "#333"
              Image {
                anchors.fill: parent
                source: mini.get(parent.index) && mini.get(parent.index).thumb ? "file://" + mini.get(parent.index).thumb : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 300
                asynchronous: true
              }
            }
          }
        }
      }
    }

    Column {
      id: details
      anchors.top: stage.bottom; anchors.topMargin: 16
      width: parent.width
      spacing: 12

      Column {
        width: parent.width
        spacing: 3
        Text {
          text: vs.focused ? vs.focused.label : ""
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 20
          font.weight: Font.DemiBold
          color: vs._text
        }
        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          text: vs.focused ? (vs.focused.desc || "") : ""
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 12
          color: vs._a(vs._text, 0.6)
        }
      }

      // options of the focused view
      Column {
        width: parent.width
        spacing: 2
        visible: vs.params.length > 0
        Repeater {
          model: vs.params
          Rectangle {
            id: prow
            required property var modelData
            required property int index
            readonly property bool active: vs.zone === "options" && vs.optIdx === index
            readonly property var val: vs.focusedOptions[modelData.key]
            width: parent.width
            height: 40
            radius: 9
            color: active ? vs._a(vs.colors ? vs.colors.primary : "#fff", 0.14) : "transparent"
            border.width: active ? 1 : 0
            border.color: vs.colors ? vs.colors.alpha(vs.colors.primary, 0.55) : "#777"
            Text {
              anchors.left: parent.left; anchors.leftMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              width: 180
              text: prow.modelData.label
              font.family: vs.colors ? vs.colors.font : "monospace"
              font.pixelSize: 13
              color: prow.active ? vs._text : vs._a(vs._text, 0.8)
            }
            Text {
              visible: prow.active
              anchors.right: parent.right; anchors.rightMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              text: "←  →"
              font.family: vs.colors ? vs.colors.font : "monospace"
              font.pixelSize: 11
              color: vs._a(vs._text, 0.45)
            }
            Loader {
              anchors.left: parent.left; anchors.leftMargin: 200
              anchors.verticalCenter: parent.verticalCenter
              sourceComponent: prow.modelData.type === "choice" ? choiceC : prow.modelData.type === "bool" ? boolC : numC
              Component {
                id: numC
                MSlider {
                  width: 340
                  colors: vs.colors
                  from: prow.modelData.from; to: prow.modelData.to
                  stepSize: prow.modelData.step || 1
                  decimals: (prow.modelData.step || 1) < 1 ? 2 : 0
                  value: prow.val
                  onCommitted: function(v) { vs.setOption(vs.focused.id, prow.modelData.key, v) }
                }
              }
              Component {
                id: choiceC
                MChoice {
                  colors: vs.colors
                  model: prow.modelData.choices.map(function(c) { return { value: c[0], label: c[1] } })
                  value: prow.val
                  onChosen: function(v) { vs.setOption(vs.focused.id, prow.modelData.key, v) }
                }
              }
              Component {
                id: boolC
                MToggle {
                  colors: vs.colors
                  checked: !!prow.val
                  onToggled: function(v) { vs.setOption(vs.focused.id, prow.modelData.key, v) }
                }
              }
            }
            MouseArea {
              anchors.fill: parent
              z: -1
              onClicked: { vs.zone = "options"; vs.optIdx = prow.index; vs.forceActiveFocus() }
            }
          }
        }
      }

      // presets
      Flow {
        width: parent.width
        spacing: 6
        Repeater {
          model: vs.presetList
          Rectangle {
            id: pchip
            required property var modelData
            required property int index
            readonly property bool active: vs.zone === "presets" && vs.presetIdx === index
            readonly property bool forFocused: !!modelData.p && !!vs.focused && modelData.p.view === vs.focused.id
            width: chip.width + 6; height: chip.height + 6
            radius: 13
            color: "transparent"
            border.width: active ? 2 : 0
            border.color: vs.colors ? vs.colors.primary : "#fff"
            Chip {
              id: chip
              anchors.centerIn: parent
              colors: vs.colors
              checked: pchip.forFocused
              icon: pchip.modelData.kind === "save" ? "\u{f0415}" : pchip.modelData.kind === "mine" ? "\u{f04ce}" : ""
              text: pchip.modelData.kind === "save" ? "Save " + (vs.focused ? vs.focused.label : "") + " as preset   s"
                : pchip.modelData.p.label + (pchip.modelData.kind === "mine" && pchip.active ? "   del removes" : "")
              onClicked: { vs.presetIdx = pchip.index; vs.usePreset(pchip.index) }
            }
          }
        }
      }
    }

    // what the keys do where the keyboard is
    Text {
      id: keyHint
      anchors.bottom: parent.bottom
      width: parent.width
      wrapMode: Text.WordWrap
      text: vs.zone === "list"
        ? "↑↓ choose   ·   ↵ use this view   ·   → or tab options   ·   pgup/pgdn or 1–" + L.VIEW_GROUPS.length + " jump group   ·   s save preset   ·   esc close"
        : vs.zone === "options"
        ? "↑↓ option   ·   ←→ change (pgup/pgdn ×5)   ·   ↵ use this view   ·   tab presets   ·   esc back to the list"
        : "←→ preset   ·   ↵ apply   ·   del remove yours   ·   ↑ or shift tab back   ·   esc back to the list"
      font.family: vs.colors ? vs.colors.font : "monospace"
      font.pixelSize: 11
      color: vs._a(vs._text, 0.5)
    }
  }
}
