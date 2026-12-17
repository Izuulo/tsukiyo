import QtQuick
import Quickshell.Io
import ".."

// The order you arranged the wallpapers in (sort "custom"): their keys (Workshop id, or the file's
// name) in ~/.config/skwd-wall/custom-order.json. Wallpapers that aren't in it yet (new downloads,
// or everything before the first move) come first, newest first, then the list in its order.
// In the picker, shift + ←/→ moves the selected wallpaper past its neighbour, shift + Home/End and
// the card's buttons move it to the front or the back.
QtObject {
  id: co

  property var keys: []
  readonly property var rank: {
    var r = {}
    for (var i = 0; i < keys.length; i++) r[keys[i]] = i
    return r
  }

  property FileView _file: FileView {
    path: Config.configDir + "/custom-order.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var k = []
      try {
        var d = JSON.parse(text())
        if (d && Array.isArray(d.order)) k = d.order.map(String)
      } catch (e) {}
      if (JSON.stringify(k) !== JSON.stringify(co.keys)) co.keys = k
    }
    onLoadFailed: if (co.keys.length > 0) co.keys = []
  }

  // a wallpaper's key: its Workshop id, or the file's name (as the daemon keys favourites)
  function keyOf(it) { return !it ? "" : it.weId ? String(it.weId) : String(it.name || "") }

  // < 0 when a comes before b
  function compare(a, b) {
    var r = rank
    var ra = r[keyOf(a)], rb = r[keyOf(b)]
    var na = ra === undefined, nb = rb === undefined
    if (na !== nb) return na ? -1 : 1
    if (na) return (b.mtime || 0) - (a.mtime || 0)
    return ra - rb
  }
  function sort(items) {
    items.sort(function(a, b) { return co.compare(a, b) })
    return items
  }

  // Moves `key` to just before (after: just after) `anchorKey`, or to the front (back) when
  // anchorKey is "". `all` is every wallpaper, so the whole order is written down. Saves.
  function move(all, key, anchorKey, after) {
    var order = sort(all.slice()).map(keyOf)
    var from = order.indexOf(key)
    if (from < 0 || key === anchorKey) return false
    order.splice(from, 1)
    var to
    if (anchorKey === "") to = after ? order.length : 0
    else {
      var a = order.indexOf(anchorKey)
      if (a < 0) return false
      to = after ? a + 1 : a
    }
    order.splice(to, 0, key)
    keys = order
    _file.setText(JSON.stringify({ order: order }, null, 1) + "\n")
    return true
  }
}
