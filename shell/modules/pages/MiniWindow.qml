pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.utils

// One window inside a PageCard, at its real position scaled by s. Live capture, app icon until (or if never)
// a frame arrives. Draggable to another card in sticky mode (Super+Tab).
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
    opacity: strip.dragWindow === toplevel ? 0.3 : 1

    Rectangle {
        anchors.fill: parent
        radius: 3
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.9)
        visible: !view.hasContent
    }

    ScreencopyView {
        id: view

        anchors.fill: parent
        captureSource: root.toplevel.wayland // qmllint disable unresolved-type
        live: root.strip.visible
    }

    IconImage {
        anchors.centerIn: parent
        visible: !view.hasContent
        implicitSize: Math.min(parent.width, parent.height) * 0.5
        source: Icons.getAppIcon(root.o.class ?? "", "image-missing")
    }

    // the window closed mid-drag: the handler never deactivates, so clear the drag without moving
    Component.onDestruction: {
        if (strip.dragWindow === toplevel)
            strip.cancelDrag();
    }

    DragHandler {
        target: null
        enabled: root.strip.screenState.pagesSticky
        dragThreshold: 6

        onCentroidChanged: {
            if (!active)
                return;
            const p = root.mapToItem(root.strip, centroid.position.x, centroid.position.y);
            root.strip.dragOver(root.toplevel, p.x, p.y);
        }
        onActiveChanged: {
            if (!active)
                root.strip.drop();
        }
    }
}
