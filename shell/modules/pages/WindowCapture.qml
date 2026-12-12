pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

// tsukiyo: live capture of one window for the page switcher. Hyprland ends a capture for good when it fails
// (the window resizes, e.g. when another window leaves its page; NVIDIA hiccups), so while there is no picture the
// capture is rebuilt every quarter second until frames come back. Meanwhile the last good frame stays on screen:
// the capture is only drawn through a mirror (ShaderEffectSource) that stops updating when the picture is lost,
// so a resize never blinks to empty.
// Until the first frame it shows nothing (an icon there would only flash). A window that never gives a frame shows
// its app's icon after a while, and only an icon that exists: a window without a desktop entry would otherwise get
// Qt's missing-texture square.
Item {
    id: root

    required property HyprlandToplevel toplevel
    property bool live: true
    property real iconScale: 0.4
    readonly property bool hasContent: (loader.item as ScreencopyView)?.hasContent ?? false
    // a frame has been shown for this window (the mirror holds it)
    property bool seen
    // never a picture, for a while: draw a backing and the icon
    readonly property bool stale: !seen && staleTimer.fired

    readonly property string iconSource: {
        const cls = toplevel?.lastIpcObject?.class ?? toplevel?.wayland?.appId ?? "";
        if (!cls)
            return "";
        const entry = DesktopEntries.heuristicLookup(cls);
        return Quickshell.iconPath(entry?.icon ?? cls, true);
    }

    onHasContentChanged: {
        if (hasContent)
            seen = true;
    }
    onToplevelChanged: seen = hasContent

    // the real capture, drawn only through the mirror
    Item {
        id: holder

        anchors.fill: parent

        Loader {
            id: loader

            anchors.fill: parent

            sourceComponent: ScreencopyView {
                captureSource: root.toplevel?.wayland ?? null // qmllint disable unresolved-type
                live: root.live
            }
        }
    }

    ShaderEffectSource {
        anchors.fill: parent
        sourceItem: holder
        hideSource: true
        // follows the capture while it has a picture, then freezes on the last one
        live: root.hasContent
        visible: root.seen
    }

    IconImage {
        anchors.centerIn: parent
        visible: root.stale && root.iconSource !== ""
        implicitSize: Math.min(root.width, root.height) * root.iconScale
        source: root.iconSource
    }

    Timer {
        interval: 250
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
