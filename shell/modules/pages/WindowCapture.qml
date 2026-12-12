pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// tsukiyo: live capture of one window for the page switcher. Hyprland ends a capture for good when it fails
// (a resize, NVIDIA hiccups: "Ending recording due to screencopy failure"), so while there is no picture the
// capture is rebuilt every half second until frames come back.
// Until the first frame it shows nothing (a frame usually arrives within a few frames; an icon there would only
// flash). Only when no frame has come for a while does it show the app's icon, and only an icon that exists:
// a window without a desktop entry would otherwise get Qt's missing-texture square.
Item {
    id: root

    required property HyprlandToplevel toplevel
    property bool live: true
    property real iconScale: 0.4
    readonly property bool hasContent: (loader.item as ScreencopyView)?.hasContent ?? false
    // no picture for a while: draw a backing and the icon
    readonly property bool stale: !hasContent && staleTimer.fired

    readonly property string iconSource: {
        const cls = toplevel?.lastIpcObject?.class ?? toplevel?.wayland?.appId ?? "";
        if (!cls)
            return "";
        const entry = DesktopEntries.heuristicLookup(cls);
        return Quickshell.iconPath(entry?.icon ?? cls, true);
    }

    Loader {
        id: loader

        anchors.fill: parent

        sourceComponent: ScreencopyView {
            captureSource: root.toplevel?.wayland ?? null // qmllint disable unresolved-type
            live: root.live
        }
    }

    IconImage {
        anchors.centerIn: parent
        visible: root.stale && root.iconSource !== ""
        implicitSize: Math.min(root.width, root.height) * root.iconScale
        source: root.iconSource
    }

    Timer {
        interval: 500
        repeat: true
        running: root.live && root.visible && !root.hasContent
        onTriggered: {
            loader.active = false;
            loader.active = true;
        }
    }

    Timer {
        id: staleTimer

        property bool fired

        interval: 700
        running: root.visible && !root.hasContent
        onRunningChanged: {
            if (running)
                fired = false;
        }
        onTriggered: fired = true
    }
}
