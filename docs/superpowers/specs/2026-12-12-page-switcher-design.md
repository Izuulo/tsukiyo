# Page switcher (Alt+Tab) — design

A workspace ("page") switcher for tsukiyo's Caelestia shell. It grows out of the top screen edge like
Caelestia's dashboard drawer and borrows its card look from yomichi's Mission Control
(`~/yomichi/shell/overview/`: `DesktopCard.qml`, `WindowThumb.qml`).

## Goals

- Alt+Tab flips between workspaces with a visual strip, most-recent first; a quick tap returns to the last page.
- Windows can be dragged between pages, including onto an empty page.
- It is a real Caelestia drawer: same border shape, slide/grow animation and Material colours as the dashboard.

Not in scope: desktop reordering, add/remove buttons, linked monitor pairs, swapping windows within the spread.

## Interaction

**Alt+Tab (quick switch).** The drawer grows from the top edge of the focused monitor. Each Tab steps to the
next page; Shift+Alt+Tab steps back. Releasing Alt (left or right) focuses the selected page and closes the
drawer. Opening selects the second entry (the previous page), so one tap = flip back. If the sticky strip is
already open, Alt+Tab turns it into an Alt+Tab strip (releasing Alt then commits) and steps.

**Super+Tab (sticky).** Opens the same drawer and keeps it open, plus a Mission Control spread below it: the
wallpaper (dimmed) covers the real windows and the current page's windows glide from where they are into a grid,
at most 75% of their real size (`Spread.qml`, `SpreadWindow.qml`, layout `pages.js` `spread`). Click a spread window
to focus it; drag it onto a card (or the empty card) to move it there: it shrinks toward card size, shrinks further and
lights up the card it is over, fades out on a drop, springs back anywhere else. Click empty space to close. Click a card to go there (and
close). One MouseArea on the spread handles hover, click and drag for every window, so a drag survives its page
sliding away (see spring-loading).
Captures that Hyprland ends (resize, NVIDIA) are rebuilt every 0.5 s until frames return (`WindowCapture.qml`).

**Like macOS Mission Control** (Super+Tab only):

- *Switching pages while open.* Ctrl+←/→ goes to the page beside the current one (in id order,
  `PageSwitcher.besideCurrent`); the spread slides the old page out and the new one in (two `SpreadLayer`s that
  swap roles). In sticky mode the strip lists the monitor's own pages, empty ones included (dimmed), by id
  (`pages.js` `slots`), plus its other pages:
  - *Linked monitors* (`hypr/hypr-user.lua`, as in yomichi): the main screen has workspaces 1-5, the side screen
    6-10, as persistent workspace rules; pairs 1+6 ... 5+10 switch together (Super+K links / unlinks; also the
    bar's link icon, first of the status icons and the utilities panel's quick toggle, through `services/WorkspaceLink.qml`,
    which hypr-user.lua refreshes over IPC after each toggle).
    Screens without the bar grow a small drawer for a moment when their page changes while unlinked
    (`modules/pageindicator`, a drawer out of the frame like the others), with its options in tsukiyo's own `config/tsukiyo.json`
    (`services/TsukiyoConfig.qml`, linked to `~/.config/caelestia/tsukiyo.json`). The shell
    reads each id's monitor from `hyprctl workspacerules -j` (again on `configreloaded`), labels both screens'
    pages 1-5, never shows "New page", and a card dragged to another spot moves windows
    (`tsukiyo_pages_move` in hypr-user.lua, both screens while linked) instead of renaming workspaces.
  - *No rules*: the group the bar shows (`bar.workspaces.shown`, 1-5, 6-10, ...) minus pages in use on another
    monitor; "New page" only when none of them is free; reordering renames workspace ids (below).
