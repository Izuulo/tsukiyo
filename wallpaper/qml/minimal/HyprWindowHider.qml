import QtQuick
import Quickshell
import Quickshell.Io

// Hides every window while the picker is open by switching each monitor to an empty
// workspace, then switches each monitor back on close. The switch borrows the user's
// specialWorkspace animation (e.g. slidevert on a spring, as used for scratchpads like
// special:music), so the windows leave and return exactly like a scratchpad toggle. The
// normal workspaces animation is put back by a Hyprland timer once the switch has finished.
//
// The daemon SIGKILLs the UI when the toggle key is pressed again, so QML cannot be relied
// on to restore. A detached watcher waits for this quickshell process to exit and runs the
// same restore. Restore is idempotent: a monitor is only switched back if it is still on the
// temporary workspace, so the early restore (on close) and the watcher never fight.
//
// Hidden workspaces are ids >= 91, above the linked 1..10 pairs, so workspace linking
// scripts that only react to 1..10 stay quiet. The focused monitor is hidden first and
// restored last for the same reason.
Item {
  id: hider

  property bool active: false
  readonly property bool available: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== null
                                    && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== ""

  // While hidden, Hyprland is put in a "skwd-wall" submap that only holds the picker's toggle
  // keys, so workspace (and every other compositor) keybind can't act behind the picker; keys
  // that aren't bound there go to the picker. Restore (and the exit watcher) always resets it.
  property bool blockKeybinds: true
  property var toggleKeys: ["ALT + X", "SUPER + ALT + X"]
  property string toggleCommand: "skwd wall toggle"

  readonly property string _submapEnter: {
    if (!blockKeybinds) return ""
    var keys = (toggleKeys || []).filter(function(k) { return /^[A-Za-z0-9_ +]+$/.test(k) })
    if (keys.length === 0 || !/^[\w .\/-]+$/.test(toggleCommand)) return ""
    var sig = keys.join("|")
    var binds = keys.map(function(k) { return 'hl.bind("' + k + '", hl.dsp.exec_cmd("' + toggleCommand + '")) ' }).join("")
    // define once per Hyprland Lua state (redefining adds duplicate binds); a submap needs at
    // least one bind or Hyprland refuses to enter it
    return 'pcall(function() '
         + 'if skwd_wall_submap ~= "' + sig + '" then '
         + 'hl.define_submap("skwd-wall", function() ' + binds + 'end) '
         + 'skwd_wall_submap = "' + sig + '" end '
         + 'hl.dispatch(hl.dsp.submap("skwd-wall")) end) '
  }
  readonly property string _submapReset:
    'pcall(function() if hl.get_current_submap() == "skwd-wall" then hl.dispatch(hl.dsp.submap("reset")) end end) '

  property string _qsPid: ""
  property string _restoreLua: ""
  property bool _hidden: false

  // `hyprctl animations -j` entry -> hl.animation spec literal, or "" if unusable
  function _animSpec(leaf, a) {
    if (!a || !/^[\w:.-]*$/.test(a.bezier || "") || !/^[\w %.-]*$/.test(a.style || "")) return ""
    var curve = (a.bezier || "").indexOf("spring:") === 0
      ? 'spring = "' + a.bezier.slice(7) + '"'
      : (a.bezier ? 'bezier = "' + a.bezier + '"' : "")
    return '{ leaf = "' + leaf + '", enabled = ' + (a.enabled ? "true" : "false")
      + (a.speed > 0 ? ", speed = " + a.speed : "")
      + (curve ? ", " + curve : "")
      + (a.style ? ', style = "' + a.style + '"' : "") + " }"
  }

  property string _animSwap: ""    // Lua run before the switch
  property string _animBack: ""    // Lua run after it (Hyprland timer)
  property bool _animsRead: false

  function _readAnims(text) {
    _animsRead = true
    try {
      var list = JSON.parse(text)[0]
      var get = function(n) { for (var i = 0; i < list.length; i++) if (list[i].name === n) return list[i]; return null }
      var ws = get("workspaces"), sp = get("specialWorkspace")
      var orig = _animSpec("workspaces", ws)
      var borrowed = sp ? _animSpec("workspaces", sp) : ""
      if (!borrowed) return
      // skwd_ws_base is the user's real workspaces animation and lives in Hyprland's Lua state,
      // shared by every picker instance. It is only (re)taken from a reading that differs from
      // the borrowed one: a picker opened while a previous switch is still borrowing reads the
      // borrowed animation, and must never save that as the original. Compare the curve only:
      // during the restore window workspaces holds the borrowed curve with the user's style
      // (`mid` below), which differs from `borrowed` by style alone and must not count either.
      var setBase = (orig && (ws.bezier || "") !== (sp.bezier || ""))
        ? 'skwd_ws_base = ' + orig + ' ' : ''
      // The slide direction (style) is fixed when a switch starts, while the curve is read every
      // frame. So the user's own style comes back ~50ms later (the next switch they make slides
      // their way, however quickly it follows), and the borrowed curve stays until our slide
      // has settled.
      _animSwap = setBase
                + 'if skwd_ws_base ~= nil then '
                + 'if skwd_ws_timer then skwd_ws_timer:set_enabled(false) end '
                + 'if skwd_ws_timer2 then skwd_ws_timer2:set_enabled(false) end '
                + 'hl.animation(' + borrowed + ') end '
      _animBack = 'if skwd_ws_base ~= nil then '
                + 'local mid = ' + borrowed + ' mid.style = skwd_ws_base.style '
                + 'skwd_ws_timer2 = hl.timer(function() hl.animation(mid) end, { timeout = 50, type = "oneshot" }) '
                + 'skwd_ws_timer = hl.timer(function() hl.animation(skwd_ws_base) end, '
                + '{ timeout = 1200, type = "oneshot" }) end '
    } catch (e) { console.warn("HyprWindowHider: cannot read animations:", e) }
  }

  readonly property string _hideLua:
      _submapEnter
    + _animSwap
    + 'local used = {} '
    + 'for _, w in ipairs(hl.get_workspaces()) do if w.id then used[w.id] = true end end '   // special workspaces have no id
    + 'local act = hl.get_active_monitor() '
    + 'local mons = {} '
    + 'for _, m in ipairs(hl.get_monitors()) do '
    + '  if act and m.name == act.name then table.insert(mons, 1, m) else mons[#mons + 1] = m end '
    + 'end '
    + 'local id, out = 91, {} '
    + 'for _, m in ipairs(mons) do '
    + '  local cur = m.active_workspace and m.active_workspace.id '
    + '  if cur and cur > 0 then '
    + '    while used[id] do id = id + 1 end '
    + '    used[id] = true '
    + '    out[#out + 1] = m.name .. "=" .. cur .. "=" .. id '
    + '    m:set_workspace(id) '
    + '  end '
    + 'end '
    + _animBack
    + 'return table.concat(out, " ")'

  // "DP-3=1=91 DP-1=6=92" (focused first) -> Lua that restores in reverse order
  function _buildRestore(spec) {
    var parts = spec.trim().split(/\s+/).filter(function(s) { return /^[^=\s"]+=\d+=\d+$/.test(s) })
    // nothing was switched: still leave the submap
    if (parts.length === 0) return _submapEnter !== "" ? _submapReset : ""
    var lua = _submapReset + _animSwap
    for (var i = parts.length - 1; i >= 0; i--) {
      var p = parts[i].split("=")
      lua += 'do local m = hl.get_monitor("' + p[0] + '") '
           + 'if m and m.active_workspace and m.active_workspace.id == ' + p[2]
           + ' then m:set_workspace(' + p[1] + ') end end '
    }
    return lua + _animBack
  }

  function hide() {
    if (!available || _hidden || hideProc.running) return
    if (_qsPid === "" || !_animsRead) return   // pidProc / animProc call hide() again when ready
    hideProc.running = true
  }

  // emitted once Hyprland has switched the monitors back (or right away if nothing was hidden)
  signal restored()

  function restore() {
    if (!_hidden || _restoreLua === "") { _hidden = false; restored(); return }
    _hidden = false
    restoreProc.running = true
  }

  onActiveChanged: active ? hide() : restore()
  Component.onCompleted: if (available) { pidProc.running = true; animProc.running = true }

  Process {
    id: animProc
    command: ["hyprctl", "animations", "-j"]
    stdout: StdioCollector { onStreamFinished: { hider._readAnims(text); if (hider.active) hider.hide() } }
    onExited: function(code) { if (code !== 0) { hider._animsRead = true; if (hider.active) hider.hide() } }
  }

  Process {
    id: pidProc
    command: ["sh", "-c", "echo $PPID"]
    stdout: StdioCollector { onStreamFinished: { hider._qsPid = text.trim(); if (hider.active) hider.hide() } }
  }

  Process {
    id: restoreProc
    command: ["hyprctl", "repl", hider._restoreLua]
    onExited: hider.restored()
  }

  Process {
    id: hideProc
    command: ["hyprctl", "repl", hider._hideLua]
    stdout: StdioCollector {
      onStreamFinished: {
        var lua = hider._buildRestore(text)
        if (lua === "") { console.warn("HyprWindowHider: hide returned", JSON.stringify(text)); return }
        hider._restoreLua = lua
        hider._hidden = true
        if (/^\d+$/.test(hider._qsPid)) {
          // in a systemd scope of its own: the picker runs inside skwd-daemon.service, and restarting that
          // (Steam quitting does) would kill this watcher along with the picker, leaving the windows hidden and
          // the keys caught in the skwd-wall submap. It waits for the picker to be gone *or a zombie*: skwd-daemon
          // doesn't reap the picker until it is next opened, and `tail --pid` takes a zombie for a live process,
          // so a close whose own restore didn't land (hyprctl slow to answer, as under an upscale's GPU load)
          // left the screens empty until then. (No ${...} in it: systemd-run expands those itself.)
          Quickshell.execDetached(["sh", "-c",
            'w=\'while ps -o stat= -p "$1" | grep -qv Z; do sleep 0.2; done; '
            + 'hyprctl repl "$2" >/dev/null 2>&1\'; '
            + 'command -v systemd-run >/dev/null && exec systemd-run --user --scope --quiet --collect -- sh -c "$w" "$0" "$1" "$2"; '
            + 'exec sh -c "$w" "$0" "$1" "$2"',
            "skwd-wall-restore", hider._qsPid, lua])
        }
        // closed again before hyprctl answered
        if (!hider.active) hider.restore()
      }
    }
  }
}
