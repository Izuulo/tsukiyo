import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.components.misc
import qs.services
import qs.modules.nexus
import "../utils/scripts/pages.js" as PageList

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Hypr.focusedWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false

    // tsukiyo: page switcher (modules/pages). Alt+Tab opens it / steps; releasing Alt commits.
    function stepPages(dir: int): void {
        const mon = Hypr.focusedMonitor;
        const pages = PageSwitcher.pagesFor(mon);
        const real = pages.length - 1;
        if (root.hasFullscreen) {
            // no strip over fullscreen: flip straight to the previous (Shift: least recent) page
            if (real > 1)
                PageSwitcher.goTo(pages[PageList.openIndex(real, dir)]);
            return;
        }
        const s = ShellState.forActive();
        if (!s)
            return;
        if (!s.pages) {
            s.pagesSticky = false;
            s.pagesIndex = PageList.openIndex(real, dir);
            s.pages = true;
            return;
        }
        // Alt+Tab over the sticky strip: it becomes an Alt+Tab strip, so releasing Alt commits
        s.pagesSticky = false;
        s.pagesIndex = PageList.step(s.pagesIndex, pages.length, dir);
    }

    // Alt released: go to the selected page on whichever screen has the (non-sticky) strip open.
    // Called from both the press and release events of the shortcut; the first call closes the strip, so the second is a no-op.
    function commitPages(): void {
        for (const screen of Quickshell.screens) {
            const s = ShellState.forScreen(screen);
            if (!s || !s.pages || s.pagesSticky)
                continue;
            const mon = Hypr.monitorFor(screen);
            const id = PageSwitcher.pagesFor(mon)[s.pagesIndex];
            s.pages = false;
            if (id !== undefined && id !== mon?.activeWorkspace?.id)
                PageSwitcher.goTo(id);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted && !root.hasFullscreen) {
                const screenState = ShellState.forActive();
                screenState.launcher = !screenState.launcher;
            }
            root.launcherInterrupted = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.sidebar = !screenState.sidebar;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesNext"
        description: "Page switcher: open / next page"
        onPressed: root.stepPages(1)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesPrev"
        description: "Page switcher: open / previous page"
        onPressed: root.stepPages(-1)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesCommit"
        description: "Page switcher: go to the selected page (Alt released)"
        onPressed: root.commitPages()
        onReleased: root.commitPages()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesToggle"
        description: "Page switcher: open to drag windows between pages"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const s = ShellState.forActive();
            if (!s)
                return;
            if (s.pages && s.pagesSticky) {
                s.pages = false;
                return;
            }
            s.pagesSticky = true;
            s.pagesIndex = 0;
            s.pages = true;
        }
    }

    // Izuulo/caelestia: Alt+X (hypr-user.lua) opens the launcher already on `>wallpaper ` (our skwd-backed strip);
    // pressed again it closes. `launcher open ">calc "` prefills any text.
    IpcHandler {
        function open(text: string): void {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (!screenState)
                return;
            ShellState.launcherPrefill = text;
            screenState.launcher = true;
        }

        function wallpaper(): void {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (!screenState)
                return;
            if (screenState.launcher) {
                screenState.launcher = false;
                return;
            }
            ShellState.launcherPrefill = `${GlobalConfig.launcher.actionPrefix}wallpaper `;
            screenState.launcher = true;
        }

        target: "launcher"
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                const screenState = ShellState.forActive();
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        target: "nexus"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
