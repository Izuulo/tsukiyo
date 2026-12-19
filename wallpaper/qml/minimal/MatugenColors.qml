import QtQuick
import Quickshell.Io
import ".."
import "MinimalLogic.js" as L

// Same colour property names as qml/Colors.qml, so the existing panels accept it as `colors`.
// minimalUi.accent picks where the palette comes from:
//   "white"     fixed and neutral: greys with white highlights, whatever the wallpaper (default)
//   "matugen"   the user's matugen palette (colorsFile)
//   "caelestia" the Caelestia shell's current scheme (~/.local/state/caelestia/scheme.json), so the
//               picker wears the same colours as the Alt+X strip and the rest of the shell
// Every colour is a binding on `_m` (the mapped palette), so switching accent back to "white" (or a
// key the file lacks) falls back to the neutral defaults below without a restart.
QtObject {
  id: c

  readonly property string accent: Config.minimalUi.accent
  property bool followMatugen: accent === "matugen"
  property bool followCaelestia: accent === "caelestia"

  property string filePath: Config.resolvePath(Config.minimalUi.colorsFile)
  property string caelestiaPath: Config.resolvePath(L.CAELESTIA_SCHEME_FILE)

  property var _m: ({})

  property var _file: FileView {
    path: c.followMatugen ? c.filePath : ""
    watchChanges: true
    onFileChanged: reload()
    onLoaded: c.applyText(text())
  }
  property var _scheme: FileView {
    path: c.followCaelestia ? c.caelestiaPath : ""
    watchChanges: true
    onFileChanged: reload()
    onLoaded: c.applyText(text())
  }

  // the FileViews load (and fill _m) when their path appears; "white" drops the palette
  onAccentChanged: if (accent === "white") _m = ({})

  function applyText(text) {
    if (!followMatugen && !followCaelestia) return
    var t = (text || "").trim()
    if (!t) return
    try { applyMap(followCaelestia ? L.mapCaelestia(JSON.parse(t)) : L.mapMatugen(JSON.parse(t))) }
    catch (e) { console.warn("MatugenColors: bad colors file " + (followCaelestia ? caelestiaPath : filePath) + ": " + e) }
  }

  function applyMap(m) { _m = m || ({}) }

  // Base palette: neutral, white accents
  property color primary: _m.primary || "#f2f2f2"
  property color primaryText: _m.primaryText || "#141414"
  property color primaryContainer: _m.primaryContainer || "#3a3a3c"
  property color primaryContainerText: _m.primaryContainerText || Qt.lighter(primary, 1.35)
  property color primaryForeground: _m.primaryForeground || primaryText
  property color secondary: _m.secondary || "#d4d4d6"
  property color secondaryText: _m.secondaryText || primaryText
  property color secondaryContainer: _m.secondaryContainer || Qt.darker(secondary, 2.2)
  property color secondaryContainerText: _m.secondaryContainerText || Qt.lighter(secondary, 1.3)
  property color tertiary: _m.tertiary || "#e0e0e2"
  property color tertiaryText: _m.tertiaryText || "#141414"
  property color tertiaryContainer: _m.tertiaryContainer || Qt.darker(tertiary, 2.2)
  property color tertiaryContainerText: _m.tertiaryContainerText || Qt.lighter(tertiary, 1.3)
  property color surface: _m.surface || "#131315"
  property color surfaceText: _m.surfaceText || "#e4e4e6"
  property color surfaceVariant: _m.surfaceVariant || surfaceContainerHigh
  property color surfaceVariantText: _m.surfaceVariantText || "#a0a0a4"
  property color surfaceContainer: _m.surfaceContainer || "#201f21"
  property color surfaceContainerHigh: _m.surfaceContainerHigh || "#2a2a2b"
  property color background: _m.background || surface
  property color backgroundText: _m.backgroundText || surfaceText
  property color error: _m.error || "#ff6a5d"
  property color errorText: _m.errorText || "#3b0906"
  property color errorContainer: _m.errorContainer || Qt.darker(error, 2.4)
  property color errorContainerText: _m.errorContainerText || Qt.lighter(error, 1.3)
  property color outline: _m.outline || "#7a7a7e"
  property color shadow: _m.shadow || "#000000"
  property color inverseSurface: _m.inverseSurface || surfaceText
  property color inverseSurfaceText: _m.inverseSurfaceText || surface
  property color inversePrimary: _m.inversePrimary || primaryContainer

  // Shared look for the minimal UI
  readonly property string font: Config.minimalUi.font || "Adwaita Sans"   // minimalUi.font in config.json
  readonly property string iconFont: "Symbols Nerd Font"
  readonly property int radiusThumb: 12
  readonly property int radiusPanel: 18
  function alpha(col, a) { return Qt.rgba(col.r, col.g, col.b, a) }
}
