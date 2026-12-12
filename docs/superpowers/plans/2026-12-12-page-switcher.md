# Page Switcher (Alt+Tab) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An Alt+Tab workspace ("page") switcher that grows out of the top screen edge as a Caelestia drawer, with yomichi-style page cards, and lets you drag windows between pages, including onto an empty one.

**Architecture:** A new drawer module `shell/modules/pages/` registered like the dashboard (Panels, Regions, a `PanelBg` blob in ContentWindow). A singleton `services/PageSwitcher.qml` keeps the workspace focus history and builds each monitor's page list from pure functions in `shell/utils/scripts/pages.js` (tested with node). Hyprland global shortcuts (`caelestia:pagesNext/Prev/Commit/Toggle`) drive it; releasing Alt is a release bind.

**Tech Stack:** QML / Quickshell (upstream, `bin/qs`), Caelestia shell (`Caelestia.Config`, `Caelestia.Blobs`), Hyprland Lua config, node:test.

Spec: `docs/superpowers/specs/2026-12-12-page-switcher-design.md`

## Global Constraints

- Card look follows yomichi `~/yomichi/shell/overview/DesktopCard.qml` (wallpaper + windows at real positions, outline on selected / drop target, label under the card) but uses Caelestia's `Colours.palette` / `Tokens`.
- Pages = workspaces with id > 0 on this monitor that have windows, plus the current one; most recent first; then one empty card (lowest positive id not occupied and not active on any monitor).
- Alt+Tab = quick switch (release Alt commits); Super+Tab = sticky (drag windows, click, Esc / click outside closes).
- Window moves never follow the window (`follow = false` / `movetoworkspacesilent`).
- Dashboard and page strip are never open together.
- In fullscreen, Alt+Tab shows no strip: it flips straight to the previous page (Shift: the least recent).
- Comments in `binds-shared.lua` keep the `-- ## <Group>` header / trailing `-- what it does` format (Spotlight's guide parses them).
- Commit only the files a task names (the working tree has unrelated theme edits).

---

### Task 0: Branch and spec

**Files:**
- Modify: `docs/superpowers/specs/2026-12-12-page-switcher-design.md` (Failure handling section)

- [ ] **Step 1: Branch**

```bash
cd ~/tsukiyo && git switch -c feat/page-switcher
```

- [ ] **Step 2: Add the fullscreen rule to the spec** — append to the "Failure handling" list:

```markdown
- Fullscreen window on the focused monitor: no strip (the drawers are hidden in fullscreen); Alt+Tab flips straight
  to the previous page, Shift+Alt+Tab to the least recent one.
```

- [ ] **Step 3: Commit**

```bash
git add docs/superpowers/specs/2026-12-12-page-switcher-design.md docs/superpowers/plans/2026-12-12-page-switcher.md
git commit -m "pages: design spec and plan for the Alt+Tab page switcher"
```

---

### Task 1: Page order logic (`pages.js`)

**Files:**
- Create: `shell/utils/scripts/pages.js`
- Test: `tests/pages.test.mjs`

**Interfaces:**
- Produces (QML `import "../utils/scripts/pages.js" as PageList`):
  - `order(ids: number[], history: number[], current: number): number[]`
  - `emptySlot(used: number[]): number`
  - `remember(history: number[], id: number, max = 50): number[]`
  - `step(index: number, count: number, dir: number): number`
  - `openIndex(realCount: number, dir: number): number`

- [ ] **Step 1: Write the failing test** — `tests/pages.test.mjs`:

```js
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

// pages.js is a QML `.pragma library`: drop that line and run it in a plain context
const here = dirname(fileURLToPath(import.meta.url));
const src = readFileSync(join(here, "../shell/utils/scripts/pages.js"), "utf8").replace(/^\.pragma.*$/m, "");
const ctx = vm.createContext({});
vm.runInContext(`${src}\nthis.api = { order, emptySlot, remember, step, openIndex };`, ctx);
const { order, emptySlot, remember, step, openIndex } = ctx.api;
// arrays made inside the vm have another Array prototype: compare as JSON
const same = (a, b) => assert.deepEqual(JSON.parse(JSON.stringify(a)), b);

test("current page first, then most recent, then the rest by id", () => {
    same(order([3, 1, 5], [1, 3], 5), [5, 1, 3]);
    same(order([9, 4, 7], [7], 7), [7, 4, 9]);
});

test("the current page shows even when it has no windows", () => {
    same(order([2], [2], 4), [4, 2]);
});

test("special workspaces never show", () => {
    same(order([-98, 2], [], 2), [2]);
});

test("empty slot is the lowest free positive id", () => {
    assert.equal(emptySlot([1, 2, 4]), 3);
    assert.equal(emptySlot([]), 1);
    assert.equal(emptySlot([2, 3]), 1);
    assert.equal(emptySlot([1, 2, 3]), 4);
    assert.equal(emptySlot([-98, 1]), 2);
});

test("remember moves the id to the front and caps the length", () => {
    same(remember([1, 2, 3], 2), [2, 1, 3]);
    same(remember([], 5), [5]);
    const long = remember(Array.from({ length: 50 }, (_, i) => i + 1), 99);
    assert.equal(long.length, 50);
    assert.equal(long[0], 99);
});

test("step wraps both ways", () => {
    assert.equal(step(0, 3, 1), 1);
    assert.equal(step(2, 3, 1), 0);
    assert.equal(step(0, 3, -1), 2);
    assert.equal(step(0, 0, 1), 0);
});

test("opening selects the previous page (Shift: the least recent)", () => {
    assert.equal(openIndex(3, 1), 1);
    assert.equal(openIndex(1, 1), 0);
    assert.equal(openIndex(0, 1), 0);
    assert.equal(openIndex(3, -1), 2);
    assert.equal(openIndex(1, -1), 0);
});
```

- [ ] **Step 2: Run it, expect failure**

Run: `node --test tests/pages.test.mjs`
Expected: FAIL, `ENOENT ... shell/utils/scripts/pages.js`

- [ ] **Step 3: Implement** — `shell/utils/scripts/pages.js`:

```js
.pragma library

// Page order for the Alt+Tab page switcher (modules/pages, services/PageSwitcher.qml).
// Pure functions, so tests/pages.test.mjs runs them under node.

// The pages in strip order: the current page first, then by how recently each was focused (history, newest
// first), then the rest by id. ids = workspaces on this monitor that have windows; special workspaces
// (id <= 0) never show.
function order(ids, history, current) {
    const set = new Set(ids.filter(id => id > 0));
    if (current > 0)
        set.add(current);
    const rank = id => {
        if (id === current)
            return -1;
        const i = history.indexOf(id);
        return i < 0 ? Infinity : i;
    };
    return Array.from(set).sort((a, b) => (rank(a) - rank(b)) || (a - b));
}

// The empty card's workspace: the lowest positive id not in use.
function emptySlot(used) {
    const set = new Set(used);
    let n = 1;
    while (set.has(n))
        n++;
    return n;
}

// history with id moved to the front, at most max long.
function remember(history, id, max = 50) {
    return [id].concat(history.filter(h => h !== id)).slice(0, max);
}

// index moved by dir, wrapping within count.
function step(index, count, dir) {
    if (count <= 0)
        return 0;
    return (((index + dir) % count) + count) % count;
}

// Selection when the strip opens: Alt+Tab picks the previous page, Shift+Alt+Tab the least recent one.
// realCount = pages without the empty card.
function openIndex(realCount, dir) {
    if (realCount <= 1)
        return 0;
    return dir > 0 ? 1 : realCount - 1;
}
```

- [ ] **Step 4: Run it, expect pass**

Run: `node --test tests/pages.test.mjs`
Expected: `# pass 7`, `# fail 0`

- [ ] **Step 5: Commit**

```bash
git add shell/utils/scripts/pages.js tests/pages.test.mjs
git commit -m "pages: page order, empty slot and selection logic (+ tests)"
```

---

### Task 2: `PageSwitcher` service and screen state

**Files:**
- Create: `shell/services/PageSwitcher.qml`
- Modify: `shell/components/ScreenState.qml`

**Interfaces:**
- Consumes: `pages.js` (Task 1); `Hypr.workspaces`, `Hypr.monitors`, `Hypr.toplevels`, `Hypr.focusedWorkspace`, `Hypr.focusWorkspace(ws)`, `Hypr.dispatch(req)`, `Hypr.usingLua` (existing `services/Hypr.qml`).
- Produces:
  - `PageSwitcher.pagesFor(monitor: HyprlandMonitor): int[]` — strip page ids; **the last entry is always the empty card**.
  - `PageSwitcher.windowsOn(wsId: int): HyprlandToplevel[]`
  - `PageSwitcher.goTo(wsId: int): void`
  - `PageSwitcher.moveWindow(address: string, wsId: int): void`
  - `ScreenState.pages: bool`, `ScreenState.pagesSticky: bool`, `ScreenState.pagesIndex: int`

- [ ] **Step 1: Screen state** — in `shell/components/ScreenState.qml`, after `property bool sidebar`:

```qml
    property bool pages        // page switcher (modules/pages): Alt+Tab, Super+Tab
    property bool pagesSticky  // opened with Super+Tab: stays open, windows can be dragged
```

and after `property date dashboardDate: new Date()`:

```qml

    // Page switcher state: the selected card
    property int pagesIndex
```

- [ ] **Step 2: Service** — `shell/services/PageSwitcher.qml`:

```qml
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../utils/scripts/pages.js" as PageList

// tsukiyo: workspace history and page lists for the Alt+Tab page switcher (modules/pages, modules/Shortcuts.qml).
Singleton {
    id: root

    // workspace ids, most recently focused first
    property var history: []

    function noteFocus(): void {
        const id = Hypr.focusedWorkspace?.id ?? -1;
        if (id > 0)
            history = PageList.remember(history, id);
    }

    // One monitor's strip: occupied workspaces + the current one in strip order, then the empty card's
    // workspace (always last).
    function pagesFor(monitor: HyprlandMonitor): var {
        const all = Hypr.workspaces.values;
        const occupied = all.filter(w => w.monitor === monitor && w.toplevels.values.length > 0).map(w => w.id);
        const current = monitor?.activeWorkspace?.id ?? -1;
        const used = all.filter(w => w.toplevels.values.length > 0 || Hypr.monitors.values.some(m => m.activeWorkspace === w)).map(w => w.id);
        return PageList.order(occupied, history, current).concat([PageList.emptySlot(used)]);
    }

    function windowsOn(wsId: int): var {
        return Hypr.toplevels.values.filter(t => t.workspace?.id === wsId && t.lastIpcObject?.at && !t.lastIpcObject.hidden);
    }

    function goTo(wsId: int): void {
        Hypr.focusWorkspace(wsId);
    }

    function moveWindow(address: string, wsId: int): void {
        const addr = "0x" + String(address).replace(/^0x/, "");
        Hypr.dispatch(Hypr.usingLua ? `hl.dsp.window.move({ workspace = ${wsId}, window = "address:${addr}", follow = false })` : `movetoworkspacesilent ${wsId},address:${addr}`);
    }

    Connections {
        target: Hyprland

        function onFocusedWorkspaceChanged(): void {
            root.noteFocus();
        }
    }

    Component.onCompleted: noteFocus()
}
```

- [ ] **Step 3: Load check**

Run: `checks/check-shell.sh`
Expected: exit 0 (no QML error).

- [ ] **Step 4: Commit**

```bash
git add shell/services/PageSwitcher.qml shell/components/ScreenState.qml
git commit -m "pages: PageSwitcher service (focus history, page lists, window moves) and screen state"
```

---

### Task 3: The drawer (cards, registration)

**Files:**
- Create: `shell/modules/pages/Wrapper.qml`, `shell/modules/pages/Content.qml`, `shell/modules/pages/PageCard.qml`, `shell/modules/pages/MiniWindow.qml`
- Modify: `shell/modules/drawers/Panels.qml`, `shell/modules/drawers/Regions.qml`, `shell/modules/drawers/ContentWindow.qml`

**Interfaces:**
- Consumes: Task 2's `PageSwitcher.*`, `ScreenState.pages/pagesSticky/pagesIndex`; `Wallpapers.current`, `Icons.getAppIcon`, `Colours`, `Tokens`, `Anim`, `StyledClippingRect`, `StyledText`, `MaterialIcon`.
- Produces:
  - `Pages.Wrapper { screen; screenState; offsetScale }` exposed as `Panels.pages`
  - `Content` properties/functions used by cards: `monitor`, `pages`, `cardW`, `cardH`, `dragWindow`, `dropTarget`, `choose(wsId)`, `dragOver(toplevel, x, y)`, `drop()`

- [ ] **Step 1: `Wrapper.qml`** (same slide as `dashboard/Wrapper.qml`):

```qml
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
```

- [ ] **Step 2: `Content.qml`**:

```qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.services

// The strip: one PageCard per page, the empty card last. Sticky mode (Super+Tab): a mini window dragged
// onto another card moves there (PageSwitcher.moveWindow); a ghost follows the pointer.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property var pages: PageSwitcher.pagesFor(monitor)
    readonly property real cardH: 120
    readonly property real cardW: cardH * screen.width / Math.max(1, screen.height)

    property HyprlandToplevel dragWindow: null
    property int dropTarget: -1
    property real dragX
    property real dragY

    function choose(wsId: int): void {
        screenState.pages = false;
        if (wsId !== monitor?.activeWorkspace?.id)
            PageSwitcher.goTo(wsId);
    }

    // x, y in this item's coordinates
    function dragOver(toplevel: HyprlandToplevel, x: real, y: real): void {
        dragWindow = toplevel;
        dragX = x;
        dragY = y;
        const p = mapToItem(row, x, y);
        const card = row.childAt(p.x, p.y) as PageCard;
        dropTarget = card ? card.pageId : -1;
    }

    function drop(): void {
        const w = dragWindow;
        const target = dropTarget;
        dragWindow = null;
        dropTarget = -1;
        if (w && target > 0 && target !== w.workspace?.id)
            PageSwitcher.moveWindow(w.address, target);
    }

    implicitWidth: row.implicitWidth + Tokens.padding.large * 2
    implicitHeight: row.implicitHeight + Tokens.padding.large * 2

    focus: true
    Keys.onEscapePressed: screenState.pages = false

    // lastIpcObject (window positions) only updates on refresh
    Component.onCompleted: {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Tokens.spacing.medium

        Repeater {
            model: ScriptModel {
                values: root.pages
            }

            PageCard {
                required property int modelData
                required property int index

                strip: root
                pageId: modelData
                empty: index === root.pages.length - 1
                selected: index === root.screenState.pagesIndex
            }
        }
    }

    // the dragged window, following the pointer
    StyledClippingRect {
        visible: root.dragWindow !== null
        x: root.dragX - width / 2
        y: root.dragY - height / 2
        z: 100
        width: root.cardW * 0.45
        height: root.cardH * 0.45
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerHigh
        opacity: 0.9

        ScreencopyView {
            anchors.fill: parent
            captureSource: root.dragWindow?.wayland ?? null // qmllint disable unresolved-type
            live: true
        }
    }
}
```

- [ ] **Step 3: `PageCard.qml`**:

```qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

// A page in the strip (after yomichi's overview DesktopCard): the wallpaper with the page's windows at their
// real spots. Click = go there. The empty card (last) is a dimmed wallpaper with a +.
Item {
    id: card

    required property Item strip     // Content
    required property int pageId
    required property bool empty
    required property bool selected

    readonly property bool dropHot: strip.dragWindow !== null && strip.dropTarget === pageId && strip.dragWindow.workspace?.id !== pageId
    readonly property real s: strip.cardW / Math.max(1, strip.screen.width)

    implicitWidth: strip.cardW
    implicitHeight: strip.cardH + Tokens.spacing.small + label.implicitHeight
    scale: dropHot ? 1.08 : hover.hovered ? 1.03 : 1

    Behavior on scale {
        Anim {}
    }

    StyledClippingRect {
        id: frame

        width: card.strip.cardW
        height: card.strip.cardH
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainer

        Image {
            anchors.fill: parent
            source: Wallpapers.current
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(card.strip.cardW * 2, card.strip.cardH * 2)
            asynchronous: true
            opacity: card.empty ? 0.35 : 1
        }

        Repeater {
            model: ScriptModel {
                values: card.empty ? [] : PageSwitcher.windowsOn(card.pageId)
            }

            MiniWindow {
                required property var modelData

                toplevel: modelData
                strip: card.strip
                s: card.s
            }
        }

        MaterialIcon {
            visible: card.empty
            anchors.centerIn: parent
            text: "add"
            color: Colours.palette.m3onSurface
        }
    }

    // outline over the clipped frame
    Rectangle {
        anchors.fill: frame
        radius: frame.radius
        color: "transparent"
        border.width: card.selected || card.dropHot ? 3 : 1
        border.color: card.dropHot ? Colours.palette.m3tertiary : card.selected ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.5)
    }

    StyledText {
        id: label

        anchors.horizontalCenter: frame.horizontalCenter
        anchors.top: frame.bottom
        anchors.topMargin: Tokens.spacing.small
        text: card.empty ? "New page" : `Page ${card.pageId}`
        color: card.selected ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
        font.weight: card.selected ? Font.Bold : Font.Normal
    }

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: card.strip.choose(card.pageId)
    }
}
```

- [ ] **Step 4: `MiniWindow.qml`**:

```qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.utils

// One window inside a PageCard, at its real position scaled by s. Live capture, app icon until (or if never)
// a frame arrives. Draggable to another card in sticky mode (Super+Tab).
Item {
    id: root

    required property HyprlandToplevel toplevel
    required property Item strip     // Content
    required property real s

    readonly property var o: toplevel.lastIpcObject
    readonly property var mon: strip.monitor?.lastIpcObject

    x: ((o.at?.[0] ?? 0) - (mon?.x ?? 0)) * s
    y: ((o.at?.[1] ?? 0) - (mon?.y ?? 0)) * s
    width: (o.size?.[0] ?? 0) * s
    height: (o.size?.[1] ?? 0) * s
    opacity: strip.dragWindow === toplevel ? 0.3 : 1

    Rectangle {
        anchors.fill: parent
        radius: 3
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.9)
        visible: !view.hasContent
    }

    ScreencopyView {
        id: view

        anchors.fill: parent
        captureSource: root.toplevel.wayland // qmllint disable unresolved-type
        live: root.strip.visible
    }

    IconImage {
        anchors.centerIn: parent
        visible: !view.hasContent
        implicitSize: Math.min(parent.width, parent.height) * 0.5
        source: Icons.getAppIcon(root.o.class ?? "", "image-missing")
    }

    DragHandler {
        target: null
        enabled: root.strip.screenState.pagesSticky
        dragThreshold: 6

        onCentroidChanged: {
            if (!active)
                return;
            const p = root.mapToItem(root.strip, centroid.position.x, centroid.position.y);
            root.strip.dragOver(root.toplevel, p.x, p.y);
        }
        onActiveChanged: {
            if (!active)
                root.strip.drop();
        }
    }
}
```

- [ ] **Step 5: Register in `Panels.qml`** — add the import after `import qs.modules.dashboard as Dashboard`:

```qml
import qs.modules.pages as Pages
```

after `readonly property alias dashboard: dashboard`:

```qml
    readonly property alias pages: pages
```

and after the `Dashboard.Wrapper { ... }` block:

```qml

    Pages.Wrapper {
        id: pages

        screen: root.screen
        screenState: root.screenState

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
    }
```

- [ ] **Step 6: Input region in `Regions.qml`** — after the dashboard `R { ... }`:

```qml

    R {
        panel: root.panels.pages
        y: 0
        height: panel.height * (1 - root.panels.pages.offsetScale) + root.borderThickness
    }
```

- [ ] **Step 7: Background blob + focus in `ContentWindow.qml`**

After the `dashBg` `PanelBg`:

```qml

        PanelBg {
            id: pagesBg

            panel: panels.pages
            deformAmount: 0.1
        }
```

In the `Panels { id: panels ... }` block, after the `dashboard.transform` entry:

```qml
            pages.transform: Matrix4x4 {
                matrix: pagesBg.deformMatrix
            }
```

Replace the keyboard focus line with:

```qml
    WlrLayershell.keyboardFocus: screenState.launcher || screenState.session || (screenState.pages && screenState.pagesSticky) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
```

In `onHasFullscreenChanged`, after `screenState.dashboard = false;`:

```qml
        screenState.pages = false;
```

In `focusGrab.active`, before `if (!conf.dashboard.showOnHover ...`:

```qml
            if (s.pages && s.pagesSticky)
                return true;
```

In `focusGrab.onCleared`, after `root.screenState.dashboard = false;`:

```qml
            root.screenState.pages = false;
```

- [ ] **Step 8: Load check + manual open**

Run: `checks/check-shell.sh` → exit 0.
Then live (the running shell hot-reloads `~/.config/quickshell/caelestia` → this checkout):

```bash
qs -c caelestia ipc call drawers toggle pagesSticky
qs -c caelestia ipc call drawers toggle pages
```

Expected: the strip grows from the top edge with the bar's border shape; current page first, "New page" last; cards show the wallpaper and windows. Esc closes it. Check `qs -c caelestia log` (or the shell's journal) for QML warnings from `modules/pages`.

