pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import qs.components
import qs.services
import "../../utils/scripts/pages.js" as PageList

// tsukiyo: Mission Control for the sticky page switcher (Super+Tab), after yomichi's overview Spread. The current
// page's windows glide from where they really are into a spread below the strip.
//   mouse:    click a window = focus it; drag it onto a page card (or "New page") = move it there, hold it over a
//             card a moment = that page opens under it (spring-loading) and the drop lands there; dropped anywhere
//             else it springs back. Click the empty space around them = close.
//   keyboard: arrows pick a window, Return focuses it, Space peeks at it enlarged, Ctrl+←/→ = the page to the
//             left/right (the spread slides, like macOS), Esc = close (or leave the peek).
// Fills drawers/Panels; drawn over the strip so a dragged window shows above the cards. Super+Tab opens it on every
// screen: a window dragged onto the other screen goes to that screen's card under the pointer, or to its current
// page when dropped on its spread.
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
    // the page to show: the monitor's, or one spring-loading opened mid-drag (PageSwitcher.shownPage)
    readonly property int wsId: PageSwitcher.springScreen === screen && PageSwitcher.springPage > 0 ? PageSwitcher.springPage : (monitor?.activeWorkspace?.id ?? -1)

    // Two layers that swap roles on a page switch: the one showing keeps its windows and slides out (so a window
    // being dragged out of it keeps its tile, and the drag), the other gets the new page and slides in.
    property int shownId: -1
    property var listA: []          // held while closing, so the windows glide back instead of vanishing
    property var listB: []
    property int cur: 0             // which layer shows the current page (0 = A)
    readonly property var wins: cur === 0 ? listA : listB
    readonly property var prevWins: cur === 0 ? listB : listA
    property int dir: 1             // +1: the new page comes in from the right
    property real slide: 1
    readonly property var liveWins: shown && shownId > 0 ? PageSwitcher.spreadWindows(shownId) : []

    // keyboard / hover selection (index into wins), the window under the pointer, and the Space peek
    property int sel: -1
    property int hoverIdx: -1
    property HyprlandToplevel peek: null

    // a window of the page that slid out is still being dragged: its tile can't draw itself, the ghost does
    readonly property bool dragInPrev: PageSwitcher.dragWindow !== null && PageSwitcher.dragFromSpread && PageSwitcher.dragScreen === screen && !wins.includes(PageSwitcher.dragWindow)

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
    readonly property var fromsA: listA.map(t => geom(t))
    readonly property var slotsA: layout(fromsA)
    readonly property var fromsB: listB.map(t => geom(t))
    readonly property var slotsB: layout(fromsB)
    readonly property var slots: cur === 0 ? slotsA : slotsB
    readonly property Item currentLayer: cur === 0 ? layerA : layerB

    function setWins(list: var): void {
        if (cur === 0)
            listA = list;
        else
            listB = list;
    }

    function layout(sizes: var): var {
        return PageList.spread(sizes, area, Tokens.spacing.large * 2, labelH, 0.75);
    }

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

    function focusAndClose(t: HyprlandToplevel): void {
        PageSwitcher.focusWindow(t.address);
        screenState.pages = false;
    }

    visible: shown || p > 0.001

    onLiveWinsChanged: {
        if (shown) {
            setWins(liveWins);
            if (sel >= wins.length)
                sel = wins.length - 1;
            if (peek && !wins.includes(peek))
                peek = null;
        }
    }
    onShownChanged: {
        if (shown) {
            slideAnim.stop();
            slide = 1;
            cur = 0;
            listB = [];
            shownId = wsId;
            sel = -1;
            peek = null;
            Hyprland.refreshToplevels();
            listA = liveWins;
            forceActiveFocus();
        } else {
            peek = null;
            PageSwitcher.closeSticky();     // closed here (Esc, a click): close it on the other screens too
        }
    }
    // the page changed while open (Ctrl+arrows, spring-loading, a click elsewhere): slide to it
    onWsIdChanged: {
        if (shown && shownId > 0 && wsId > 0 && wsId !== shownId) {
            dir = wsId > shownId ? 1 : -1;
            cur = 1 - cur;
            shownId = wsId;
            setWins(liveWins);
            sel = -1;
            hoverIdx = -1;
            peek = null;
            Qt.callLater(() => Hyprland.refreshToplevels());
            slideAnim.restart();
        } else if (!shown) {
            shownId = wsId;
        }
    }

    Keys.onPressed: event => {
        if (!shown)
            return;
        const k = event.key;
        if (k === Qt.Key_Escape) {
            if (peek)
                peek = null;
            else
                screenState.pages = false;
        } else if ((event.modifiers & Qt.ControlModifier) && (k === Qt.Key_Left || k === Qt.Key_Right)) {
            const to = PageSwitcher.besideCurrent(monitor, k === Qt.Key_Left ? -1 : 1);
            if (to > 0)
                PageSwitcher.goTo(to);
        } else if (k === Qt.Key_Left || k === Qt.Key_Right || k === Qt.Key_Up || k === Qt.Key_Down) {
            if (!peek) {
                const d = k === Qt.Key_Left ? "left" : k === Qt.Key_Right ? "right" : k === Qt.Key_Up ? "up" : "down";
                sel = PageList.nearest(slots, sel, d);
            }
        } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            const t = peek ?? wins[sel];
            if (t)
                focusAndClose(t);
        } else if (k === Qt.Key_Space) {
            peek = peek ? null : (wins[sel] ?? null);
        } else {
            return;
        }
        event.accepted = true;
    }

    // Super+Tab while Alt+Tab's strip was up turns it sticky without reopening: take the keyboard then too
    Connections {
        function onPagesStickyChanged(): void {
            if (root.shown)
                root.forceActiveFocus();
        }

        target: root.screenState
    }

    NumberAnimation {
        id: slideAnim

        target: root
        property: "slide"
        from: 0
        to: 1
        duration: 340
        easing.type: Easing.OutCubic
    }

    Behavior on p {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    // All pointer input below the strip: hover picks a window, click focuses it (or closes on empty space), a press
    // and pull drags it. One MouseArea for every window (rather than one each) because it never hides or moves:
    // a window's own handler lost its grab when spring-loading slid its page away mid-drag.
    MouseArea {
        id: pointer

        property Item held: null        // the tile pressed
        property point press
        property bool dragged           // this press became a drag: its release is no click

        function tileIndexAt(x: real, y: real): int {
            const s = root.slots;
            for (let i = 0; i < s.length; i++)
                if (x >= s[i].x && x <= s[i].x + s[i].w && y >= s[i].y && y <= s[i].y + s[i].h)
                    return i;
            return -1;
        }

        x: 0
        y: root.stripBottom
        width: root.width
        height: Math.max(0, root.height - root.stripBottom)
        enabled: root.shown && root.peek === null
        hoverEnabled: true
        cursorShape: held?.dragging ? Qt.ClosedHandCursor : root.hoverIdx >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPositionChanged: event => {
            if (!pressed) {
                const i = tileIndexAt(event.x + x, event.y + y);
                root.hoverIdx = i;
                if (i >= 0)
                    root.sel = i;
                return;
            }
            if (!held)
                return;
            const t = held.mapFromItem(pointer, event.x, event.y);
            if (!held.dragging) {
                if (Math.hypot(event.x - press.x, event.y - press.y) < 8)
                    return;
                const p0 = held.mapFromItem(pointer, press.x, press.y);
                held.startDrag(p0.x, p0.y);
                dragged = true;
            }
            held.moveDrag(t.x, t.y);
        }
        onPressed: event => {
            press = Qt.point(event.x, event.y);
            dragged = false;
            const i = tileIndexAt(event.x + x, event.y + y);
            held = i >= 0 ? root.currentLayer.tile(i) : null;
        }
        onReleased: {
            const t = held;
            held = null;
            if (t?.dragging)
                t.finishDrag();
        }
        onClicked: event => {
            if (dragged)
                return;
            const i = tileIndexAt(event.x + x, event.y + y);
            if (i >= 0 && root.wins[i])
                root.focusAndClose(root.wins[i]);
            else if (i < 0)
                root.screenState.pages = false;
        }
        onCanceled: {
            held?.abortDrag();
            held = null;
        }
        onExited: root.hoverIdx = -1
    }

    // layer A and B: the current page slides in, the other slides out (kept, offscreen, while one of its windows is
    // still being dragged: hiding it would drop the drag)
    SpreadLayer {
        id: layerA

        spread: root
        list: root.listA
        froms: root.fromsA
        slots: root.slotsA
        current: root.cur === 0
        x: current ? root.dir * root.width * (1 - root.slide) : -root.dir * root.width * root.slide
        visible: current || slideAnim.running || root.dragInPrev
    }

    SpreadLayer {
        id: layerB

        spread: root
        list: root.listB
        froms: root.fromsB
        slots: root.slotsB
        current: root.cur === 1
        x: current ? root.dir * root.width * (1 - root.slide) : -root.dir * root.width * root.slide
        visible: current || slideAnim.running || root.dragInPrev
    }

    // Space: the selected window, enlarged
    Item {
        id: peekView

        readonly property HyprlandToplevel win: root.peek
        property HyprlandToplevel last: null    // keeps the picture while the peek fades out
        readonly property var size: {
            const g = last ? root.geom(last) : {
                w: 16,
                h: 9
            };
            const k = Math.min(root.area.w * 0.9 / Math.max(1, g.w), root.area.h * 0.9 / Math.max(1, g.h), 1);
            return Qt.size(g.w * k, g.h * k);
        }

        anchors.fill: parent
        z: 50
        visible: opacity > 0.01
        opacity: win ? 1 : 0

        onWinChanged: {
            if (win)
                last = win;
        }

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        // click anywhere = back to the spread
        MouseArea {
            anchors.fill: parent
            enabled: root.peek !== null
            onClicked: root.peek = null
        }

        Rectangle {
            anchors.fill: parent
            color: Colours.palette.m3scrim
            opacity: 0.45
        }

        StyledClippingRect {
            id: peekFrame

            anchors.horizontalCenter: parent.horizontalCenter
            y: root.area.y + (root.area.h - height) / 2
            width: peekView.size.width
            height: peekView.size.height
            radius: Tokens.rounding.large
            color: "transparent"
            scale: root.peek ? 1 : 0.92

            Behavior on scale {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            WindowCapture {
                anchors.fill: parent
                toplevel: peekView.last
                live: peekView.visible
            }
        }

        StyledRect {
            anchors.horizontalCenter: peekFrame.horizontalCenter
            anchors.top: peekFrame.bottom
            anchors.topMargin: Tokens.spacing.medium
            width: Math.min(peekTitle.implicitWidth + Tokens.padding.large * 2, peekFrame.width)
            height: peekTitle.implicitHeight + Tokens.padding.small * 2
            radius: height / 2
            color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.95)

            StyledText {
                id: peekTitle

                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - Tokens.padding.large * 2)
                elide: Text.ElideRight
                text: peekView.last?.title || (peekView.last?.lastIpcObject?.class ?? "")
                color: Colours.palette.m3onSurface
            }
        }
    }

    // a dragged window drawn here when its own tile can't: a card's mini window, one from the other screen, or one
    // from the page that slid out
    Item {
        id: ghost

        readonly property HyprlandToplevel win: PageSwitcher.dragWindow
        readonly property bool on: win !== null && PageSwitcher.pointerScreen === root.screen && !(PageSwitcher.dragFromSpread && PageSwitcher.dragScreen === root.screen && !root.dragInPrev)
        readonly property bool here: PageSwitcher.dropScreen === root.screen && PageSwitcher.dropTarget > 0 && PageSwitcher.dropTarget !== (win?.workspace?.id ?? -1)
        readonly property real cardW: root.pages.strip?.cardW ?? 200
        readonly property real aspect: (win?.lastIpcObject?.size?.[0] ?? 16) / Math.max(1, win?.lastIpcObject?.size?.[1] ?? 9)

        visible: on
        z: 100
        // over any card (its own page's too) it shrinks to card size, like a spread window does
        width: PageSwitcher.dropOnCard && PageSwitcher.dropScreen === root.screen ? cardW * 0.9 : cardW * 1.6
        height: width / aspect
        x: PageSwitcher.dragX - root.screen.x - root.originX - width / 2
        y: PageSwitcher.dragY - root.screen.y - root.originY - height / 2

        Behavior on width {
            Anim {
                type: Anim.FastSpatial
            }
        }

        StyledClippingRect {
            anchors.fill: parent
            radius: Tokens.rounding.medium
            color: Colours.tPalette.m3surfaceContainerHigh
            opacity: 0.92

            WindowCapture {
                anchors.fill: parent
                toplevel: ghost.win
                live: ghost.on
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: Tokens.rounding.medium + 2
            color: "transparent"
            border.width: 3
            border.color: ghost.here ? Colours.palette.m3tertiary : Colours.palette.m3primary
        }
    }
}
