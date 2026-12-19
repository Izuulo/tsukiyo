# Picker views

Every layout of the full-screen picker is one QML file that extends `WallView.qml`, plus
one entry in `VIEW_REGISTRY` (`MinimalLogic.js`). That's all a new view needs. The view
switcher (`v` or the rail's Views button) gives it a card with a live preview, its options,
Tab cycling, presets, the colour scrubber, peek (`p`), card flip (right click / `i`) and the
offscreen preview harness all pick it up from the registry.

The Caelestia strip is the default wallpaper picker (Alt+X). These views are the "extensions"
you reach from its **Views** chip. The `caelestia` registry entry (and the `c` key) hands
back to the strip. While a view is open, the shell hides its frame, bar and drawers
(`shell/services/Hypr.qml` `wallPickerOpen`, watching the `skwd-wall-minimal` layer), and
`HyprWindowHider` moves the windows away, so only the picker and the wallpaper are left.

## Add a view in three steps

1. **Write `MyView.qml`** next to the others (skeleton below).
2. **Register it** in `qmldir` (`MyView 1.0 MyView.qml`) and in `VIEW_REGISTRY`:

   ```js
   { id: "myview", label: "My view", file: "MyView.qml", group: "Cards",
     desc: "One line for the switcher card",
     params: [ { key: "cards", label: "Cards", type: "number", def: 7, from: 3, to: 12, step: 1 } ] },
   ```

   Add `zoom: { key: "cards", dir: -1 }` to name the number param ctrl + wheel / ctrl ± steps
   (dir -1 when a bigger value means smaller cards).

   Several entries can share one file and pass fixed `options` (see `brick`, `masonry`,
   `justified` and `cylinder`, which all use `WallLayoutView.qml`).
3. **Look at it** without touching the desktop:

   ```sh
   SKWD_PREVIEW_VIEW=myview tests/preview/run.sh "" /tmp/myview.png   # the view
   SKWD_PREVIEW_VIEW=myview SKWD_PREVIEW_KEYS=right,down,pagedown tests/preview/run.sh   # logs where each key lands
   tests/preview/run.sh views /tmp/views.png                           # the switcher
   tests/preview/run.sh shell                                          # every QML file loads
   ```

## The contract (WallView.qml)

| | | |
|---|---|---|
| in | `host` | the scene: `colors`, `model` (ListModel of wallpapers), `service`, `cfg`, `currentPath`, `currentWeId`, `viewAvailWidth/Height` |
| in | `options`, `opt(key, def)` | this entry's options: param defaults, the entry's fixed `options`, then what the user saved |
| r/w | `currentIndex` | the selected card (-1 = none) |
| out | `implicitWidth/Height` | the size you want, within `availWidth/availHeight` |
| out | `framed` | true draws a frosted card behind you; false floats over the wallpaper |
| out | `navHint` | short key hint ("←→ browse") |
| fn | `positionAt(i)` | jump (no animation) so card i is in view |
| fn | `navigate(key)` | `left right up down home end pageup pagedown`: move `currentIndex`, return true. `L.rowNav` / `L.gridNav` do the usual. The search field forwards arrows and page keys here too, so it must work while the field has focus |
| fn | `handleKey(e)` | optional: offered every key event before the scene's own keys (↵ applies, esc closes, Tab cycles); return true to take it. For a view with a second place to be (Folders' sidebar) |
| sig | `activated(item, pickMonitors)` | via `click(area, mouse, idx)`: left applies, right flips the card |
| out | `cardShape`, `cardRadius`, `cardSlant` | what the card flip lifts out (`rect`, `hex`, `slant`) |
| in | `liftedIndex` | the card the flip has lifted out: draw it hidden |

Model items have `name, type ("static"|"video"|"we"), thumb (640×360 webp), path, weId,
videoFile, mtime, hue (0–11 colour group, 12 mono), saturation, richness, applyCount`.

Rules the existing views follow:
- Keyboard first: the arrow that points at a card moves to it. Two-axis layouts use ↑↓ for the
  second axis; page keys jump about a screenful; holding a key stays smooth (animate from the
  running animation's target). `navHint` says what the keys do.
- Draw a card's picture with `WallThumb { item: model }`, not a bare `Image` of `thumb`: the
  640×360 thumbnail shows at once and, on a card bigger than that, the full picture (or a
  full-size still of a video / scene, `HiRes` + `wallfx stills`) fades in decoded at the card's
  pixel size. Settings → Picker → Full-resolution previews turns it off.
- Tag each card's MouseArea with `objectName: "card-" + index`, so `cardRect()` (card flip) finds it.
- Hover selects through `hoverSelect(area, x, y, idx)`. Set `busy` while you animate a scroll.
- Draw the applied wallpaper with a tertiary ring, the selected one with a primary ring, and
  use `ThumbBadges` for the WE / VID / favourite badges.
- `fx` is false on the software renderer (offscreen preview): skip `MultiEffect` masks there.
  Check GPU paths with `SKWD_PREVIEW_GPU=1 tests/preview/run.sh`: offscreen never compiles a
  shader, and NVIDIA's GLSL compiler refuses int/float mixes (e.g. integer `min()`) that others accept.
- The host (and model) can be set after the view is built (the views menu does): rebuild on
  `onModelChanged` as well as on count changes.
- Wheel: `RowWheel` turns notches into steps.
- Keep delegates virtualised (ListView / GridView / PathView, or a fixed pool of recycled
  cards) so a library of thousands stays smooth.

## Skeleton

```qml
pragma ComponentBehavior: Bound
import QtQuick
import "../services"
import "MinimalLogic.js" as L

WallView {
  id: v
  implicitWidth: availWidth
  implicitHeight: Math.min(availHeight, 520)
  framed: false
  navHint: "←→ browse"

  function navigate(key) { keyboardNav = true; const n = L.rowNav(currentIndex, key, count); if (n >= 0) currentIndex = n; return true }
  function positionAt(i) { /* scroll so i shows */ }

  Repeater {
    model: v.model
    delegate: Item {
      required property int index
      required property var model
      // place the card from index - v.currentIndex, read v.opt("cards", 7) ...
      WallThumb { anchors.fill: parent; item: parent.model }   // thumbnail at once, full size when the card is big
      MouseArea { objectName: "card-" + parent.index; anchors.fill: parent
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  onClicked: function(m) { v.click(this, m, parent.index) } }
    }
  }
  RowWheel { anchors.fill: parent; z: 5; onStep: function(n) { v.currentIndex = Math.max(0, Math.min(v.count - 1, v.currentIndex + n)) } }
}
```
