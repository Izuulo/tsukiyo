import QtQuick
import Quickshell.Io
import ".."

// yoake: with Settings → Picker → Noctalia favourites on (Config.noctaliaFavourites), the picker's favourites
// are the Noctalia shell's own list: read through yoake's command (Config.yoakeFavourites: `CMD favourites`
// prints a Workshop id, video file or picture path per line) each time the picker opens, and a heart sets it
// there (`CMD favourite on|off ITEM...`). Off again, the daemon's favourites come back.
QtObject {
  id: nf

  required property var service
  readonly property bool active: Config.noctaliaFavourites
  readonly property string command: Config.yoakeFavourites
  property string lastError: ""

  onActiveChanged: {
    if (active) load()
    else { service._favouritesLoaded = false; service.refreshFromDb() }
  }
  readonly property bool _showing: service.showing
  on_ShowingChanged: if (_showing && active) load()
  // the daemon's list arrived after ours: ours stays
  readonly property bool _dataLoaded: service.cacheReady
  on_DataLoadedChanged: if (_dataLoaded && active) load()

  property Component _proc: Component {
    Process {
      property var done: null
      stdout: StdioCollector { id: out }
      stderr: StdioCollector { id: err }
      onExited: function(code) {
        var f = done
        done = null
        if (f) f(code, out.text, err.text.trim())
        destroy()
      }
    }
  }
  function _run(args, done) {
    var p = _proc.createObject(nf)
    p.done = done
    p.command = [command].concat(args)
    p.running = true
  }

  // Noctalia's names -> the picker's favourite keys (Workshop id, or the file's name)
  function _apply(lines) {
    var names = {}
    lines.split("\n").forEach(function(l) { if (l.trim() !== "") names[l.trim()] = true })
    var db = {}
    var items = service._wallpaperData || []
    for (var i = 0; i < items.length; i++) {
      var it = items[i]
      if ((it.weId && names[it.weId]) || (it.path && names[it.path]) || (it.videoFile && names[it.videoFile]))
        db[service.customOrder.keyOf(it)] = true
    }
    service.favouritesDb = db
    service._favouritesLoaded = true
    if (service.favouriteFilterActive) service.updateFilteredModel(true)
  }

  function load() {
    if (!active || command === "") return
    _run(["favourites"], function(code, out, err) {
      if (code !== 0) { lastError = err || "Noctalia's favourites can't be read"; console.warn("[nf] " + lastError); return }
      lastError = ""
      nf._apply(out)
    })
  }

  // after service.toggleFavourite changed favouritesDb: the same change in Noctalia
  function set(key, on) {
    var items = service._wallpaperData || [], it = null
    for (var i = 0; i < items.length; i++) if (service.customOrder.keyOf(items[i]) === key) { it = items[i]; break }
    if (!it) return
    var names = [it.weId, it.videoFile, it.path].filter(function(v) { return !!v })
    _run(["favourite", on ? "on" : "off"].concat(names), function(code, out, err) {
      if (code === 0) return
      lastError = err || "Noctalia didn't take the favourite"
      console.warn("[nf] " + lastError)
      nf.load()       // show what Noctalia really has
    })
  }
}
