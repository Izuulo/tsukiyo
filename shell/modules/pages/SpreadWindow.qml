pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services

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
    required property int idx           // index in its page's list (keyboard selection)
    required property bool current      // in the page shown (not the one sliding out)

    readonly property real p: spread.p
    readonly property Item strip: spread.pages.strip     // Content, or null
    readonly property bool hovered: current && spread.hoverIdx === idx && spread.shown
    readonly property bool selected: current && spread.sel === idx && spread.shown
    readonly property bool lit: hovered || selected

    property bool dragging
    property bool moved                 // this press turned into a drag (so it's not a click)
    property bool gone                  // dropped on another page: hidden until Hyprland reports the move
    property point press
    property point ptr
    property real grab                  // 0 -> 1 after pickup: from "held where grabbed" to "centred under the pointer"

    // over any card, its own page's too (dropping there does nothing, but it shrinks the same so it feels consistent)
    readonly property bool overCard: dragging && PageSwitcher.dropOnCard && PageSwitcher.dropScreen === spread.screen
    // the pointer is on another screen: the ghost over there takes over (Spread.qml)
    // ...or its page slid out from under it (spring-loading): the ghost draws it
    readonly property bool away: dragging && (PageSwitcher.pointerScreen !== spread.screen || !current)

    x: to.x
    y: to.y
    width: to.w
    height: to.h
    z: dragging ? 10 : lit ? 2 : 1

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

    // Pointer handling lives on the spread (one MouseArea that never hides, so a drag survives the page sliding
    // away under it, see Spread.qml); it drives the tile through these. px, py in the tile's coordinates.
    function startDrag(px: real, py: real): void {
        press = Qt.point(px, py);
        ptr = press;
        dragging = true;
        moved = true;
        grabAnim.restart();
    }

    function moveDrag(px: real, py: real): void {
        ptr = Qt.point(px, py);
        PageSwitcher.dragFrom(tile, px, py, spread.screen, toplevel, true);
    }

    function finishDrag(): void {
        if (!dragging)
            return;
        dragging = false;
        if (PageSwitcher.endDrag()) {
            gone = true;
            unGone.restart();
        }
    }

    function abortDrag(): void {
        if (!dragging)
            return;
        dragging = false;
        PageSwitcher.cancelDrag();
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
        readonly property real zoom: 1 + (tile.lit && !tile.dragging ? 0.03 : 0) * tile.p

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
            color: view.stale ? Colours.tPalette.m3surfaceContainer : "transparent"

            WindowCapture {
                id: view

                anchors.fill: parent
                toplevel: tile.toplevel
                live: tile.spread.visible
                opacity: Math.min(1, tile.p * 2.5)
                iconScale: 0.35
            }
        }

        // outline: primary when hovered or held
        Rectangle {
            anchors.fill: frame
            anchors.margins: -2
            radius: frame.radius + 2
            color: "transparent"
            opacity: tile.p
            border.width: tile.lit || tile.dragging ? 3 : 1
            border.color: tile.lit || tile.dragging ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.4)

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
        opacity: tile.lit ? 1 : 0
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
