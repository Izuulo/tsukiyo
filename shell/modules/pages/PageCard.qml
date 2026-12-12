pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

// A page in the strip (after yomichi's overview DesktopCard): the wallpaper with the page's windows at their
// real spots. Click = go there. A page without windows is a dimmed wallpaper; the "New page" card (last) adds a +.
// Super+Tab, like macOS spaces: hover = an x that removes the page (its windows join the page to its left);
// drag sideways = move the page to another spot (the pages are renumbered to match).
Item {
    id: card

    required property Item strip     // Content
    required property int pageId
    required property bool empty     // the "New page" card
    required property bool selected
    required property int index

    readonly property bool sticky: strip.screenState.pagesSticky
    readonly property bool held: strip.dragFrom === index
    readonly property var windows: empty ? [] : PageSwitcher.windowsOn(pageId)
    readonly property bool vacant: empty || windows.length === 0

    readonly property bool dropHot: PageSwitcher.dragWindow !== null && PageSwitcher.dropOnCard && PageSwitcher.dropScreen === strip.screen && PageSwitcher.dropTarget === pageId && PageSwitcher.dragWindow.workspace?.id !== pageId
    readonly property real s: strip.cardW / Math.max(1, strip.screen.width)

    implicitWidth: strip.cardW
    implicitHeight: strip.cardH + Tokens.spacing.small + label.implicitHeight
    scale: dropHot || held ? 1.08 : hover.hovered ? 1.03 : 1
    z: held ? 10 : 0
    opacity: held ? 0.9 : 1

    // the held card follows the pointer; the others slide aside to show where it will land
    transform: Translate {
        x: card.held ? card.strip.dragDx : shift

        property real shift: card.strip.shiftFor(card.index)

        Behavior on shift {
            Anim {
                type: Anim.FastSpatial
            }
        }
    }

    Behavior on scale {
        Anim {}
    }

    StyledClippingRect {
        id: frame

        width: card.strip.cardW
        height: card.strip.cardH
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainer

        Image {
            anchors.fill: parent
            source: Wallpapers.current
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(card.strip.cardW * 2, card.strip.cardH * 2)
            asynchronous: true
            opacity: card.vacant ? 0.35 : 1
        }

        Repeater {
            model: ScriptModel {
                values: card.windows
            }

            MiniWindow {
                required property var modelData

                toplevel: modelData
                strip: card.strip
                s: card.s
            }
        }

        MaterialIcon {
            visible: card.empty
            anchors.centerIn: parent
            text: "add"
            color: Colours.palette.m3onSurface
        }
    }

    // outline over the clipped frame
    Rectangle {
        anchors.fill: frame
        radius: frame.radius
        color: "transparent"
        border.width: card.selected || card.dropHot ? 3 : 1
        border.color: card.dropHot ? Colours.palette.m3tertiary : card.selected ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.5)
    }

    StyledText {
        id: label

        anchors.horizontalCenter: frame.horizontalCenter
        anchors.top: frame.bottom
        anchors.topMargin: Tokens.spacing.small
        text: card.empty ? "New page" : `Page ${card.strip.labelFor(card.index, card.pageId)}`
        color: card.selected ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
        font.weight: card.selected ? Font.Bold : Font.Normal
    }

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: card.strip.choose(card.pageId)
    }

    DragHandler {
        target: null
        enabled: card.sticky && !card.vacant && card.strip.realCount > 1 && PageSwitcher.canReorder
        yAxis.enabled: false
        dragThreshold: 8

        onActiveChanged: {
            if (active) {
                card.strip.dragDx = 0;
                card.strip.dragFrom = card.index;
            } else {
                card.strip.dropCard();
            }
        }
        onTranslationChanged: {
            if (active)
                card.strip.dragDx = translation.x;
        }
    }

    // remove this page (hover, Super+Tab, not the last one)
    StyledRect {
        x: frame.x - width / 3
        y: frame.y - height / 3
        width: 22
        height: 22
        radius: width / 2
        visible: card.sticky && !card.vacant && card.strip.realCount > 1 && card.strip.dragFrom < 0 && (hover.hovered || closeHover.hovered)
        color: closeHover.hovered ? Colours.palette.m3error : Colours.palette.m3surfaceContainerHighest
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3outline, 0.6)

        MaterialIcon {
            anchors.centerIn: parent
            text: "close"
            color: closeHover.hovered ? Colours.palette.m3onError : Colours.palette.m3onSurface
        }

        HoverHandler {
            id: closeHover

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: PageSwitcher.removePage(card.strip.monitor, card.pageId)
        }
    }
}
