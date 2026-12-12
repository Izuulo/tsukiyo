pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Config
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

    // a workspace with windows, or one a monitor is showing
    function inUse(w: HyprlandWorkspace): bool {
        return w.toplevels.values.length > 0 || Hypr.monitors.values.some(m => m.activeWorkspace === w);
    }

    // Workspace id -> monitor name, from Hyprland's workspace rules (tsukiyo's linked workspaces,
    // hypr/hypr-user.lua: 1-5 on the main screen, 6-10 on the side one). Read again on every config reload.
    property var ruleMonitors: ({})

    // the workspaces a monitor's rules give it, by id ([] = none: Caelestia's shared numbering)
    function homeFor(monitor: HyprlandMonitor): var {
        const name = monitor?.name ?? "";
        return Object.keys(ruleMonitors).filter(id => ruleMonitors[id] === name).map(Number).sort((a, b) => a - b);
    }

    // the number a page shows: its place among its monitor's own workspaces (1-5 on both screens while they're
    // linked pairs), else its id
    function labelFor(monitor: HyprlandMonitor, wsId: int): int {
        const i = homeFor(monitor).indexOf(wsId);
        return i >= 0 ? i + 1 : wsId;
    }

    // Super+Tab's pages for a monitor, by id, empty ones included: its own workspaces (linked monitors), else the
    // group the bar shows (1-5, 6-10, ...) minus pages in use on another monitor; plus its other pages
    function slotsFor(monitor: HyprlandMonitor): var {
        const all = Hypr.workspaces.values.filter(w => w.id > 0 && inUse(w));
        const here = all.filter(w => w.monitor === monitor).map(w => w.id);
        const elsewhere = all.filter(w => w.monitor !== monitor).map(w => w.id);
        return PageList.slots(monitor?.activeWorkspace?.id ?? -1, GlobalConfig.bar.workspaces.shown, here, elsewhere, homeFor(monitor));
    }

    // Super+Tab's strip: slotsFor, then a "New page" card when none of them is free (the lowest free id); never
    // for a monitor with its own workspaces (it has its five)
    function spacesFor(monitor: HyprlandMonitor): var {
        const list = slotsFor(monitor);
        if (homeFor(monitor).length > 0)
            return list;
        const free = PageList.emptySlot(Hypr.workspaces.values.filter(w => inUse(w)).map(w => w.id));
        return list.includes(free) || list.some(id => !Hypr.workspaces.values.some(w => w.id === id && inUse(w))) ? list : list.concat([free]);
    }

    // the page to the left (dir -1) / right (+1) of the current one on this monitor, -1 at the ends
    function besideCurrent(monitor: HyprlandMonitor, dir: int): int {
        const order = slotsFor(monitor);
        const i = order.indexOf(monitor?.activeWorkspace?.id ?? -1);
        const j = i + dir;
        return i >= 0 && j >= 0 && j < order.length ? order[j] : -1;
    }

    // remove a page (the strip's x): its windows join the page to its left (else right), like closing a macOS space
    function removePage(monitor: HyprlandMonitor, wsId: int): void {
        // to a page that's in use: an empty slot beside it would just get them back
        const used = Hypr.workspaces.values.filter(w => w.monitor === monitor && w.id > 0 && inUse(w)).map(w => w.id);
        const to = PageList.neighbour(PageList.spaces(used, monitor?.activeWorkspace?.id ?? -1), wsId);
        if (to < 0)
            return;
        if (monitor?.activeWorkspace?.id === wsId)
            goTo(to);
        for (const t of Hypr.toplevels.values.filter(t => t.workspace?.id === wsId))
            moveWindow(t.address, to, monitor);
    }

    readonly property bool canReorder: Hypr.usingLua

    // A card dragged from page `fromId`'s spot to page `toId`'s. Linked monitors (both its own workspaces): the
    // windows move, through hypr-user.lua's tsukiyo_pages_move (both screens' halves while linked); returns true.
    // Else the pages swap ids (reorderPages); returns false.
    function movePage(monitor: HyprlandMonitor, fromId: int, toId: int): bool {
        const home = homeFor(monitor);
        const a = home.indexOf(fromId), b = home.indexOf(toId);
        if (a < 0 || b < 0 || !Hypr.usingLua)
            return false;
        Hypr.extras.message(`eval tsukiyo_pages_move(${a + 1}, ${b + 1}, "${monitor.name}")`);
        refreshSoon.restart();
        return true;
    }

    // the strip's cards dragged into a new order: the pages swap ids so their numbers (and Super+1..0) follow it.
    // Renamed through spare ids (1000+), as two workspaces can't share an id.
    function reorderPages(order: var): void {
        // an empty slot has no workspace to rename: its spot just ends up with a different (free) number
        const renames = PageList.renumber(order).filter(([from]) => Hypr.workspaces.values.some(w => w.id === from));
        // only Lua Hyprland can change a workspace's id (the old dispatchers rename, which isn't the same)
        if (renames.length === 0 || !Hypr.usingLua)
            return;
        const ren = (from, to) => Hypr.dispatch(`hl.dsp.workspace.change_id({ workspace = "${from}", id = ${to} })`);
        renames.forEach(([from], i) => ren(from, 1000 + i));
        renames.forEach(([, to], i) => ren(1000 + i, to));
        const map = new Map(renames);
        history = history.map(id => map.get(id) ?? id);
        refreshSoon.restart();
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
            } else if (mon && ShellState.forScreen(over)?.pages) {
                // a spread: the page it shows (the window's own page, unless spring-loading opened another)
                target = shownPage(over);
            }
        }
        // spring-loading: held over another existing page's card, that page opens under the pointer
        const springable = onCard && target !== shownPage(over) && Hypr.workspaces.values.some(w => w.id === target);
        if (!springable)
            spring.stop();
        else if (!spring.running || spring.target !== target) {
            spring.target = target;
            spring.restart();
        }
        dropTarget = target;
        dropOnCard = onCard;
        dropScreen = target > 0 ? over : null;
    }

    // Spring-loading only changes the page the spread shows: switching Hyprland's workspace while the button is
    // held makes Hyprland end the shell's pointer grab, which would drop the drag. The real switch follows on
    // release (endDrag / cancelDrag), as on macOS, where you stay on the space you sprang into.
    property ShellScreen springScreen: null
    property int springPage: -1

    // the page a screen's spread shows
    function shownPage(screen: ShellScreen): int {
        if (screen && screen === springScreen && springPage > 0)
            return springPage;
        return Hypr.monitorFor(screen)?.activeWorkspace?.id ?? -1;
    }

    function settleSpring(): void {
        const page = springPage;
        springScreen = null;
        springPage = -1;
        if (page > 0)
            goTo(page);
    }

    Timer {
        id: spring

        property int target: -1

        interval: 650
        onTriggered: {
            if (root.dragWindow && root.dropOnCard && root.dropTarget === target) {
                root.springScreen = root.dropScreen;
                root.springPage = target;
            }
        }
    }

    // window positions (lastIpcObject) and renamed workspaces only show after a refresh
    Timer {
        id: refreshSoon

        interval: 120
        onTriggered: {
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    function cancelDrag(): void {
        spring.stop();
        settleSpring();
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
        const moves = t && target > 0 && target !== t.workspace?.id;
        // move first, then (cancelDrag) switch to a page spring-loading opened
        if (moves) {
            moveWindow(t.address, target, screen ? Hypr.monitorFor(screen) : null);
            refreshSoon.restart();
        }
        cancelDrag();
        return moves;
    }

    Process {
        id: readRules

        command: ["hyprctl", "workspacerules", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                try {
                    for (const r of JSON.parse(text))
                        if (r.enabled !== false && r.monitor && /^[0-9]+$/.test(r.workspaceString ?? ""))
                            map[Number(r.workspaceString)] = r.monitor;
                } catch (e) {}
                root.ruleMonitors = map;
            }
        }
    }

    Connections {
        target: Hyprland

        function onFocusedWorkspaceChanged(): void {
            root.noteFocus();
        }

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "configreloaded")
                readRules.running = true;
        }
    }

    Component.onCompleted: {
        noteFocus();
        readRules.running = true;
    }
}
