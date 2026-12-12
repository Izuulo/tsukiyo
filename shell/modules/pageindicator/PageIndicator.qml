pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.services
import qs.utils

// tsukiyo: switching pages on a screen without the bar shows a small pill there for a moment: one dot per page
// (the current one wide) and "Page N". Options in ~/.config/caelestia/tsukiyo.json (TsukiyoConfig.pageIndicator):
// which screens, only while the monitors' workspaces are unlinked or always, where on the screen, how long.
Scope {
    id: root

    readonly property var cfg: TsukiyoConfig.pageIndicator

    function wanted(screen: ShellScreen): bool {
        if (!cfg.enabled)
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

    Variants {
        model: Screens.screens

        StyledWindow {
            id: win

            required property ShellScreen modelData
            readonly property HyprlandMonitor monitor: Hypr.monitorFor(modelData)
            readonly property int wsId: monitor?.activeWorkspace?.id ?? -1
            readonly property var pages: {
                const home = PageSwitcher.homeFor(monitor);
                return home.length > 0 ? home : PageSwitcher.slotsFor(monitor);
            }
            readonly property string pos: String(root.cfg.position ?? "top")
            readonly property real margin: 24     // a plain number: the window itself has no screen tokens
            property bool shown
            property bool ready     // not on startup: only real switches

            screen: modelData
            name: "pageindicator"
            visible: shown || pill.opacity > 0
            implicitWidth: pill.implicitWidth
            implicitHeight: pill.implicitHeight
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            // the unanchored axis centres it
            anchors.top: pos.startsWith("top")
            anchors.bottom: pos.startsWith("bottom")
            anchors.left: pos.endsWith("left")
            anchors.right: pos.endsWith("right")
            margins.top: margin
            margins.bottom: margin
            margins.left: margin
            margins.right: margin

            onWsIdChanged: {
                if (!ready || wsId <= 0 || !root.wanted(modelData))
                    return;
                shown = true;
                hide.interval = Math.max(300, Number(root.cfg.duration) || 1200);
                hide.restart();
            }

            Timer {
                interval: 1500
                running: true
                onTriggered: win.ready = true
            }

            Timer {
                id: hide

                onTriggered: win.shown = false
            }

            StyledRect {
                id: pill

                implicitWidth: row.implicitWidth + Tokens.padding.large * 2
                implicitHeight: row.implicitHeight + Tokens.padding.medium * 2
                radius: height / 2
                color: Colours.tPalette.m3surfaceContainer
                opacity: win.shown ? 1 : 0
                scale: win.shown ? 1 : 0.85

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }

                Behavior on scale {
                    Anim {}
                }

                Row {
                    id: row

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.medium

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: win.pages

                            StyledRect {
                                required property int modelData
                                readonly property bool current: modelData === win.wsId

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
                        text: `Page ${PageSwitcher.labelFor(win.monitor, win.wsId)}`
                        color: Colours.palette.m3onSurface
                        font: Tokens.font.body.medium
                    }
                }
            }
        }
    }
}
