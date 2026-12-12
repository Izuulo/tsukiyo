pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../utils/scripts/pages.js" as PageList

// tsukiyo: workspace history and page lists for the Alt+Tab page switcher (modules/pages, modules/Shortcuts.qml).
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

    function goTo(wsId: int): void {
        Hypr.focusWorkspace(wsId);
    }

    function moveWindow(address: string, wsId: int): void {
        const addr = "0x" + String(address).replace(/^0x/, "");
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.window.move({ workspace = ${wsId}, window = "address:${addr}", follow = false })` : `movetoworkspacesilent ${wsId},address:${addr}`);
    }

    Connections {
        target: Hyprland

        function onFocusedWorkspaceChanged(): void {
            root.noteFocus();
        }
    }

    Component.onCompleted: noteFocus()
}
