pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// The best picture there is of a wallpaper, for previews bigger than the 640×360 thumbnail
// (WallThumb asks). A picture is its own file. A video or a Wallpaper Engine item gets a
// full-size still from `wallfx stills` (the video's frame, a scene rendered at screen size,
// else its Workshop preview), fetched once per item in the background and cached by wallfx.
//
//   HiRes.enabled          minimalUi.hiresPreviews (Settings → Picker)
//   HiRes.source(item)     file:// URL of the full-size picture, "" while it is coming / if none
//   HiRes.stills           key -> still path ("" = none), so bindings on source() follow
QtObject {
  id: hr

  readonly property bool enabled: Config.minimalUi.hiresPreviews !== false
  property var stills: ({})
  property var _pending: ({})        // key -> true: asked, no answer yet
  property string _queued: ""        // lines waiting for the process to start
  property bool _off: false          // wallfx missing / died twice: thumbnails only

  function keyOf(item) {
    if (!item) return ""
    return item.weId ? "we:" + item.weId : (item.videoFile || item.path || item.name || "")
  }

  function source(item) {
    if (!item || !enabled) return ""
    if (item.type === "static" || (!item.type && item.path && !item.videoFile && !item.weId))
      return item.path ? ImageService.fileUrl(item.path) : ""
    const k = keyOf(item)
    if (!k) return ""
    const s = stills[k]
    if (s !== undefined) return s ? ImageService.fileUrl(s) : ""
    _request(item, k)
    return ""
  }

  // called from bindings: note it, and talk to the process outside them (callLater), so a binding
  // never reads or starts the process itself (that was a binding loop)
  function _request(item, k) {
    if (_pending[k]) return
    _pending[k] = true
    const req = { key: k }
    if (item.videoFile) req.video = item.videoFile
    else if (item.type === "video" && item.path) req.video = item.path
    if (item.weId) req.we = String(item.weId)
    Qt.callLater(_send, JSON.stringify(req) + "\n")
  }
  function _send(line) {
    if (_off) return
    if (_proc.running) _proc.write(line)
    else { _queued += line; _proc.running = true }
  }

  property var _answers: ({})
  function _answer(line) {
    try {
      const a = JSON.parse(line)
      if (!a || typeof a.key !== "string") return
      _answers[a.key] = a.still || ""
      delete _pending[a.key]
      Qt.callLater(_commit)
    } catch (e) {}
  }
  function _commit() {
    const keys = Object.keys(_answers)
    if (!keys.length) return
    const next = Object.assign({}, stills)
    for (const k of keys) next[k] = _answers[k]
    _answers = ({})
    stills = next
  }

  property int _deaths: 0
  property var _proc: Process {
    command: ["nice", "-n", "10", Config.installDir + "/wallfx/wallfx", "stills"]
    stdinEnabled: true
    stdout: SplitParser { onRead: data => hr._answer(data) }
    onStarted: {
      if (hr._queued) hr._proc.write(hr._queued)
      hr._queued = ""
    }
    onExited: function(code) {
      // whatever was in flight is lost: ask again on the next look, or give up after two deaths
      hr._pending = ({})
      if (++hr._deaths >= 2) {
        hr._off = true
        console.log("[HiRes] wallfx stills exited (" + code + "): thumbnails only")
      }
    }
  }
}
