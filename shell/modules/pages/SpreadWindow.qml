pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

// One window in the Super+Tab spread (after yomichi's overview WindowThumb). Laid out at its slot; while the
// spread opens or closes a transform carries it from the real window's spot (pure GPU, no re-layout).
// Click = focus it. Picked up it shrinks toward card size and centres under the pointer; over another page's
// card it shrinks further (the card lights up); on release it moves there (fades out) or springs back to its slot.
// Dragged onto the other screen it hides here and Spread's ghost shows over there.
Item {
    id: tile

    required property HyprlandToplevel toplevel
    required property Item spread       // Spread
    required property var from          // real rect, in the spread's coordinates
    required property var to            // slot

    readonly property real p: spread.p
    readonly property Item strip: spread.pages.strip     // Content, or null
    readonly property bool hovered: mouse.containsMouse && spread.shown

    property bool dragging
    property bool moved                 // this press turned into a drag (so it's not a click)
    property bool gone                  // dropped on another page: hidden until Hyprland reports the move
    property point press
    property point ptr
    property real grab                  // 0 -> 1 after pickup: from "held where grabbed" to "centred under the pointer"

    readonly property bool overCard: dragging && PageSwitcher.dropOnCard && PageSwitcher.dropScreen === spread.screen && PageSwitcher.dropTarget !== (toplevel.workspace?.id ?? -1)
    // the pointer is on another screen: the ghost over there takes over (Spread.qml)
    readonly property bool away: dragging && PageSwitcher.pointerScreen !== spread.screen

    x: to.x
    y: to.y
    width: to.w
    height: to.h
    z: dragging ? 10 : hovered ? 2 : 1

    transform: [
        Scale {
            xScale: tile.from.w / Math.max(1, tile.to.w) * (1 - tile.p) + tile.p
            yScale: tile.from.h / Math.max(1, tile.to.h) * (1 - tile.p) + tile.p
        },
        Translate {
            x: (tile.from.x - tile.to.x) * (1 - tile.p)
            y: (tile.from.y - tile.to.y) * (1 - tile.p)
        }
    ]

    // a window closing / moving away re-flows the others: glide, don't jump (not while opening)
    Behavior on x {
        enabled: tile.p > 0.99
        Anim {}
    }
    Behavior on y {
        enabled: tile.p > 0.99
        Anim {}
    }
    Behavior on width {
        enabled: tile.p > 0.99
        Anim {}
    }
    Behavior on height {
        enabled: tile.p > 0.99
        Anim {}
    }

    NumberAnimation {
        id: grabAnim

        target: tile
        property: "grab"
        from: 0
        to: 1
        duration: 180
        easing.type: Easing.OutCubic
    }

    // the move didn't happen after all (Hyprland refused): show it again
    Timer {
        id: unGone

        interval: 900
        onTriggered: tile.gone = false
    }

    // the window closed mid-drag
    Component.onDestruction: {
        if (PageSwitcher.dragWindow === toplevel)
            PageSwitcher.cancelDrag();
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: tile.spread.shown
        hoverEnabled: true
        cursorShape: tile.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        onPressed: event => {
            tile.press = Qt.point(event.x, event.y);
            tile.moved = false;
        }
        onPositionChanged: event => {
            if (!pressed)
                return;
            if (!tile.dragging) {
                if (Math.hypot(event.x - tile.press.x, event.y - tile.press.y) < 8)
                    return;
                tile.dragging = true;
                tile.moved = true;
                grabAnim.restart();
            }
            tile.ptr = Qt.point(event.x, event.y);
            PageSwitcher.dragFrom(this, event.x, event.y, tile.spread.screen, tile.toplevel, true);
        }
        onReleased: {
            if (!tile.dragging)
                return;
            tile.dragging = false;
            if (PageSwitcher.endDrag()) {
                tile.gone = true;
                unGone.restart();
            }
        }
        onCanceled: {
            if (tile.dragging) {
                tile.dragging = false;
                PageSwitcher.cancelDrag();
            }
        }
        onClicked: {
            if (tile.moved)
                return;
            PageSwitcher.focusWindow(tile.toplevel.address);
            tile.spread.screenState.pages = false;
        }
    }

    // the part that moves while dragging
    Item {
        id: body

        width: tile.width
        height: tile.height
        x: tile.dragging ? (tile.ptr.x - tile.press.x) * (1 - tile.grab) + (tile.ptr.x - width / 2) * tile.grab : 0
        y: tile.dragging ? (tile.ptr.y - tile.press.y) * (1 - tile.grab) + (tile.ptr.y - height / 2) * tile.grab : 0

        // shrink to about card size so it reads as "drop it on a card", smaller still over one
        readonly property real cardW: tile.strip?.cardW ?? 200
        readonly property real dragScale: tile.overCard ? Math.min(0.35, cardW * 0.9 / Math.max(1, width)) : tile.dragging ? Math.min(0.6, cardW * 1.8 / Math.max(1, width)) : tile.gone ? 0.3 : 1
        readonly property real zoom: 1 + (tile.hovered && !tile.dragging ? 0.03 : 0) * tile.p

        scale: dragScale * zoom
        opacity: tile.gone || tile.away ? 0 : tile.dragging ? 0.92 : 1

        // springs back to its slot when dropped on nothing
        Behavior on x {
            enabled: !tile.dragging && !tile.gone
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on y {
            enabled: !tile.dragging && !tile.gone
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        StyledClippingRect {
            id: frame

            anchors.fill: parent
            radius: Tokens.rounding.medium
            color: view.hasContent ? "transparent" : Colours.tPalette.m3surfaceContainer

            WindowCapture {
                id: view

                anchors.fill: parent
                toplevel: tile.toplevel
                live: tile.spread.visible
                opacity: Math.min(1, tile.p * 2.5)
            }

            IconImage {
                anchors.centerIn: parent
                visible: !view.hasContent
                implicitSize: Math.min(parent.width, parent.height) * 0.35
                source: Icons.getAppIcon(tile.toplevel.lastIpcObject?.class ?? "", "image-missing")
            }
        }

        // outline: primary when hovered or held
        Rectangle {
            anchors.fill: frame
            anchors.margins: -2
            radius: frame.radius + 2
            color: "transparent"
            opacity: tile.p
            border.width: tile.hovered || tile.dragging ? 3 : 1
            border.color: tile.hovered || tile.dragging ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.4)

            Behavior on border.color {
                CAnim {}
            }
        }
    }

    // title under the window, on hover
    StyledRect {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: Tokens.spacing.small
        visible: tile.p > 0.9 && !tile.dragging && !tile.gone
        opacity: tile.hovered ? 1 : 0
        width: Math.min(title.implicitWidth + Tokens.padding.large * 2, Math.max(160, tile.width))
        height: title.implicitHeight + Tokens.padding.small * 2
        radius: height / 2
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.95)

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        StyledText {
            id: title

            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - Tokens.padding.large * 2)
            elide: Text.ElideRight
            text: tile.toplevel.title || (tile.toplevel.lastIpcObject?.class ?? "")
            color: Colours.palette.m3onSurface
        }
    }
}
