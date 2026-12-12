pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// tsukiyo: the two monitors' linked workspaces (hypr/hypr-user.lua: the main screen 1-5, the side screen 6-10,
// pairs switch together). Hyprland owns the state (Super+K, the flag file below); the shell shows it (the bar's
// link icon, the quick toggle) and toggles it through `hyprctl eval`. hypr-user.lua calls `refresh` over IPC
// after every toggle.
Singleton {
    id: root

    // Hyprland's rules give the monitors their own workspaces: there is something to link
    readonly property bool available: Hypr.usingLua && Object.keys(PageSwitcher.ruleMonitors).length > 0
    property bool linked: true

    function toggle(): void {
        Hypr.extras.message("eval toggle_workspace_link()");
    }

    function refresh(): void {
        check.running = true;
    }

    Process {
        id: check

        // hypr-user.lua's UNLINKED_FLAG
        command: ["sh", "-c", "test -e \"$HOME/.cache/tsukiyo-workspaces-unlinked\" && echo unlinked || echo linked"]
        stdout: StdioCollector {
            onStreamFinished: root.linked = text.trim() !== "unlinked"
        }
    }

    IpcHandler {
        function isLinked(): bool {
            return root.linked;
        }

        function toggle(): void {
            root.toggle();
        }

        function refresh(): void {
            root.refresh();
        }

        target: "workspaceLink"
    }

    Component.onCompleted: refresh()
}
