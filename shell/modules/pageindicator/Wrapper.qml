pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

// tsukiyo: switching pages on a screen without the bar grows a small drawer out of the frame for a moment (like the
// dashboard or the page switcher): one dot per page, the current one wide, and "Page N". Lives in
// drawers/Panels.qml, its background is a PanelBg in drawers/ContentWindow.qml; it takes no input.
// Options in ~/.config/caelestia/tsukiyo.json (TsukiyoConfig.pageIndicator): which screens, only while the monitors'
// workspaces are unlinked or always, which edge (top / bottom, -left / -right), how long.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState

    readonly property var cfg: TsukiyoConfig.pageIndicator
    readonly property string pos: String(cfg.position ?? "top")
    readonly property bool atBottom: pos.startsWith("bottom")
    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property int wsId: monitor?.activeWorkspace?.id ?? -1
    readonly property var pages: {
        const home = PageSwitcher.homeFor(monitor);
        return home.length > 0 ? home : PageSwitcher.slotsFor(monitor);
    }

    property bool shown
    property bool ready     // not on startup: only real switches
    property real offsetScale: shown ? 0 : 1

    function wanted(): bool {
        if (!cfg.enabled || screenState.pages || screenState.dashboard)
            return false;
        if (cfg.show !== "always" && WorkspaceLink.linked)
            return false;
        const s = cfg.screens;
        if (Array.isArray(s))
            return s.includes(screen.name);
        if (s === "all")
            return true;
        return Strings.testRegexList(GlobalConfig.bar.excludedScreens, screen.name);   // "withoutBar"
    }

    visible: offsetScale < 1
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    opacity: 1 - offsetScale

    // the edge it grows from, and where along it (the unset side centres it)
    anchors.top: !atBottom && parent ? parent.top : undefined
    anchors.bottom: atBottom && parent ? parent.bottom : undefined
    anchors.horizontalCenter: !pos.endsWith("left") && !pos.endsWith("right") && parent ? parent.horizontalCenter : undefined
    anchors.left: pos.endsWith("left") && parent ? parent.left : undefined
    anchors.right: pos.endsWith("right") && parent ? parent.right : undefined
    anchors.leftMargin: Tokens.rounding.extraLarge * 2
    anchors.rightMargin: Tokens.rounding.extraLarge * 2
    anchors.topMargin: (-implicitHeight - 5) * offsetScale
    anchors.bottomMargin: (-implicitHeight - 5) * offsetScale

    onWsIdChanged: {
        if (!ready || wsId <= 0 || !wanted())
            return;
        shown = true;
        hide.interval = Math.max(300, Number(cfg.duration) || 1200);
        hide.restart();
    }

    // the page switcher or the dashboard takes the same edge
    Connections {
        target: root.screenState

        function onPagesChanged(): void {
            if (root.screenState.pages)
                root.shown = false;
        }

        function onDashboardChanged(): void {
            if (root.screenState.dashboard)
                root.shown = false;
        }
    }

    Behavior on offsetScale {
        Anim {}
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: root.ready = true
    }

    Timer {
        id: hide

        onTriggered: root.shown = false
    }

    Item {
        id: content

        implicitWidth: row.implicitWidth + Tokens.padding.large * 3
        implicitHeight: row.implicitHeight + Tokens.padding.large * 2

        Row {
            id: row

            anchors.centerIn: parent
            spacing: Tokens.spacing.medium

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacing.small

                Repeater {
                    model: root.pages

                    StyledRect {
                        required property int modelData
                        readonly property bool current: modelData === root.wsId

                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: current ? 22 : 8
                        implicitHeight: 8
                        radius: 4
                        color: current ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurfaceVariant, PageSwitcher.windowsOn(modelData).length > 0 ? 0.6 : 0.25)

                        Behavior on implicitWidth {
                            Anim {}
                        }
                    }
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: `Page ${PageSwitcher.labelFor(root.monitor, root.wsId)}`
                color: Colours.palette.m3onSurface
                font: Tokens.font.body.medium
            }
        }
    }
}
