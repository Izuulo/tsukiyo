pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services
import "../../utils/scripts/pages.js" as PageList

// tsukiyo: Mission Control for the sticky page switcher (Super+Tab), after yomichi's overview Spread. The current
// page's windows glide from where they really are into a spread below the strip. Click one = focus it. Drag one
// onto a page card (or the "New page" card) = move it there; dropped anywhere else it springs back. Click the
// empty space around them = close. Fills drawers/Panels; drawn over the strip so a dragged window shows above
// the cards.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property Item pages        // Pages.Wrapper (its strip takes the drops)
    required property real originX      // this item's top-left on the monitor
    required property real originY

    readonly property bool shown: screenState.pages && screenState.pagesSticky
    // 0 = every window sits on the real one, 1 = spread out
    property real p: shown ? 1 : 0

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property int wsId: monitor?.activeWorkspace?.id ?? -1
    readonly property var liveWins: shown ? PageSwitcher.spreadWindows(wsId) : []
    // held while closing, so the windows glide back instead of vanishing
    property var wins: []

    // the strip's bottom edge (its drawer is anchored to our top)
    readonly property real stripBottom: pages.implicitHeight
    readonly property real padX: Tokens.padding.large * 6
    readonly property real labelH: 30
    readonly property var area: ({
            x: padX,
            y: stripBottom + Tokens.padding.large * 3,
            w: Math.max(0, width - padX * 2),
            h: Math.max(0, height - stripBottom - Tokens.padding.large * 6)
        })
    readonly property var froms: wins.map(t => geom(t))
    readonly property var slots: PageList.spread(froms, area, Tokens.spacing.large * 2, labelH, 0.75)

    // a window's rect in this item's coordinates
    function geom(t: HyprlandToplevel): var {
        const o = t.lastIpcObject;
        const m = monitor?.lastIpcObject;
        return {
            x: (o.at?.[0] ?? 0) - (m?.x ?? 0) - originX,
            y: (o.at?.[1] ?? 0) - (m?.y ?? 0) - originY,
            w: o.size?.[0] ?? 0,
            h: o.size?.[1] ?? 0
        };
    }

    visible: shown || p > 0.001

    onLiveWinsChanged: {
        if (shown)
            wins = liveWins;
    }
    onShownChanged: {
        if (shown) {
            Hyprland.refreshToplevels();
            wins = liveWins;
        }
    }

    Behavior on p {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    // empty space below the strip: click = close
    MouseArea {
        x: 0
        y: root.stripBottom
        width: root.width
        height: Math.max(0, root.height - root.stripBottom)
        enabled: root.shown
        onClicked: root.screenState.pages = false
    }

    StyledText {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.stripBottom / 2
        visible: root.wins.length === 0
        opacity: 0.7 * root.p
        text: qsTr("No windows on this page")
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.title.medium
    }

    Repeater {
        model: ScriptModel {
            values: root.wins
        }

        SpreadWindow {
            required property var modelData
            required property int index

            toplevel: modelData
            spread: root
            from: root.froms[index] ?? root.geom(modelData)
            to: root.slots[index] ?? from
        }
    }
}