- [ ] **Step 9: Commit**

```bash
git add shell/modules/pages shell/modules/drawers/Panels.qml shell/modules/drawers/Regions.qml shell/modules/drawers/ContentWindow.qml
git commit -m "pages: top drawer with yomichi-style page cards, live window thumbnails and drag to move"
```

---

### Task 4: Dashboard exclusion

**Files:**
- Modify: `shell/modules/drawers/Interactions.qml`

**Interfaces:**
- Consumes: `ScreenState.pages`, `ScreenState.dashboard`.

- [ ] **Step 1: No dashboard hover while the strip is open** — replace

```qml
        const showDashboard = Config.dashboard.showOnHover && inTopPanel(panels.dashboard, x, y);
```

with

```qml
        // tsukiyo: the page switcher sits in the dashboard's spot; no hover-open while it's up
        const showDashboard = Config.dashboard.showOnHover && !screenState.pages && inTopPanel(panels.dashboard, x, y);
```

- [ ] **Step 2: Opening one closes the other** — in the `Connections { target: root.screenState }` block, at the top of `onDashboardChanged()`:

```qml
            if (root.screenState.dashboard)
                root.screenState.pages = false;
```

and add a handler:

```qml
        function onPagesChanged() {
            if (root.screenState.pages) {
                root.screenState.dashboard = false;
                root.dashboardShortcutActive = false;
            }
        }
```

