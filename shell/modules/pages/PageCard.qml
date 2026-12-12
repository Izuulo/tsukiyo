pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

// A page in the strip (after yomichi's overview DesktopCard): the wallpaper with the page's windows at their
// real spots. Click = go there. The empty card (last) is a dimmed wallpaper with a +.
Item {
    id: card

    required property Item strip     // Content
    required property int pageId
    required property bool empty
    required property bool selected

    readonly property bool dropHot: PageSwitcher.dragWindow !== null && PageSwitcher.dropOnCard && PageSwitcher.dropScreen === strip.screen && PageSwitcher.dropTarget === pageId && PageSwitcher.dragWindow.workspace?.id !== pageId
    readonly property real s: strip.cardW / Math.max(1, strip.screen.width)

    implicitWidth: strip.cardW
    implicitHeight: strip.cardH + Tokens.spacing.small + label.implicitHeight
    scale: dropHot ? 1.08 : hover.hovered ? 1.03 : 1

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
            opacity: card.empty ? 0.35 : 1
        }

        Repeater {
            model: ScriptModel {
                values: card.empty ? [] : PageSwitcher.windowsOn(card.pageId)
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
        text: card.empty ? "New page" : `Page ${card.pageId}`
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
}
