# Page switcher (Alt+Tab) — design

A workspace ("page") switcher for tsukiyo's Caelestia shell. It grows out of the top screen edge like
Caelestia's dashboard drawer and borrows its card look from yomichi's Mission Control
(`~/yomichi/shell/overview/`: `DesktopCard.qml`, `WindowThumb.qml`).

## Goals

- Alt+Tab flips between workspaces with a visual strip, most-recent first; a quick tap returns to the last page.
- Windows can be dragged between pages, including onto an empty page.
- It is a real Caelestia drawer: same border shape, slide/grow animation and Material colours as the dashboard.

Not in scope: yomichi's full-screen window spread, desktop reordering, add/remove buttons, linked monitor pairs.

## Interaction

**Alt+Tab (quick switch).** The drawer grows from the top edge of the focused monitor. Each Tab steps to the
next page; Shift+Alt+Tab steps back. Releasing Alt focuses the selected page and closes the drawer. Opening
selects the second entry (the previous page), so one tap = flip back.

**Super+Tab (sticky).** Opens the same drawer and keeps it open. Click a card to go there (and close). Drag a
mini window from one card onto another card to move it there without following it. Esc, Super+Tab again or a
click outside the drawer closes it.

**Pages shown.** Workspaces on this monitor that have windows, plus the current one, ordered by most recent
focus. Special workspaces (negative ids) are excluded. After them, one **empty card**: the lowest positive
workspace id not in use anywhere, drawn as a dimmed wallpaper with a `+`. Dropping a window on it moves the
window there (a new empty card then appears after it); clicking it, or committing on it, opens that workspace.

**Cards.** Mini wallpaper (Caelestia's current wallpaper), the page's windows at their real positions scaled
down, workspace number, Material outline on the selected card and on a card under a drag.

## Architecture

New module `shell/modules/pages/`:

| File | Purpose |
|------|---------|
| `Wrapper.qml` | Same pattern as `dashboard/Wrapper.qml`: `offsetScale` 1→0 slide from the top + opacity, shown while `screenState.pages`. |
| `Strip.qml` | Row of `PageCard`s; owns the selection index and the drag state (`dragData`, `dragX/Y`, drop handling, adapted from yomichi `shell.qml` `dragMove`/`dropped`). |
| `PageCard.qml` | One page, adapted from yomichi `DesktopCard.qml` (minus reorder/remove). |
| `MiniWindow.qml` | One window inside a card: `ScreencopyView` like `windowinfo/Preview.qml`, app-icon fallback; draggable only in sticky mode. |
| `pages.js` | Pure functions: `pageOrder(workspaces, clients, history, monitor)` and `emptySlot(workspaces)`. Tested by `tests/pages.test.mjs`. |

Most-recent order: a small history list kept in the strip, updated on Hyprland's `workspacev2` events
(current id moved to the front).

Changes to existing files:

- `components/ScreenState.qml`: `property bool pages`, `property bool pagesSticky`.
- `modules/drawers/Panels.qml`, `Regions.qml`: add the wrapper as a top panel (border shape + input region).
- `modules/drawers/ContentWindow.qml`: keyboard focus `OnDemand` also while `pages && pagesSticky` (Esc).
- `modules/drawers/Interactions.qml`: click outside closes sticky pages; while `pages` is open the dashboard is
  closed and its hover-open is suppressed.
- `modules/Shortcuts.qml`: `CustomShortcut`s
  - `pagesNext` / `pagesPrev`: open on the active screen (non-sticky) if closed, else step the selection.
  - `pagesCommit`: if open and not sticky, focus the selected page (`Hypr.focusWorkspace`) and close.
  - `pagesToggle`: open sticky / close.
- Moving a window: `Hypr.dispatch` with the move-to-workspace-silent dispatcher on `address:0x…` (Lua syntax when
  `Hypr.usingLua`, like `focusWorkspace`).
- `hypr/shared/binds-shared.lua`: `ALT + TAB` / `SHIFT + ALT + TAB` → `caelestia:pagesNext` / `caelestia:pagesPrev`
  (replacing `cycle_next`), a release bind on `ALT_L` → `caelestia:pagesCommit`, `SUPER + TAB` →
  `caelestia:pagesToggle`.

## Failure handling

- Capture fails (NVIDIA): the mini window shows the app icon.
- Drop on the window's own card, or outside any card: the window springs back, nothing dispatched.
- Alt release never arrives: non-sticky mode closes itself after 5 s without a step; Esc also closes.
- No other pages: the strip shows the current page and the empty card.
- Fullscreen window on the focused monitor: no strip (the drawers are hidden in fullscreen); Alt+Tab flips straight
  to the previous page, Shift+Alt+Tab to the least recent one.

## Testing

- `tests/pages.test.mjs` (run by `tests/run.sh`): page order, special workspaces excluded, current page always
  present, empty-slot id with gaps and with none.
- `checks/check-shell.sh` still passes.
- Live: Alt+Tab tap flips back; hold and step; Super+Tab, drag a window to another card and to the empty card,
  confirm with `hyprctl clients`; Esc and click-outside close; dashboard hover doesn't fight the strip.
