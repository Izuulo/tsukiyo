pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "qml"
import "qml/services"
import "qml/wallpaper"
import "qml/minimal"

// Offscreen render of the minimal picker to a PNG (tests/preview/run.sh; lives at repo root so qs can resolve qml/).
// Never applies anything: MinimalScene.previewMode is on.
ShellRoot {
  id: root
  readonly property string outFile: Quickshell.env("SKWD_MINIMAL_PREVIEW_OUT") || "/tmp/skwd-minimal-preview.png"
  readonly property string state: Quickshell.env("SKWD_MINIMAL_PREVIEW_STATE") || ""
  // SKWD_MINIMAL_PREVIEW_QUERY=asa: type that into the search first and log what it finds
  readonly property string query: Quickshell.env("SKWD_MINIMAL_PREVIEW_QUERY") || ""
  readonly property var keys: (Quickshell.env("SKWD_PREVIEW_KEYS") || "").split(",").filter(function(k) { return k !== "" })
  readonly property int pw: parseInt(Quickshell.env("SKWD_MINIMAL_PREVIEW_W") || "2560")
  readonly property int ph: parseInt(Quickshell.env("SKWD_MINIMAL_PREVIEW_H") || "1440")

  MatugenColors { id: mc; filePath: Config.resolvePath(Config.minimalUi.colorsFile) }

  WallhavenService { id: wh; wallpaperDir: Config.wallpaperDir; apiKey: "" }
  // SKWD_PREVIEW_STEAM_KEY: preview the Steam sheet with real results (the copied config has its keys blanked)
  SteamWorkshopService { id: sw; weDir: Config.weDir; apiKey: Quickshell.env("SKWD_PREVIEW_STEAM_KEY") || "" }

  property bool started: false
  readonly property var whRef: wh
  readonly property var swRef: sw
  Loader {
    active: Config.configLoaded
    sourceComponent: Component {
      FloatingWindow {
        id: win
        implicitWidth: root.pw
        implicitHeight: root.ph
        color: "black"
        visible: true

        WallpaperSelectorService {
          id: svc
          scriptsDir: Config.scriptsDir
          homeDir: Config.homeDir
          wallpaperDir: Config.wallpaperDir
          videoDir: Config.videoDir
          cacheBaseDir: Config.cacheDir
          weDir: Config.weDir
          weAssetsDir: Config.weAssetsDir
          showing: true
          onRequestFilterUpdate: commitFilteredModel()
          onModelUpdated: if (!shotTimer.running && !root.started) { root.started = true; shotTimer.restart() }
          Component.onCompleted: startCacheCheck()
        }

        // stands in for the real desktop (the picker itself is transparent on Hyprland)
        Backdrop {
          anchors.fill: parent
          colors: mc
          item: scene.currentPath ? { type: scene.currentType, path: scene.currentPath, thumb: "" } : null
          tint: 0
        }

        MinimalScene {
          id: scene
          anchors.fill: parent
          colors: mc
          service: svc
          whService: root.whRef
          swService: root.swRef
          previewMode: true
        }

        Timer { id: fallback; interval: 8000; running: true; onTriggered: if (!root.started) { root.started = true; shotTimer.restart() } }
        Timer {
          id: shotTimer
          interval: 1500
          onTriggered: {
            if (root.query !== "" && svc.nameQuery === "") {
              svc.nameQuery = root.query
              restart()
              return
            }
            if (root.query !== "") {
              var found = []
              for (var q = 0; q < svc.filteredModel.count; q++) found.push(svc.filteredModel.get(q).name)
              console.warn("PREVIEW query '" + root.query + "' -> " + found.length + ": " + found.join(", "))
            }
            var s = root.state
            if (s === "filter" || s === "audio" || s === "settings") scene.panel = s
            else if (s === "wallhaven" || s === "steam" || s === "effects" || s === "advanced" || s === "views") scene.sheet = s
            else if (s === "peek") scene.peek = true
            else if (s === "dock") scene.peekDock(600000)
            else if (s === "menu" || s === "flip") {
              var it = scene.plain(scene.model.get(Math.min(2, scene.model.count - 1)))
              menuTimer.it = it
              menuTimer.start()
            } else if (s === "monitors" || s === "monitors-video") {
              var want = s === "monitors" ? "static" : "video"
              var pick = null
              for (var i = 0; i < scene.model.count && !pick; i++) if (scene.model.get(i).type === want) pick = scene.plain(scene.model.get(i))
              scene.openMonitorSheet(pick || scene.plain(scene.model.get(0)))
            } else if (s === "scrolled") {
              scene.forceActiveFocus()
            }
            // SKWD_PREVIEW_KEYS=right,right,down: drive the view's navigate() first, logging where it lands
            if (root.keys.length > 0 && scene.view) { keyTimer.start(); return }
            grabTimer.restart()
          }
        }
        Timer {
          id: keyTimer
          property int at: 0
          interval: 350
          repeat: true
          onTriggered: {
            if (at >= root.keys.length) { stop(); grabTimer.restart(); return }
            var k = root.keys[at++]
            var before = scene.view.currentIndex
            var ok = scene.view.navigate(k)
            console.warn("PREVIEW key " + k + ": " + before + " -> " + scene.view.currentIndex + (ok ? "" : " (not handled)"))
          }
        }
        Timer {
          id: menuTimer
          property var it
          interval: 10
          onTriggered: {
            var i = Math.min(2, scene.model.count - 1)
            if (scene.view) scene.view.currentIndex = i
            scene.flipCurrent()
          }
        }
        Timer {
          id: grabTimer
          interval: parseInt(Quickshell.env("SKWD_PREVIEW_SHOT_DELAY") || "1500")
          onTriggered: scene.grabToImage(function(r) {
            var ok = r.saveToFile(root.outFile)
            console.log("PREVIEW " + (ok ? "saved " : "FAILED ") + root.outFile + " items=" + svc.filteredModel.count)
            Qt.quit()
          })
        }
      }
    }
  }
}
