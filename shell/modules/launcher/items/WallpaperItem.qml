import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Models
import qs.components
import qs.components.effects
import qs.components.images
import qs.services

Item {
    id: root

    required property var modelData // FileSystemEntry, or a WallMeta entry (same path / relativePath)
    required property ScreenState screenState

    // tsukiyo: right-click opens the strip's panel for this wallpaper (ScenePanel: favourite, delete, a scene's settings)
    readonly property bool hasPanel: ["static", "video", "we"].includes(modelData.type ?? "static")
    readonly property bool panelFor: WallScene.panelOpen && !!WallScene.target && WallScene.target.path === modelData.path

    scale: 0.5
    opacity: 0
    z: PathView.z ?? 0 // qmllint disable missing-property

    Component.onCompleted: {
        scale = Qt.binding(() => PathView.isCurrentItem ? 1 : PathView.onPath ? 0.8 : 0);
        opacity = Qt.binding(() => PathView.onPath ? 1 : 0);
    }

    implicitWidth: image.width + Tokens.padding.medium * 2
    implicitHeight: image.height + label.height + Tokens.spacing.extraSmall + Tokens.padding.large + Tokens.padding.medium

    StateLayer {
        radius: Tokens.rounding.large
        onClicked: {
            if (root.modelData.type)
                WallMeta.apply(root.modelData);
            else
                Wallpapers.setWallpaper(root.modelData.path);
            root.screenState.launcher = false;
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: {
            if (root.hasPanel)
                WallScene.openFor(root.modelData);
        }
    }

    Elevation {
        anchors.fill: image
        radius: image.radius
        opacity: root.PathView.isCurrentItem ? 1 : 0
        level: 4

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    StyledClippingRect {
        id: image

        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.padding.large
        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.large

        implicitWidth: Tokens.sizes.launcher.wallpaperWidth
        implicitHeight: implicitWidth / 16 * 9

        MaterialIcon {
            anchors.centerIn: parent
            text: "image"
            color: Colours.tPalette.m3outline
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(2).weight(Font.DemiBold).build()
        }

        // a video / scene: its full-size still once wallfx has it (WallMeta.still), the thumbnail until then
        CachingImage {
            anchors.fill: parent
            path: WallMeta.still(root.modelData) || root.modelData.path
            smooth: !root.PathView.view.moving
            sourceSize: {
                const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
                return Qt.size(image.implicitWidth * dpr, image.implicitHeight * dpr);
            }
        }

        StyledRect {
            visible: (root.modelData.type ?? "static") !== "static" || (root.modelData.favourite ?? false)
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Tokens.padding.small
            implicitWidth: badgeRow.implicitWidth + Tokens.padding.small * 2
            implicitHeight: badgeRow.implicitHeight + Tokens.padding.small
            radius: Tokens.rounding.full
            color: Colours.tPalette.m3surfaceContainer

            Row {
                id: badgeRow

                anchors.centerIn: parent
                spacing: Tokens.spacing.extraSmall

                MaterialIcon {
                    visible: root.modelData.favourite ?? false
                    text: "favorite"
                    fill: 1
                    color: Colours.palette.m3primary
                }
                MaterialIcon {
                    visible: (root.modelData.type ?? "static") !== "static"
                    text: root.modelData.type === "we" ? "animation" : "play_circle"
                    color: Colours.palette.m3primary
                }
            }
        }
        // its panel is open
        StyledRect {
            anchors.fill: parent
            color: "transparent"
            radius: image.radius
            border.width: 3
            border.color: Colours.palette.m3primary
            opacity: root.panelFor ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    StyledText {
        id: label

        anchors.top: image.bottom
        anchors.topMargin: Tokens.spacing.extraSmall
        anchors.horizontalCenter: parent.horizontalCenter

        width: image.width - Tokens.padding.medium * 2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        renderType: Text.QtRendering
        text: root.modelData.relativePath
        font: Tokens.font.label.medium
    }

    Behavior on scale {
        Anim {}
    }

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
