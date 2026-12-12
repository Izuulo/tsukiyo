pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../utils/scripts/pages.js" as PageList

// tsukiyo: workspace history and page lists for the Alt+Tab page switcher (modules/pages, modules/Shortcuts.qml),
// plus the Super+Tab state shared by all screens (open/close, the window being dragged).
Singleton {
    id: root

    // workspace ids, most recently focused first
    property var history: []

    function noteFocus(): void {
        const id = Hypr.focusedWorkspace?.id ?? -1;
        if (id > 0)
            history = PageList.remember(history, id);
    }

    // One monitor's strip: occupied workspaces + the current one in strip order, then the empty card's
    // workspace (always last).
    function pagesFor(monitor: HyprlandMonitor): var {
        const all = Hypr.workspaces.values;
        const occupied = all.filter(w => w.monitor === monitor && w.toplevels.values.length > 0).map(w => w.id);
        const current = monitor?.activeWorkspace?.id ?? -1;
        const used = all.filter(w => w.toplevels.values.length > 0 || Hypr.monitors.values.some(m => m.activeWorkspace === w)).map(w => w.id);
        return PageList.order(occupied, history, current).concat([PageList.emptySlot(used)]);
    }

    function windowsOn(wsId: int): var {
        return Hypr.toplevels.values.filter(t => t.workspace?.id === wsId && t.lastIpcObject?.at && !t.lastIpcObject.hidden);
    }

    // windowsOn in reading order (top to bottom, left to right): the Super+Tab spread lays them out that way
    function spreadWindows(wsId: int): var {
        return windowsOn(wsId).sort((a, b) => (a.lastIpcObject.at[1] - b.lastIpcObject.at[1]) || (a.lastIpcObject.at[0] - b.lastIpcObject.at[0]));
    }

    function focusWindow(address: string): void {
        const addr = "0x" + String(address).replace(/^0x/, "");
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.focus({ window = "address:${addr}" })` : `focuswindow address:${addr}`);
    }

    function goTo(wsId: int): void {
        Hypr.focusWorkspace(wsId);
    }

    // monitor: where the page belongs. A page that doesn't exist yet (the "New page" card) is made wherever
    // Hyprland likes, so it is moved there afterwards.
    function moveWindow(address: string, wsId: int, monitor: HyprlandMonitor): void {
        const addr = "0x" + String(address).replace(/^0x/, "");
        const ws = Hypr.workspaces.values.find(w => w.id === wsId);
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.window.move({ workspace = ${wsId}, window = "address:${addr}", follow = false })` : `movetoworkspacesilent ${wsId},address:${addr}`);
        if (monitor && ws?.monitor !== monitor)
            Hypr.dispatch(Hypr.usingLua ? `hl.dsp.workspace.move({ workspace = "${wsId}", monitor = "${monitor.name}" })` : `moveworkspacetomonitor ${wsId} ${monitor.name}`);
    }

    // ---- Super+Tab (sticky): open on every monitor, so windows can be dragged from one screen to the other ----

    // the screen it was opened on: only that drawer window holds the focus grab (the grab covers all of them)
    property ShellScreen stickyOwner: null
    readonly property bool stickyOpen: stickyOwner !== null

    function fullscreenOn(screen: ShellScreen): bool {
        return Hypr.monitorFor(screen)?.activeWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false;
    }

    function openSticky(owner: ShellScreen): void {
        stickyOwner = owner;
        for (const screen of Quickshell.screens) {
            const s = ShellState.forScreen(screen);
            if (!s || fullscreenOn(screen))
                continue;
            s.pagesSticky = true;
            s.pagesIndex = 0;
            s.pages = true;
        }
    }

    // closing it on one screen (Esc, a click, a card) closes it everywhere
    function closeSticky(): void {
        stickyOwner = null;
        cancelDrag();
        for (const screen of Quickshell.screens) {
            const s = ShellState.forScreen(screen);
            if (s?.pages && s.pagesSticky)
                s.pages = false;
        }
    }

    // ---- dragging a window (from a spread or a card's mini window), in global coordinates ----

    property HyprlandToplevel dragWindow: null
    property bool dragFromSpread        // a spread window draws itself on its own screen
    property ShellScreen dragScreen: null       // where the drag started
    property ShellScreen pointerScreen: null    // where the pointer is now
    property real dragX
    property real dragY
    property int dropTarget: -1         // workspace a drop would go to, -1 = nowhere
    property bool dropOnCard            // ...because the pointer is on a card (not on a spread)
    property ShellScreen dropScreen: null

    function screenAt(gx: real, gy: real): ShellScreen {
        return Quickshell.screens.find(s => gx >= s.x && gx < s.x + s.width && gy >= s.y && gy < s.y + s.height) ?? null;
    }

    // x, y in item's coordinates; screen = the screen item is on
    function dragFrom(item: Item, x: real, y: real, screen: ShellScreen, toplevel: HyprlandToplevel, fromSpread: bool): void {
        const w = item.mapToItem(null, x, y);
        dragWindow = toplevel;
        dragFromSpread = fromSpread;
        dragScreen = screen;
        dragX = w.x + screen.x;
        dragY = w.y + screen.y;

        const over = screenAt(dragX, dragY);
        pointerScreen = over;
        let target = -1;
        let onCard = false;
        if (over) {
            const strip = ShellState.componentsFor(over)?.panels?.pages?.strip;
            const card = strip ? strip.cardAt(dragX - over.x, dragY - over.y) : -1;
            const mon = Hypr.monitorFor(over);
            if (card > 0) {
                target = card;
                onCard = true;
            } else if (mon && mon !== toplevel.workspace?.monitor && ShellState.forScreen(over)?.pages) {
                // the other screen's spread: its current page
                target = mon.activeWorkspace?.id ?? -1;
            }
        }
        dropTarget = target;
        dropOnCard = onCard;
        dropScreen = target > 0 ? over : null;
    }

    function cancelDrag(): void {
        dragWindow = null;
        dropTarget = -1;
        dropScreen = null;
        pointerScreen = null;
    }

    // true if the window was sent to another page
    function endDrag(): bool {
        const t = dragWindow;
        const target = dropTarget;
        const screen = dropScreen;
        cancelDrag();
        if (!t || target <= 0 || target === t.workspace?.id)
            return false;
        moveWindow(t.address, target, screen ? Hypr.monitorFor(screen) : null);
        return true;
    }

    Connections {
        target: Hyprland

        function onFocusedWorkspaceChanged(): void {
            root.noteFocus();
        }
    }

    Component.onCompleted: noteFocus()
}