- [ ] **Step 3: Check live**

Run: `qs -c caelestia ipc call drawers toggle dashboard`, then `qs -c caelestia ipc call drawers toggle pages`.
Expected: the dashboard slides away as the strip grows; hovering the top edge with the strip open doesn't bring the dashboard back.

- [ ] **Step 4: Commit**

```bash
git add shell/modules/drawers/Interactions.qml
git commit -m "pages: the dashboard and the page strip never show together"
```

---

### Task 5: Shortcuts and Hyprland binds

**Files:**
- Modify: `shell/modules/Shortcuts.qml`
- Modify: `hypr/shared/binds-shared.lua:97-98` (and the `## Workspaces` group)

**Interfaces:**
- Consumes: `PageSwitcher.pagesFor/goTo`, `pages.js` `step/openIndex`, `ShellState.forActive()`, `Hypr.focusedMonitor`, `root.hasFullscreen` (already in Shortcuts.qml).
- Produces: global shortcuts `caelestia:pagesNext`, `caelestia:pagesPrev`, `caelestia:pagesCommit`, `caelestia:pagesToggle`.

- [ ] **Step 1: Shortcuts** — in `shell/modules/Shortcuts.qml` add the import after `import qs.modules.nexus`:

```qml
import "../utils/scripts/pages.js" as PageList
```

