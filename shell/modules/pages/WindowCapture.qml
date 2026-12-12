pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland

// tsukiyo: live capture of one window for the page switcher. Hyprland ends a capture for good when it fails
// (a resize, NVIDIA hiccups: "Ending recording due to screencopy failure"), so while there is no picture the
// capture is rebuilt every half second until frames come back.
Item {
    id: root

    required property HyprlandToplevel toplevel
    property bool live: true
    readonly property bool hasContent: (loader.item as ScreencopyView)?.hasContent ?? false

    Loader {
        id: loader

        anchors.fill: parent

        sourceComponent: ScreencopyView {
            captureSource: root.toplevel?.wayland ?? null // qmllint disable unresolved-type
            live: root.live
        }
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
}
