pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "MinimalLogic.js" as L

// The view switcher (sheet "views"; v, or the rail's Views button). One card per entry in
// MinimalLogic.js VIEW_REGISTRY, grouped, each with a small live render of the view itself
// over a dozen of your wallpapers, so a new view shows up here with nothing else to write.
// Under the cards: the current view's options (its registry params) and the presets.
//
// Keys: arrows / hjkl move, ↵ picks, esc closes (MinimalScene).
Item {
  id: vs

  property var colors
  property var scene                       // MinimalScene: model, service, cfg, currentPath ...
  readonly property var cfg: scene ? scene.cfg : null
  readonly property string current: cfg ? cfg.view : "grid"
  signal picked(string id)                 // a view (or "caelestia")
  signal closeRequested()

  implicitWidth: Math.min(1180, scene ? scene.width - 160 : 1180)
  implicitHeight: Math.min(body.contentHeight, scene ? scene.height - 200 : 800)

  readonly property var entries: L.VIEW_REGISTRY
  property int focusIdx: Math.max(0, entries.findIndex(function(e) { return e.id === vs.current }))

  function _save(key, v) { Config.saveKey("minimalUi." + key, v) }
  function setOption(key, v) {
    const all = JSON.parse(JSON.stringify(cfg.viewOptions || {}))
    const mine = all[current] || {}
    mine[key] = v
    all[current] = mine
    _save("viewOptions", all)
  }
  function applyPreset(p) {
    const all = JSON.parse(JSON.stringify(cfg.viewOptions || {}))
    all[p.view] = JSON.parse(JSON.stringify(p.options || {}))
    _save("viewOptions", all)
    picked(p.view)
  }
  function savePreset() {
    const list = (cfg.presets || []).slice()
    const label = L.VIEW_LABELS[current] + " " + (list.filter(function(p) { return p.view === vs.current }).length + 1)
    list.push({ label: label, view: current, options: L.viewOptions(current, (cfg.viewOptions || {})[current]) })
    _save("presets", list)
    if (scene) scene.toast("Saved preset " + label)
  }
  function deletePreset(i) {
    const list = (cfg.presets || []).slice()
    list.splice(i, 1)
    _save("presets", list)
  }

  // ── a dozen wallpapers around the selection, shared by every preview ──
  ListModel { id: mini }
  function _fillMini() {
    mini.clear()
    const m = scene ? scene.model : null
    if (!m || m.count === 0) return
    const at = scene.view && scene.view.currentIndex >= 0 ? scene.view.currentIndex : 0
    const n = Math.min(14, m.count)
    const start = Math.max(0, Math.min(m.count - n, at - Math.floor(n / 2)))
    for (let i = start; i < start + n; i++) mini.append(scene.plain(m.get(i)))
  }
  Component.onCompleted: { _fillMini(); forceActiveFocus() }

  // what a preview view sees as its host (WallView's `host` interface)
  QtObject {
    id: miniHost
    readonly property var colors: vs.colors
    readonly property var model: mini
    readonly property var service: vs.scene ? vs.scene.service : null
    readonly property var cfg: vs.cfg
    readonly property string currentPath: vs.scene ? vs.scene.currentPath : ""
    readonly property string currentWeId: vs.scene ? vs.scene.currentWeId : ""
    readonly property real viewAvailWidth: 1280
    readonly property real viewAvailHeight: 620
    readonly property int liftedIndex: -1
  }

  focus: true
  Keys.onPressed: function(e) {
    const cols = Math.max(1, Math.floor(body.width / (cardW + 14)))
    let n = focusIdx
    switch (e.key) {
    case Qt.Key_Left: case Qt.Key_H: n--; break
    case Qt.Key_Right: case Qt.Key_L: n++; break
    case Qt.Key_Up: case Qt.Key_K: n -= cols; break
    case Qt.Key_Down: case Qt.Key_J: n += cols; break
    case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
      picked(entries[focusIdx].id); e.accepted = true; return
    case Qt.Key_Escape: case Qt.Key_V:
      closeRequested(); e.accepted = true; return
    default: return
    }
    focusIdx = Math.max(0, Math.min(entries.length - 1, n))
    e.accepted = true
  }

  readonly property real cardW: 262
  readonly property real thumbH: Math.round(cardW * 9 / 16)

  Flickable {
    id: body
    anchors.fill: parent
    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: col
      width: body.width
      spacing: 14

      Repeater {
        model: L.VIEW_GROUPS
        Column {
          id: grp
          required property string modelData
          width: col.width
          spacing: 8
          SectionLabel { colors: vs.colors; text: grp.modelData }
          Flow {
            width: parent.width
            spacing: 14
            Repeater {
              model: vs.entries.filter(function(e) { return e.group === grp.modelData })
              delegate: viewCard
            }
          }
        }
      }

      // ── the current view's options ──
      Column {
        width: col.width
        spacing: 6
        readonly property var entry: L.viewEntry(vs.current)
        visible: !!entry && (entry.params || []).length > 0
        SectionLabel { colors: vs.colors; text: (L.VIEW_LABELS[vs.current] || "") + " options" }
        Repeater {
          model: (L.viewEntry(vs.current) || {}).params || []
          MRow {
            id: prow
            required property var modelData
            readonly property var val: L.viewOptions(vs.current, (vs.cfg.viewOptions || {})[vs.current])[modelData.key]
            colors: vs.colors
            label: modelData.label
            width: col.width
            Loader {
              sourceComponent: prow.modelData.type === "choice" ? choiceC : prow.modelData.type === "bool" ? boolC : numC
              Component {
                id: numC
                MSlider {
                  width: 320
                  colors: vs.colors
                  from: prow.modelData.from; to: prow.modelData.to
                  stepSize: prow.modelData.step || 1
                  decimals: (prow.modelData.step || 1) < 1 ? 2 : 0
                  value: prow.val
                  onCommitted: function(v) { vs.setOption(prow.modelData.key, v) }
                }
              }
              Component {
                id: choiceC
                MChoice {
                  colors: vs.colors
                  model: prow.modelData.choices.map(function(c) { return { value: c[0], label: c[1] } })
                  value: prow.val
                  onChosen: function(v) { vs.setOption(prow.modelData.key, v) }
                }
              }
              Component {
                id: boolC
                MToggle {
                  colors: vs.colors
                  checked: !!prow.val
                  onToggled: function(v) { vs.setOption(prow.modelData.key, v) }
                }
              }
            }
          }
        }
      }

      // ── presets ──
      Column {
        width: col.width
        spacing: 8
        SectionLabel { colors: vs.colors; text: "Presets" }
        Flow {
          width: parent.width
          spacing: 6
          Repeater {
            model: L.PRESETS
            Chip {
              required property var modelData
              colors: vs.colors
              text: modelData.label
              onClicked: vs.applyPreset(modelData)
            }
          }
          Repeater {
            model: vs.cfg ? vs.cfg.presets : []
            Chip {
              required property var modelData
              required property int index
              colors: vs.colors
              icon: "\u{f04ce}"
              text: modelData.label + "   ×"
              // the × end deletes, the rest applies
              MouseArea {
                anchors.right: parent.right
                width: 26; height: parent.height
                onClicked: vs.deletePreset(parent.index)
              }
              onClicked: vs.applyPreset(modelData)
            }
          }
          Chip {
            colors: vs.colors
            icon: "\u{f0415}"
            text: "Save " + (L.VIEW_LABELS[vs.current] || "") + " as preset"
            onClicked: vs.savePreset()
          }
        }
        Text {
          text: "Tab / shift Tab cycles views   ·   v opens this   ·   c goes back to the Caelestia strip   ·   p previews full screen"
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 11
          color: vs.colors ? vs.colors.alpha(vs.colors.surfaceText, 0.5) : "#888"
        }
      }
    }
  }

  Component {
    id: viewCard
    Rectangle {
      id: card
      required property var modelData
      readonly property int regIdx: vs.entries.indexOf(modelData)
      readonly property bool isCurrent: modelData.id === vs.current
      readonly property bool focused: regIdx === vs.focusIdx
      width: vs.cardW
      height: vs.thumbH + 58
      radius: 14
      color: !vs.colors ? "#222" : hover.containsMouse || focused ? vs.colors.alpha(vs.colors.surfaceText, 0.08) : vs.colors.alpha(vs.colors.surfaceText, 0.03)
      border.width: isCurrent || focused ? 2 : 1
      border.color: !vs.colors ? "#555" : isCurrent ? vs.colors.primary
        : focused ? vs.colors.alpha(vs.colors.primary, 0.5) : vs.colors.alpha(vs.colors.outline, 0.2)
      onFocusedChanged: if (focused) {
        const p = card.mapToItem(col, 0, 0)
        if (p.y < body.contentY) body.contentY = Math.max(0, p.y - 30)
        else if (p.y + card.height > body.contentY + body.height) body.contentY = p.y + card.height - body.height + 10
      }

      // live preview: the real view at 1280 × 620, scaled down
      Item {
        id: thumb
        x: 8; y: 8
        width: parent.width - 16
        height: vs.thumbH
        clip: true
        // rendered into its own texture: nothing a view draws (curves, fly-outs, masks) can leave the card
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: 10; color: vs.colors ? vs.colors.alpha(vs.colors.surface, 0.6) : "#111" }
        Loader {
          id: pv
          active: !card.modelData.external && vs.visible
          asynchronous: true
          source: card.modelData.external ? "" : card.modelData.file
          width: 1280; height: 620
          scale: thumb.width / 1280
          transformOrigin: Item.TopLeft
          y: (thumb.height - 620 * scale) / 2
          enabled: false
          onLoaded: {
            item.host = miniHost
            item.options = L.viewOptions(card.modelData.id, (vs.cfg.viewOptions || {})[card.modelData.id])
            item.anchors.centerIn = pv
            const mid = Math.floor(mini.count / 2)
            item.currentIndex = mid
            item.positionAt(mid)
          }
        }
        // the Caelestia strip: drawn as a strip of cards along the bottom of a screen
        Row {
          visible: !!card.modelData.external
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 14
          spacing: 6
          Repeater {
            model: Math.min(5, mini.count)
            Rectangle {
              required property int index
              width: index === 2 ? 58 : 40; height: 30
              radius: 6
              clip: true
              color: "#333"
              anchors.verticalCenter: parent.verticalCenter
              Image {
                anchors.fill: parent
                source: mini.get(parent.index) && mini.get(parent.index).thumb ? "file://" + mini.get(parent.index).thumb : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 120
                asynchronous: true
              }
            }
          }
        }
        Text {
          visible: !!card.modelData.external
          anchors.horizontalCenter: parent.horizontalCenter
          y: 26
          text: "\u{f10a9}"
          font.family: vs.colors ? vs.colors.iconFont : "Symbols Nerd Font"
          font.pixelSize: 34
          color: vs.colors ? vs.colors.alpha(vs.colors.surfaceText, 0.7) : "#ccc"
        }
      }

      Column {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: 12; anchors.rightMargin: 12
        anchors.top: thumb.bottom; anchors.topMargin: 7
        spacing: 1
        Text {
          text: card.modelData.label + (card.isCurrent ? "  ·  current" : "")
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 13
          font.weight: Font.DemiBold
          color: vs.colors ? vs.colors.surfaceText : "#eee"
        }
        Text {
          width: parent.width
          text: card.modelData.desc || ""
          elide: Text.ElideRight
          font.family: vs.colors ? vs.colors.font : "monospace"
          font.pixelSize: 11
          color: vs.colors ? vs.colors.alpha(vs.colors.surfaceText, 0.55) : "#999"
        }
      }

      MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: vs.focusIdx = card.regIdx
        onClicked: vs.picked(card.modelData.id)
      }
    }
  }
}
