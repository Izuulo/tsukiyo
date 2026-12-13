pragma ComponentBehavior: Bound

// Izuulo/caelestia: the filter row above the >wallpaper strip: All / Still / Animated / Recent and the download button that
// opens the download window (`>download `). No hint text. Search does the rest: tags, names, colour names, fav.

import "items"
import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

Item {
    id: root

    readonly property var tabs: [
        {
            id: "all",
            label: Tr.tr("All")
        },
        {
            id: "static",
            label: Tr.tr("Still")
        },
        {
            id: "animated",
            label: Tr.tr("Animated")
        },
        {
            id: "recent",
            label: Tr.tr("Recent")
        }
    ]

    property bool sceneOpen // tsukiyo: the Scene panel is open (ContentList)

    signal downloadRequested
    signal folderRequested
    signal viewsRequested // tsukiyo: open the full-screen picker views (skwd-wall)
    signal sceneRequested

    implicitWidth: row.implicitWidth + Tokens.spacing.large + (scene.visible ? scene.implicitWidth + Tokens.spacing.small : 0) + views.implicitWidth + Tokens.spacing.small + folder.implicitWidth + Tokens.spacing.small + download.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacing.small

        Repeater {
            model: root.tabs

            FilterChip {
                required property var modelData

                on: WallMeta.tab === modelData.id
                label: modelData.label
                onClicked: WallMeta.tab = on && modelData.id !== "all" ? "all" : modelData.id
            }
        }
    }

    FilterChip {
        id: download

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        icon: "download"
        label: Tr.tr("Get more")
        onClicked: root.downloadRequested()
    }

    // tsukiyo: the Scene panel (ScenePanel.qml) for the video / Wallpaper Engine scene playing now
    FilterChip {
        id: scene

        visible: WallScene.active
        anchors.right: views.left
        anchors.rightMargin: Tokens.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        on: root.sceneOpen && !WallScene.target
        icon: WallScene.paused ? "pause_circle" : "tune"
        label: WallScene.playingWeId ? Tr.tr("Scene") : Tr.tr("Video") // what plays, not the card right-clicked
        onClicked: root.sceneRequested()
    }

    // tsukiyo: the full-screen views (coverflow, depth, hand, wall layouts ...), skwd-wall's minimal picker
    FilterChip {
        id: views

        anchors.right: folder.left
        anchors.rightMargin: Tokens.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        icon: "view_carousel"
        label: Tr.tr("Views")
        onClicked: root.viewsRequested()
    }

    // opens the wallpaper folder in the file manager
    FilterChip {
        id: folder

        anchors.right: download.left
        anchors.rightMargin: Tokens.spacing.small
        anchors.verticalCenter: parent.verticalCenter
        icon: "folder_open"
        label: Tr.tr("Open folder")
        onClicked: root.folderRequested()
    }

}
