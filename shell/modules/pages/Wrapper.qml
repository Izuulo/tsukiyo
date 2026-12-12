pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components

// tsukiyo: the page switcher drawer. Grows out of the top edge like the dashboard (they never show together:
// drawers/Interactions.qml). Alt+Tab / Super+Tab: modules/Shortcuts.qml.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState

    readonly property bool shouldBeActive: screenState.pages
    property real offsetScale: shouldBeActive ? 0 : 1

    visible: offsetScale < 1
    anchors.topMargin: (-implicitHeight - 5) * offsetScale
    implicitHeight: content.implicitHeight
    implicitWidth: content.implicitWidth || 600
    opacity: 1 - offsetScale

    Behavior on offsetScale {
        Anim {}
    }

    Behavior on implicitWidth {
        Anim {}
    }

    Loader {
        id: content

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        focus: true

        active: root.shouldBeActive || root.visible

        sourceComponent: Content {
            screen: root.screen
            screenState: root.screenState
        }
    }

    // Alt+Tab mode: if the Alt release never reaches the shell, close after 5 s without a step
    Timer {
        id: giveUp

        running: root.screenState.pages && !root.screenState.pagesSticky
        interval: 5000
        onTriggered: root.screenState.pages = false
    }

    Connections {
        target: root.screenState

        function onPagesIndexChanged(): void {
            giveUp.restart();
        }
    }
}
