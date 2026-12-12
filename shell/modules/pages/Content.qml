pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services

// The strip: one PageCard per page, the empty card last. Sticky mode (Super+Tab): a window dragged (a card's
// mini window or one from the spread, on any screen) drops onto a card here; the drag lives in PageSwitcher and
// its ghost in Spread.qml.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property var livePages: PageSwitcher.pagesFor(monitor)
    // the list holds still while the strip closes (no reshuffle / highlight jump as it fades)
    property var pages: []
    readonly property real aspect: screen.width / Math.max(1, screen.height)
    // the whole strip fits the screen width: cards shrink (keeping the aspect ratio) when there are many pages
    readonly property real availableW: screen.width - Tokens.padding.large * 8 - row.spacing * Math.max(0, pages.length - 1)
    readonly property real cardW: Math.min(120 * aspect, availableW / Math.max(1, pages.length))
    readonly property real cardH: cardW / aspect

    function choose(wsId: int): void {
        screenState.pages = false;
        if (wsId !== monitor?.activeWorkspace?.id)
            PageSwitcher.goTo(wsId);
    }

    // the page whose card is at x, y in the drawer window's coordinates, -1 if none (PageSwitcher.dragFrom)
    function cardAt(x: real, y: real): int {
        const p = row.mapFromItem(null, x, y);
        const card = row.childAt(p.x, p.y) as PageCard;
        return card ? card.pageId : -1;
    }

    implicitWidth: row.implicitWidth + Tokens.padding.large * 2
    implicitHeight: row.implicitHeight + Tokens.padding.large * 2

    onLivePagesChanged: {
        if (screenState.pages)
            pages = livePages;
    }

    Keys.onEscapePressed: screenState.pages = false

    // Esc only works in sticky mode: Alt+Tab (Alt held) must not take focus from another drawer's field
    Connections {
        function onPagesStickyChanged(): void {
            if (root.screenState.pagesSticky)
                root.forceActiveFocus();
        }

        target: root.screenState
    }

    // lastIpcObject (window positions) only updates on refresh
    Component.onCompleted: {
        pages = livePages;
        if (screenState.pagesSticky)
            forceActiveFocus();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        Repeater {
            model: ScriptModel {
                values: root.pages
            }

            PageCard {
                required property int modelData
                required property int index

                strip: root
                pageId: modelData
                empty: index === root.pages.length - 1
                selected: index === root.screenState.pagesIndex
            }
        }
    }
}
