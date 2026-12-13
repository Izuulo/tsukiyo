pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property var content
    required property ScreenState screenState
    required property var panels
    required property real maxHeight
    required property SearchBar search
    required property int padding
    required property int rounding

    readonly property bool showDownloads: search.text.startsWith(`${GlobalConfig.launcher.actionPrefix}download `)
    readonly property bool showWallpapers: search.text.startsWith(`${GlobalConfig.launcher.actionPrefix}wallpaper `)
    // A Spotlight face is open (a "Panels" row, a bare `~`, or `qs ipc call spotlight face <id>`): the drawer shows it instead of a list
    readonly property bool showFace: Spotlight.ready && Spotlight.engine.face !== ""
    readonly property var currentList: showDownloads ? null : showWallpapers ? wallpaperList.item : showFace ? null : appList.item // Can be either ListView or PathView, so can't type properly
    property string animState: showDownloads ? "download" : showWallpapers ? "wallpapers" : showFace ? "face" : "apps"
    readonly property ShellScreen screen: (QsWindow.window as QsWindow)?.screen ?? null

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom

    clip: true
    state: animState

    states: [
        State {
            name: "apps"

            PropertyChanges {
                root.implicitWidth: root.Tokens.sizes.launcher.itemWidth
                root.implicitHeight: Math.min(root.maxHeight, appList.implicitHeight > 0 ? appList.implicitHeight : empty.implicitHeight)
                appList.active: true
            }

            AnchorChanges {
                anchors.left: root.parent.left
                anchors.right: root.parent.right
            }
        },
        State {
            name: "wallpapers"

            PropertyChanges {
                root.implicitWidth: Math.max(root.Tokens.sizes.launcher.itemWidth * 1.2, wallpaperList.implicitWidth, (filters.item?.implicitWidth ?? 0) + root.Tokens.padding.large * 2)
                root.implicitHeight: root.Tokens.sizes.launcher.wallpaperHeight + (filters.active ? filters.implicitHeight + root.Tokens.padding.medium : 0) + sceneArea.targetHeight
                wallpaperList.active: true
                filters.active: WallMeta.available
            }
        },
        State {
            name: "face"

            // The drawer grows to the face's size (Spotlight's Panel does the same: at least the list's width). The face
            // is full-bleed: it covers the drawer's padding on the top, left and right (faceLoader's negative margins), so
            // its hero art reaches the drawer's edges; that is why the size is the face's minus that padding and clip is off.
            PropertyChanges {
                root.implicitWidth: Math.max(root.Tokens.sizes.launcher.itemWidth, faceLoader.implicitWidth - root.padding * 2)
                root.implicitHeight: Math.min(root.maxHeight, faceLoader.implicitHeight - root.padding)
                root.clip: false
                faceLoader.active: true
            }
        },
        State {
            name: "download"

            // Izuulo/caelestia: the download window rises to most of the screen (the drawer's size Behaviors animate it)
            PropertyChanges {
                root.implicitWidth: Math.min((root.screen?.width ?? 1600) * 0.7, 1400)
                root.implicitHeight: Math.min(root.maxHeight, Math.round((root.screen?.height ?? 900) * 0.8))
                downloadLoader.active: true
            }
        }
    ]

    Behavior on animState {
        SequentialAnimation {
            Anim {
                target: root
                property: "opacity"
                from: 1
                to: 0
                type: Anim.DefaultEffects
            }
            PropertyAction {}
            Anim {
                target: root
                property: "opacity"
                from: 0
                to: 1
                type: Anim.DefaultEffects
            }
        }
    }

    Loader {
        id: appList

        active: false

        anchors.fill: parent

        sourceComponent: AppList {
            objectName: "launcherAppList"

            search: root.search
            screenState: root.screenState
        }
    }

    Loader {
        id: faceLoader

        active: false

        anchors.fill: parent
        anchors.topMargin: -root.padding
        anchors.leftMargin: -root.padding
        anchors.rightMargin: -root.padding

        sourceComponent: SpotlightFace {
            rounding: root.rounding
        }
    }

    Loader {
        id: downloadLoader

        active: false

        anchors.fill: parent

        sourceComponent: DownloadBrowser {
            screenState: root.screenState
            onCloseRequested: {
                root.search.text = `${GlobalConfig.launcher.actionPrefix}wallpaper `;
                root.search.forceActiveFocus();
            }
        }
    }

    Loader {
        id: filters

        active: false

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large

        sourceComponent: WallpaperFilters {
            sceneOpen: WallScene.panelOpen
            onSceneRequested: WallScene.openPlaying()
            onDownloadRequested: root.search.text = `${GlobalConfig.launcher.actionPrefix}download `
            onFolderRequested: {
                Quickshell.execDetached(["xdg-open", Paths.wallsdir]);
                root.screenState.launcher = false;
            }
            // tsukiyo: the full-screen picker (skwd-wall minimal UI) in its last view; it hides this shell's frame
            // while open (Hypr.wallPickerOpen) and its "Caelestia" view brings this strip back
            onViewsRequested: {
                root.screenState.launcher = false;
                Quickshell.execDetached(["skwd", "wall", "show"]);
            }
        }
    }

    // tsukiyo: the wallpaper panel (ScenePanel.qml) unfolds between the filters and the strip: it grows with the drawer
    // (same animation, so the strip slides down in step) and fades in; closing folds it away the same way.
    Item {
        id: sceneArea

        readonly property bool open: WallScene.panelOpen && root.showWallpapers && (!!WallScene.target || WallScene.active)
        readonly property real targetHeight: open && scenePanel.item ? scenePanel.item.implicitHeight + root.Tokens.padding.medium : 0

        anchors.top: filters.active ? filters.bottom : parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.Tokens.padding.large
        anchors.rightMargin: root.Tokens.padding.large

        height: targetHeight
        clip: true

        Behavior on height {
            enabled: root.screenState.launcher

            Anim {}
        }

        Loader {
            id: scenePanel

            active: sceneArea.open || sceneArea.height > 0.5

            y: root.Tokens.padding.medium + (sceneArea.open ? 0 : -root.Tokens.padding.large)
            width: parent.width
            opacity: sceneArea.open ? 1 : 0

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on y {
                Anim {}
            }

            sourceComponent: ScenePanel {
                maxHeight: Math.max(160, root.maxHeight - root.Tokens.sizes.launcher.wallpaperHeight - (filters.active ? filters.implicitHeight : 0) - root.Tokens.padding.medium * 3)
            }
        }
    }

    Loader {
        id: wallpaperList

        asynchronous: true
        active: false

        anchors.top: sceneArea.bottom
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter

        sourceComponent: WallpaperList {
            objectName: "launcherWallpaperList"

            search: root.search
            screenState: root.screenState
            panels: root.panels
            content: root.content
        }
    }

    // tsukiyo: the Scene panel closes with the strip
    onShowWallpapersChanged: {
        if (!showWallpapers)
            WallScene.panelOpen = false;
    }

    Row {
        id: empty

        opacity: root.currentList?.count === 0 ? 1 : 0
        scale: root.currentList?.count === 0 ? 1 : 0.5

        spacing: Tokens.spacing.medium
        padding: Tokens.padding.large

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter

        MaterialIcon {
            text: root.state === "wallpapers" ? "wallpaper_slideshow" : "manage_search"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.extraLarge

            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                text: root.state === "wallpapers" ? Tr.tr("No wallpapers found") : Tr.tr("No results")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.builders.large.weight(Font.Medium).build()
            }

            StyledText {
                text: root.state === "wallpapers" && Wallpapers.list.length === 0 ? Tr.tr("Try putting some wallpapers in %1").arg(Paths.shortenHome(Paths.wallsdir)) : Tr.tr("Try searching for something else")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    Behavior on implicitWidth {
        enabled: root.screenState.launcher

        Anim {}
    }

    Behavior on implicitHeight {
        enabled: root.screenState.launcher

        Anim {}
    }
}