after `readonly property bool hasFullscreen: ...`:

```qml

    // tsukiyo: page switcher (modules/pages). Alt+Tab opens it / steps; releasing Alt commits.
    function stepPages(dir: int): void {
        const mon = Hypr.focusedMonitor;
        const pages = PageSwitcher.pagesFor(mon);
        const real = pages.length - 1;
        if (root.hasFullscreen) {
            // no strip over fullscreen: flip straight to the previous (Shift: least recent) page
            if (real > 1)
                PageSwitcher.goTo(pages[PageList.openIndex(real, dir)]);
            return;
        }
        const s = ShellState.forActive();
        if (!s)
            return;
        if (!s.pages) {
            s.pagesSticky = false;
            s.pagesIndex = PageList.openIndex(real, dir);
            s.pages = true;
            return;
        }
        s.pagesIndex = PageList.step(s.pagesIndex, pages.length, dir);
    }
```

and these shortcuts after the `utilities` `CustomShortcut`:

```qml

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesNext"
        description: "Page switcher: open / next page"
        onPressed: root.stepPages(1)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesPrev"
        description: "Page switcher: open / previous page"
        onPressed: root.stepPages(-1)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesCommit"
        description: "Page switcher: go to the selected page (Alt released)"
        onPressed: {
            const s = ShellState.forActive();
            if (!s || !s.pages || s.pagesSticky)
                return;
            const mon = Hypr.focusedMonitor;
            const id = PageSwitcher.pagesFor(mon)[s.pagesIndex];
            s.pages = false;
            if (id !== undefined && id !== mon?.activeWorkspace?.id)
                PageSwitcher.goTo(id);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "pagesToggle"
        description: "Page switcher: open to drag windows between pages"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const s = ShellState.forActive();
            if (!s)
                return;
            if (s.pages && s.pagesSticky) {
                s.pages = false;
                return;
            }
            s.pagesSticky = true;
            s.pagesIndex = 0;
            s.pages = true;
        }
    }
```