- *Spring-loading.* Holding a dragged window over another page's card for 650 ms shows that page in the spread
  (`PageSwitcher.springPage`), so the window can be dropped among its windows. Hyprland only switches on release
  (switching while the button is held ends the shell's pointer grab), after the window has moved.
- *Keyboard.* Arrows select a window (nearest in that direction, `pages.js` `nearest`), Return focuses it,
  Space enlarges it (peek, Esc or Space again to leave), Esc closes. Hover also moves the selection.
- *Managing pages.* Hovering a card shows a × that removes the page: its windows move to the page beside it
  (left, else right), which becomes current if the removed one was. Dragging a card sideways reorders pages
  by renaming workspace ids (Lua only, `change_id` through temporary ids ≥ 1000, `pages.js` `renumber`);
  ids are handed out ascending, so the order is the order of the numbers. Mini windows are no longer draggable.

**Between monitors.** Super+Tab opens the sticky strip and spread on every monitor (except one showing a
fullscreen window); closing it on one closes it everywhere (`PageSwitcher.openSticky` / `closeSticky`). The drag
lives in `PageSwitcher` in global coordinates (Wayland keeps sending the pointer to the surface the drag started on,
even over the other monitor): the screen under the pointer finds the card there (`Content.cardAt`) and draws the
ghost (`Spread.qml`), while the origin tile hides. Drop on another screen's card = that page; on another screen's
spread = its current page. A page that doesn't exist yet (the "New page" card) is moved to the screen whose card
took the drop. One focus grab (on the screen it was opened from) covers every drawer window, so clicking the other
screen isn't "outside". Esc, Super+Tab again or a
click outside the drawer closes it. A sticky strip never times out.

**Pages shown.** Workspaces on this monitor that have windows, plus the current one, ordered by most recent
focus. Special workspaces (negative ids) are excluded. After them, one **empty card**: the lowest positive
workspace id not in use anywhere, drawn as a dimmed wallpaper with a `+`. Dropping a window on it moves the
window there (a new empty card then appears after it); clicking it, or committing on it, opens that workspace.

**Cards.** Mini wallpaper (Caelestia's current wallpaper), the page's windows at their real positions scaled
down, workspace number, Material outline on the selected card and on a card under a drag. Cards shrink
(keeping the screen's aspect ratio) so the whole strip fits the screen width. The card list is frozen while
the strip closes, so the cards don't reshuffle as it fades.

## Architecture

New module `shell/modules/pages/`:

| File | Purpose |
|------|---------|
| `Wrapper.qml` | Same pattern as `dashboard/Wrapper.qml`: `offsetScale` 1→0 slide from the top + opacity, shown while `screenState.pages`. |
| `Content.qml` | The strip: row of `PageCard`s plus the drag state (`dragWindow`, `dropTarget`, `dragX/Y`, drop handling, adapted from yomichi `shell.qml` `dragMove`/`dropped`), Esc, card sizing. The selection index (`pagesIndex`) lives in `ScreenState`. |
| `PageCard.qml` | One page, adapted from yomichi `DesktopCard.qml`: × to remove, sideways drag to reorder (sticky only). |
| `MiniWindow.qml` | One window inside a card: `WindowCapture`, app-icon fallback. |
| `Spread.qml`, `SpreadLayer.qml`, `SpreadWindow.qml` | The Mission Control spread: pointer and keyboard handling, page slide, peek; one layer of windows; one window tile. |
| `shell/utils/scripts/pages.js` | Pure functions: `order`, `emptySlot`, `remember`, `step`, `openIndex`, `spread`, `spaces`, `slots`, `neighbour`, `moveItem`, `renumber`, `insertIndex`, `nearest`. Tested by `tests/pages.test.mjs`. |

Most-recent order: the focus history lives in the `PageSwitcher` singleton (`shell/services/PageSwitcher.qml`),
updated on Hyprland's `workspacev2` events (current id moved to the front); it also provides `pagesFor`,
`goTo` and `moveWindow`.

Changes to existing files:

- `components/ScreenState.qml`: `property bool pages`, `property bool pagesSticky`.
- `modules/drawers/Panels.qml`, `Regions.qml`: add the wrapper as a top panel (border shape + input region).
- `modules/drawers/ContentWindow.qml`: keyboard focus `OnDemand` also while `pages && pagesSticky` (Esc).
- `modules/drawers/Interactions.qml`: click outside closes sticky pages; while `pages` is open the dashboard is
  closed and its hover-open is suppressed.
- `modules/Shortcuts.qml`: `CustomShortcut`s
  - `pagesNext` / `pagesPrev` (`stepPages`): open on the active screen (non-sticky) if closed; if open, make it
    non-sticky and step the selection.
  - `pagesCommit` (`commitPages`): runs on the shortcut's release (and press) event over all screens; any
    screen with an open non-sticky strip goes to its selected page and closes.
  - `pagesToggle`: open sticky / close.
- Moving a window: `Hypr.dispatch` with the move-to-workspace-silent dispatcher on `address:0x…` (Lua syntax when
  `Hypr.usingLua`, like `focusWorkspace`).
- `hypr/shared/binds-shared.lua`: `ALT + TAB` / `SHIFT + ALT + TAB` → `caelestia:pagesNext` / `caelestia:pagesPrev`
  (replacing `cycle_next`), release binds on `ALT_L` and `ALT_R` → `caelestia:pagesCommit` with
  `transparent = true` (Hyprland shadows a held modifier's release bind once another bound key is pressed),
  `SUPER + TAB` → `caelestia:pagesToggle`.

## Failure handling

- Capture fails (NVIDIA): the mini window shows the app icon.
- Drop on the window's own card, or outside any card: the window springs back, nothing dispatched.
- Alt release never arrives: the Alt+Tab strip closes itself after 5 s without a step. Esc closes the sticky
  strip only (the Alt+Tab strip doesn't take keyboard focus).
- No other pages: the strip shows the current page and the empty card.
- Fullscreen window on the focused monitor: no strip (the drawers are hidden in fullscreen); Alt+Tab flips straight
  to the previous page, Shift+Alt+Tab to the least recent one.

## Testing

- `tests/pages.test.mjs` (run by `tests/run.sh`): page order, special workspaces excluded, current page always
  present, empty-slot id with gaps and with none, spread layout, id order, neighbour, reorder renumbering, card
  insert index, arrow navigation.
- `checks/check-shell.sh` still passes.
- Live: Alt+Tab tap flips back; hold and step; Super+Tab, drag a window to another card and to the empty card,
  confirm with `hyprctl clients`; Esc and click-outside close; dashboard hover doesn't fight the strip.
