pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

// The `tm` (theme-mode) controls as buttons. Nothing here keeps its own state: every control reads what `tm`
// itself writes (scheme.json via Colours, shell.json via GlobalConfig, the wooting-sync state file), so it also
// follows Super+Shift+T, a terminal `tm`, and smart mode.
StyledRect {
    id: root

    readonly property bool mono: Colours.variant === "monochrome"
    property bool keyboardSync: true // wooting-sync: file says "off", anything else (or no file) = on

    function tm(args: list<string>): void {
        Quickshell.execDetached(["tm"].concat(args));
    }

    implicitHeight: layout.implicitHeight + Tokens.padding.extraLargeIncreased

    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Paths.home}/.local/state`}/tsukiyo/wooting-sync`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.keyboardSync = text().trim() !== "off"
        onLoadFailed: root.keyboardSync = true
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledText {
            text: Tr.tr("Theme")
            font: Tokens.font.body.medium
        }

        ButtonRow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            ThemeButton {
                icon: "light_mode"
                text: Tr.tr("Light")
                checked: Colours.light
                onClicked: if (!Colours.light) root.tm(["mode", "light"])
            }
            ThemeButton {
                icon: "dark_mode"
                text: Tr.tr("Dark")
                checked: !Colours.light
                onClicked: if (Colours.light) root.tm(["mode", "dark"])
            }
        }

        ButtonRow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            ThemeButton {
                icon: "palette"
                text: Tr.tr("Wallpaper")
                checked: !root.mono
                onClicked: if (root.mono) root.tm(["wallpaper"])
            }
            ThemeButton {
                icon: "contrast"
                text: Tr.tr("Mono")
                checked: root.mono
                onClicked: if (!root.mono) root.tm(["mono"])
            }
        }

        SwitchRow {
            label: Tr.tr("Auto light/dark")
            hint: Tr.tr("A new wallpaper picks light or dark")
            checked: GlobalConfig.services.smartScheme
            onToggled: GlobalConfig.services.smartScheme = checked
        }

        SwitchRow {
            label: Tr.tr("Keyboard RGB")
            hint: Tr.tr("Wooting lighting follows the theme")
            checked: root.keyboardSync
            onToggled: {
                root.keyboardSync = checked;
                root.tm(["wooting", checked ? "on" : "off"]);
            }
        }
    }

    component ThemeButton: IconTextButton {
        inactiveColour: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)
        inactiveOnColour: Colours.palette.m3onSurface
        fillWidth: true
        isToggle: true
        isRound: true
        shapeMorph: true
        font: Tokens.font.body.medium
        horizontalPadding: Tokens.padding.large
        verticalPadding: Tokens.padding.medium
    }

    component SwitchRow: RowLayout {
        id: row

        property string label
        property string hint
        property alias checked: toggle.checked

        signal toggled

        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: row.label
                font: Tokens.font.body.medium
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: row.hint
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }
        }

        StyledSwitch {
            id: toggle

            onToggled: row.toggled()
        }
    }
}
