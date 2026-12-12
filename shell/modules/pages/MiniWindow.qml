pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

// One window inside a PageCard, at its real position scaled by s. Live capture, app icon until (or if never)
// a frame arrives. Not draggable: in Super+Tab the cards themselves drag (to reorder pages), and windows move
// between pages from the spread below (Spread.qml).
Item {
    id: root

    required property HyprlandToplevel toplevel
    required property Item strip     // Content
    required property real s

    readonly property var o: toplevel.lastIpcObject
    readonly property var mon: strip.monitor?.lastIpcObject

    x: ((o.at?.[0] ?? 0) - (mon?.x ?? 0)) * s
    y: ((o.at?.[1] ?? 0) - (mon?.y ?? 0)) * s
    width: (o.size?.[0] ?? 0) * s
    height: (o.size?.[1] ?? 0) * s
    opacity: PageSwitcher.dragWindow === toplevel ? 0.3 : 1

    Rectangle {
        anchors.fill: parent
        radius: 3
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.9)
        visible: view.stale
    }

    WindowCapture {
        id: view

        anchors.fill: parent
        toplevel: root.toplevel
        live: root.strip.visible
        iconScale: 0.5
    }
}
