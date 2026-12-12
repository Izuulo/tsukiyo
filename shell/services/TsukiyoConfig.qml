pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// tsukiyo's own shell options: ~/.config/caelestia/tsukiyo.json (install.sh links it to the repo's
// config/tsukiyo.json). Kept apart from Caelestia's shell.json, whose schema is fixed by its C++ plugin.
// Read again whenever the file changes; anything missing or invalid falls back to the defaults below.
//
// pageIndicator — a small drawer out of the frame showing the page you switched to, on screens without the bar
// (modules/pageindicator):
//   enabled   true | false
//   show      "unlinked" (only while the monitors' workspaces are unlinked, Super+K) | "always"
//   screens   "withoutBar" (screens in bar.excludedScreens) | "all" | ["DP-1", ...] (connector names)
//   position  "top" | "bottom" | "top-left" | "top-right" | "bottom-left" | "bottom-right" (the frame edge it grows
//             from, and where along it)
//   duration  milliseconds it stays up after the last switch
Singleton {
    id: root

    readonly property var defaults: ({
            pageIndicator: {
                enabled: true,
                show: "unlinked",
                screens: "withoutBar",
                position: "top",
                duration: 1200
            }
        })

    property var data: ({})

    readonly property var pageIndicator: Object.assign({}, defaults.pageIndicator, data.pageIndicator ?? {})

    FileView {
        path: `${Paths.config}/tsukiyo.json`
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                root.data = parsed && typeof parsed === "object" ? parsed : {};
            } catch (e) {
                console.warn("tsukiyo.json:", e.message);
                root.data = {};
            }
        }
        onLoadFailed: root.data = {}
    }
}