- [ ] **Step 2: Binds** — in `hypr/shared/binds-shared.lua` delete these two lines (windows group):

```lua
    bind("ALT + TAB", hl.dsp.window.cycle_next(), rep)   -- next window
    bind("SHIFT + ALT + TAB", hl.dsp.window.cycle_next({ next = false }), rep)   -- previous window
```

and add to the `## Workspaces` group, after the `SUPER + Page_Up` bind:

```lua
    bind("ALT + TAB", hl.dsp.global("caelestia:pagesNext"), rep)   -- page switcher: hold Alt, Tab steps, release goes there
    bind("SHIFT + ALT + TAB", hl.dsp.global("caelestia:pagesPrev"), rep)   -- page switcher: step back
    bind("ALT + ALT_L", hl.dsp.global("caelestia:pagesCommit"), { release = true })   -- page switcher: releasing Alt picks the page
    bind("SHIFT + ALT + ALT_L", hl.dsp.global("caelestia:pagesCommit"), { release = true })   -- page switcher: same, Shift still held
    bind("SUPER + TAB", hl.dsp.global("caelestia:pagesToggle"))   -- page switcher: stay open, drag windows between pages
```

(`bind()` unbinds first, so Caelestia's own `kbWindowCycleNext` / `kbWindowCyclePrev` on Alt+Tab don't fire too.)

