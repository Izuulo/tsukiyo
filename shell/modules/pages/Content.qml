pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.services

// The strip: one PageCard per page, the empty card last. Sticky mode (Super+Tab): a mini window dragged
// onto another card moves there (PageSwitcher.moveWindow); a ghost follows the pointer. Windows dragged out of the
// spread below the strip (Spread.qml) drop here the same way.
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

    property HyprlandToplevel dragWindow: null
    property bool dragFromSpread    // a spread window draws itself under the pointer: no ghost here
    property int dropTarget: -1
    property real dragX
    property real dragY

    function choose(wsId: int): void {
        screenState.pages = false;
        if (wsId !== monitor?.activeWorkspace?.id)
            PageSwitcher.goTo(wsId);
    }

    // x, y in this item's coordinates
    function dragOver(toplevel: HyprlandToplevel, x: real, y: real, fromSpread: bool): void {
        dragWindow = toplevel;
        dragFromSpread = fromSpread;
        dragX = x;
        dragY = y;
        const p = mapToItem(row, x, y);
        const card = row.childAt(p.x, p.y) as PageCard;
        dropTarget = card ? card.pageId : -1;
    }

    function cancelDrag(): void {
        dragWindow = null;
        dropTarget = -1;
    }

    // true if the window was sent to another page
    function drop(): bool {
        const w = dragWindow;
        const target = dropTarget;
        dragWindow = null;
        dropTarget = -1;
        if (w && target > 0 && target !== w.workspace?.id) {
            PageSwitcher.moveWindow(w.address, target);
            return true;
        }
        return false;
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

    // the dragged window, following the pointer
    StyledClippingRect {
        visible: root.dragWindow !== null && !root.dragFromSpread
        x: root.dragX - width / 2
        y: root.dragY - height / 2
        z: 100
        width: root.cardW * 0.45
        height: root.cardH * 0.45
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerHigh
        opacity: 0.9

        ScreencopyView {
            anchors.fill: parent
            captureSource: root.dragWindow?.wayland ?? null // qmllint disable unresolved-type
            live: true
        }
    }
}
