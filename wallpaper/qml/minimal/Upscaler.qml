import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../services"

// Upscale a picture in place (scripts/upscale: Upscayl's digital-art model, 2× to 4×), from the
// turned-over card. check() asks the script what it would do, for the card's confirm line;
// run() does it. Both run in the background; the card reads notes / busy.
QtObject {
  id: up

  property bool previewMode: false
  readonly property string script: Config.scriptsDir + "/upscale"
  property var notes: ({})      // path -> { ok, text } from check()
  property var busy: ({})       // path -> true while upscaling
  signal toast(string text)
  signal finished(string path)

  function _set(prop, path, value) {
    var o = JSON.parse(JSON.stringify(up[prop]))
    if (value === undefined) delete o[path]
    else o[path] = value
    up[prop] = o
  }
  function note(path) { return notes[path] || null }
  function isBusy(path) { return !!busy[path] }

  property Component _proc: Component {
    Process {
      property var done: null
      stdout: StdioCollector { id: out }
      stderr: StdioCollector { id: err }
      onExited: function(code) {
        var f = done
        done = null
        if (f) f(code, out.text.trim(), err.text.trim())
        destroy()
      }
    }
  }
  function _start(args, done) {
    var p = _proc.createObject(up)
    p.done = done
    p.command = [script].concat(args)
    p.running = true
  }
  function _x(s) { return s.replace("x", "×") }

  function check(path) {
    if (!path || notes[path]) return
    _start(["--check", path], function(code, out, err) {
      if (code === 0) {
        var p = out.split(" ")
        _set("notes", path, { ok: true, text: p[0] + "×  " + _x(p[1]) + " → " + _x(p[2]) })
      } else {
        _set("notes", path, { ok: false, text: err || "Can't upscale this picture" })
      }
    })
  }

  // run() as a process of its own, for when the picker closes (and quits) right after: the script reports its
  // progress to the bar and notifies when it's done
  function runDetached(it) {
    if (!it || !it.path || busy[it.path]) return
    if (previewMode) { toast("Preview mode: would upscale " + it.name); return }
    // in a systemd scope of its own: the picker runs inside skwd-daemon.service, and restarting that (Steam
    // quitting does) would kill the upscale with it
    Quickshell.execDetached(["sh", "-c",
      'command -v systemd-run >/dev/null && exec systemd-run --user --scope --quiet --collect -- "$@"; exec "$@"',
      "sh", script, "--key", it.name, it.path])
  }
  function run(it) {
    if (!it || !it.path || busy[it.path]) return
    if (previewMode) { toast("Preview mode: would upscale " + it.name); return }
    var path = it.path
    var key = it.name
    _set("busy", path, true)
    toast("Upscaling " + it.name + "…")
    _start(["--key", key, path], function(code, out, err) {
      _set("busy", path, undefined)
      _set("notes", path, undefined)
      if (code === 0) {
        var p = out.split(" ")
        toast("Upscaled " + it.name + " to " + _x(p[1] || ""))
        // the card's size line: the script told the daemon; measure again for this picker too
        var db = FileMetadataService.metadataDb
        delete db[key]
        FileMetadataService.metadataDb = db
        FileMetadataService.probeIfNeeded(key, path, "static")
        finished(path)
      } else {
        toast("Couldn't upscale: " + (err || "upscale exited with " + code))
      }
    })
  }
}