- [ ] **Step 3: Reload and check binds**

```bash
hyprctl reload && hyprctl binds -j | grep -o '"arg": *"caelestia:pages[A-Za-z]*"' | sort | uniq -c
```

Expected: `pagesCommit` ×2, `pagesNext`, `pagesPrev`, `pagesToggle` ×1; no `cyclenext` on Alt+Tab (`hyprctl binds | grep -i -A3 'key: Tab'`).

- [ ] **Step 4: Run all checks**

Run: `tests/run.sh`
Expected: `tsukiyo: ok`

- [ ] **Step 5: Commit**

```bash
git add shell/modules/Shortcuts.qml hypr/shared/binds-shared.lua
git commit -m "pages: Alt+Tab / Super+Tab page switcher shortcuts (was Hyprland's plain window cycle)"
```

---

### Task 6: Live verification

No new files; fix anything found in the task it belongs to.

- [ ] Alt+Tab tap: flips to the previous page; tap again flips back.
- [ ] Hold Alt, Tab ×3: selection moves card by card (wraps through "New page"); release: lands on the selected page.
- [ ] Shift+Alt+Tab from closed: opens on the least recent page.
- [ ] Hold Alt and wait 5 s without stepping: strip closes, nothing switches.
- [ ] Super+Tab: strip opens and stays; drag a mini window to another card → `hyprctl clients -j` shows it on that workspace, you stay put; drag one onto "New page" → it moves there and a new "New page" appears after it.
- [ ] Drop back on its own card or outside any card: nothing moves.
- [ ] Esc, Super+Tab again, click outside: each closes the sticky strip.
- [ ] Dashboard: with the strip open, hovering the top edge doesn't open it; opening the dashboard closes the strip.
- [ ] Fullscreen app: Alt+Tab flips to the previous page with no strip.
- [ ] Second monitor: Alt+Tab there shows only that monitor's pages.
- [ ] Mark the checklist item done; `tests/run.sh` → `tsukiyo: ok`.
