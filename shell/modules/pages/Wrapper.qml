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

    // Alt+Tab shows the strip only once Alt has been held a moment, so a quick tap flips pages without a flash.
    // Super+Tab (sticky) shows it straight away.
    property bool revealed
    readonly property bool shouldBeActive: screenState.pages && (screenState.pagesSticky || revealed)
    property real offsetScale: shouldBeActive ? 0 : 1
    readonly property Item strip: content.item  // Content, while loaded (Spread drops onto its cards)

    visible: offsetScale < 1
    anchors.topMargin: (-implicitHeight - 5) * offsetScale
    implicitHeight: content.implicitHeight
    // last real width: the strip opens at it instead of morphing from a default (page-count changes still animate)
    property real lastWidth: 600
    implicitWidth: content.implicitWidth || lastWidth
    opacity: 1 - offsetScale

    onImplicitWidthChanged: {
        if (content.implicitWidth > 0)
            lastWidth = content.implicitWidth;
    }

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

    Timer {
        id: revealDelay

        interval: 150
        onTriggered: root.revealed = root.screenState.pages
    }

    Connections {
        target: root.screenState

        function onPagesChanged(): void {
            root.revealed = false;
            if (root.screenState.pages)
                revealDelay.restart();
            else
                revealDelay.stop();
        }

        function onPagesIndexChanged(): void {
            if (root.screenState.pages && !root.screenState.pagesSticky)
                giveUp.restart();
        }

        // a sticky strip never times out
        function onPagesStickyChanged(): void {
            if (root.screenState.pagesSticky)
                giveUp.stop();
        }
    }
}
