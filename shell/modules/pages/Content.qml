pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services
import "../../utils/scripts/pages.js" as PageList

// The strip: one PageCard per page, then a "New page" card (Alt+Tab always; Super+Tab when none of its slots is
// free). Sticky mode (Super+Tab): a window dragged (a card's
// mini window or one from the spread, on any screen) drops onto a card here; the drag lives in PageSwitcher and
// its ghost in Spread.qml.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    // the page the spread shows (spring-loading can show one before Hyprland switches to it)
    readonly property int shownPage: PageSwitcher.springScreen === screen && PageSwitcher.springPage > 0 ? PageSwitcher.springPage : (monitor?.activeWorkspace?.id ?? -1)
    // Super+Tab: the bar's group of pages by number, empty ones included; Alt+Tab: most recent first
    readonly property var livePages: screenState.pagesSticky ? PageSwitcher.spacesFor(monitor) : PageSwitcher.pagesFor(monitor)
    // the list holds still while the strip closes (no reshuffle / highlight jump as it fades)
    property var pages: []
    readonly property real aspect: screen.width / Math.max(1, screen.height)
    // the whole strip fits the screen width: cards shrink (keeping the aspect ratio) when there are many pages
    readonly property real availableW: screen.width - Tokens.padding.large * 8 - row.spacing * Math.max(0, pages.length - 1)
    readonly property real cardW: Math.min(120 * aspect, availableW / Math.max(1, pages.length))
    readonly property real cardH: cardW / aspect
    readonly property real step: cardW + row.spacing
    property int realCount: 0           // cards before the "New page" card


    // ---- dragging cards to reorder pages (sticky mode) ----
    property int dragFrom: -1           // index of the card held
    property real dragDx                // how far it has been pulled
    readonly property int dragTo: dragFrom < 0 ? -1 : Math.min(realCount - 1, PageList.insertIndex(pages.slice(0, realCount).map((_, i) => i * step + cardW / 2), dragFrom, dragFrom * step + cardW / 2 + dragDx))
    // a dropped order, shown until Hyprland reports the renumbered pages (so the cards don't jump back first)
    property var pending: null

    function setPages(list: var): void {
        realCount = screenState.pagesSticky ? PageSwitcher.slotsFor(monitor).filter(id => list.includes(id)).length : list.length - 1;
        pages = list;
    }

    // where card i sits while another is dragged: the ones between its old and new spot make room
    function shiftFor(i: int): real {
        if (dragFrom < 0 || i === dragFrom || i >= realCount)
            return 0;
        if (dragFrom < i && i <= dragTo)
            return -step;
        if (dragTo <= i && i < dragFrom)
            return step;
        return 0;
    }

    function dropCard(): void {
        const from = dragFrom;
        const to = dragTo;
        dragFrom = -1;
        dragDx = 0;
        if (from < 0 || to < 0 || to === from)
            return;
        // linked monitors: the windows move and the numbers stay put, so the live list is already right
        if (PageSwitcher.movePage(monitor, pages[from], pages[to]))
            return;
        const order = PageList.moveItem(pages.slice(0, realCount), from, to);
        pending = order;
        pages = order.concat(pages.slice(realCount));
        pendingTimeout.restart();
        PageSwitcher.reorderPages(order);
    }

    // the number a card shows: while a dropped order is pending, the number its spot will get
    function labelFor(index: int, pageId: int): int {
        if (!pending || index >= pending.length)
            return PageSwitcher.labelFor(monitor, pageId);
        return pending.slice().sort((a, b) => a - b)[index];
    }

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
        if (!screenState.pages)
            return;
        // after a reorder: wait until the renumbering is through (no spare 1000+ ids left) before showing live data
        if (pending) {
            if (Hypr.workspaces.values.some(w => w.id >= 1000))
                return;
            pending = null;
            pendingTimeout.stop();
        }
        setPages(livePages);
    }

    // the keyboard (Esc, arrows) goes to the spread (Spread.qml); Alt+Tab never takes it

    // lastIpcObject (window positions) only updates on refresh
    Component.onCompleted: {
        setPages(livePages);
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    // the renumbering never came back: show what Hyprland has
    Timer {
        id: pendingTimeout

        interval: 1500
        onTriggered: {
            root.pending = null;
            root.setPages(root.livePages);
        }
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

                strip: root
                pageId: modelData
                empty: index >= root.realCount
                selected: root.screenState.pagesSticky ? modelData === root.shownPage : index === root.screenState.pagesIndex
            }
        }
    }
}
