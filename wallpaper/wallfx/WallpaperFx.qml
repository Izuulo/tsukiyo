// WallpaperFx.qml — wallpaper transitions drawn by Quickshell instead of awww.
//
// Ported from pocket-dots by diegoMalagrida (GPL-3.0, see LICENSE in this
// folder): https://github.com/diegoMalagrida/pocket-dots
// (home/.config/quickshell/WallpaperFx.qml @ f1480297).
//
//   perfil    a thin line draws the new wallpaper's subject, it fills in, and
//             the rest of the image spreads out of it. The only transition the
//             helper asks for (the shader's contagio mode is no longer used).
//   videos    play on the video's first frame; the helper passes the video in
//             EXTRA._video, and the layer stays up until the daemon has it running.
//
// HAND-OVER WITH AWWW. awww stays the wallpaper; this layer only exists for the
// length of a change, on the Bottom layer (above awww, below windows):
//   1. load both images and the maps off the main thread;
//   2. start the transition and fade in over awww. At t≈0 the transition IS
//      the old wallpaper, so the fade is invisible;
//   3. once covered, switch awww instantly (transition none) underneath, then
//      tell skwd-daemon (matugen, events, state) — its own awww transition then
//      runs new→new, which is invisible;
//   4. the transition ends on the new image, which awww now shows too;
//   5. fade out and release the textures.
// If anything fails to load within 2.5 s, the daemon applies the wallpaper on
// its own: the wallpaper must change even if the effect can't be shown.
//
// CAELESTIA (EXTRA._target = "caelestia"): step 3 is Caelestia's `wallpaper set`
// IPC (`wallfx caelestia-set`) instead of awww + skwd-daemon. Caelestia's own
// crossfade runs under this layer, so it waits a little longer before uncovering.
// A video (EXTRA._video) or Engine scene (EXTRA._we) goes along to caelestia-set,
// which starts it under Caelestia. A scene (linux-wallpaperengine) draws on the
// Bottom layer above this one, so it starts only once the outline has played on
// its preview: it then maps over the same still and this layer fades out under it.
//
// NOCTALIA (EXTRA._target = "noctalia", only when wallfx apply was given _outline): step 3 is `wallfx noctalia-switch`
// (`noctalia msg wallpaper-set`, plus a video / scene handed to skwd-daemon on top of its still, as without the
// outline). Noctalia always plays its own transition, so the layer stays covered for EXTRA._hold ms (its
// transition_duration and a margin) and it runs unseen underneath. A scene waits for the end of the run, as above.
//
// CROPS (Caelestia only). EXTRA._crops / _oldCrops hold, per output, the part of the new / old picture that screen
// shows ([x, y, w, h], 0..1): the helper centres it on the subject, and Caelestia draws the same rect once the layer
// steps aside. An output without one gets the centred cover crop (awww's, and a video's or scene's).
//
// IPC (wallfx/wallfx apply calls it):
//   qs -p <this dir>/shell.qml ipc call wallfx play NEW KIND MAP LINE EMBER INK OLDS OUTPUTS EXTRA
//     KIND     perfil (contagio still works, nothing asks for it)
//     EMBER    #rrggbb, the new image's most vivid colour (contagion edge)
//     INK      #rrggbb, its lightest tone (the outline)
//     OLDS     JSON {"DP-1": "/old/path", ...} — what awww shows now, per output
//     OUTPUTS  comma-separated outputs to change, or "" for all
//     EXTRA    JSON of more wall.apply params for the daemon (neighbors, screens)
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick

Scope {
    id: root

    readonly property string helper: Qt.resolvedUrl("wallfx").toString().replace(/^file:\/\//, "")

    // ─── tuning (`ipc call wallfx tune KEY VALUE`) ───
    property int msContagio: 1800
    property int msPerfil: 2000
    property int msFade: 130
    property real glow: 0.9
    property real lineW: 1.5
    property real zoom: 0             // 1 = the new picture settles from 1.5-3% closer (it looked like a resize); 0 = already at its final size

    // ─── one change ───
    property string newPath: ""
    property var oldPaths: ({})
    property var outputs: []          // [] = every screen
    property string extra: "{}"       // more wall.apply params for the daemon (neighbors, screens)
    property bool video: false        // the change is a video: newPath is its first frame
    property bool caelestia: false    // Caelestia shows the wallpaper, not awww
    property bool noctalia: false     // Noctalia shows the wallpaper (an outline it was asked for)
    property int hold: 1750           // Noctalia: ms its own transition takes under the layer (EXTRA._hold)
    property bool scene: false        // Caelestia / Noctalia + an Engine scene: swap after the run (see above)
    // Per-screen crops of the pictures, {output: [x, y, w, h]} in the picture's own 0..1 space: the part of it that
    // screen shows. The helper centres the window on the subject and Caelestia draws the same rect (see below); an
    // output without one gets the plain centred cover crop. EXTRA._crops: the new picture, _oldCrops: the old one.
    property var crops: ({})
    property var oldCrops: ({})
    property string kind: "contagio"
    property string fieldPath: ""
    property string linePath: ""
    // idle → loading → run (→ held, until awww has switched) → fadeout → idle
    property string phase: "idle"
    property real t: 0
    property real fade: 0
    property bool swapped: false
    property int gen: 0
    property int swapGen: -1
    property color ember: "orange"
    property color ink: "white"
    property real seed: 0
    property int readyCount: 0
    readonly property int screenCount: screens.instances.length
    readonly property bool active: phase !== "idle"

    // The phase, for the picker (it can keep the windows away until we are done).
    // Not atomic: a rename would leave a watcher on the old file.
    FileView { id: stateFile; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/skwd-wallfx.state"; atomicWrites: false }
    onPhaseChanged: stateFile.setText(root.phase)
    Component.onCompleted: stateFile.setText(root.phase)

    function lifted(c) {
        // the burning edge has to light up even when the colour is dark
        return Qt.hsla(c.hslHue, Math.max(c.hslSaturation, 0.55),
                       Math.min(Math.max(c.hslLightness, 0.62), 0.82), 1)
    }
    function cropMap(key) {
        try {
            const m = JSON.parse(root.extra)[key] || {}, ok = {}
            for (const n in m) {
                const r = m[n]
                if (Array.isArray(r) && r.length === 4 && r.every(v => typeof v === "number" && isFinite(v))
                        && r[2] > 0 && r[3] > 0) ok[n] = r
            }
            return ok
        } catch (e) { return ({}) }
    }
    function covers(name) { return root.outputs.length === 0 || root.outputs.indexOf(name) >= 0 }

    function prepare(n, k, f, l, em, ik, olds, outs, ex) {
        if (root.active) root.finish()
        root.newPath = n
        root.kind = k === "perfil" ? "perfil" : "contagio"
        root.fieldPath = f; root.linePath = l || f
        try { root.oldPaths = JSON.parse(olds || "{}") } catch (e) { root.oldPaths = {} }
        root.outputs = (outs || "").split(",").filter(s => s !== "")
        root.extra = ex || "{}"
        try { const x = JSON.parse(root.extra); root.video = !!(x._video || x._we) } catch (e) { root.video = false }
        try { root.caelestia = JSON.parse(root.extra)._target === "caelestia" } catch (e) { root.caelestia = false }
        try { root.noctalia = JSON.parse(root.extra)._target === "noctalia" } catch (e) { root.noctalia = false }
        try { const h = Number(JSON.parse(root.extra)._hold); root.hold = isFinite(h) && h > 0 ? h : 1750 } catch (e) { root.hold = 1750 }
        try { root.scene = (root.caelestia || root.noctalia) && !!JSON.parse(root.extra)._we } catch (e) { root.scene = false }
        root.crops = root.cropMap("_crops"); root.oldCrops = root.cropMap("_oldCrops")
        root.ember = root.lifted(Qt.color(em || "orange"))
        root.ink = Qt.color(ik || "white")
        root.t = 0; root.fade = 0; root.readyCount = 0; root.swapped = false
        root.gen++
        root.phase = "loading"
        watchdog.interval = 2500
        watchdog.restart()
    }
    function screenReady() {
        if (root.phase !== "loading") return
        root.readyCount++
        if (root.readyCount < root.screenCount) return
        watchdog.stop()
        root.go()
    }
    function go() {
        if (root.phase !== "loading") return
        root.seed = Math.random() * 100
        root.phase = "run"
        run.duration = root.kind === "perfil" ? root.msPerfil : root.msContagio
        run.restart()
        fadeIn.restart()
    }
    // Uncover only when the transition has ended AND awww shows the new one.
    function maybeFinish() {
        if (run.running) return
        if (!root.swapped) {
            if (root.scene && root.swapGen !== root.gen) root.swap()
            root.phase = "held"
            watchdog.interval = Math.max(root.video ? 8000 : 2500,    // a video player takes a moment to start
                                         root.noctalia ? root.hold + 1000 : 0)
            watchdog.restart()
            return
        }
        root.phase = "fadeout"
        fadeOut.restart()
    }
    function outputArgs() {
        return root.outputs.length ? ["--outputs", root.outputs.join(",")] : []
    }
    function noctaliaSwitch(path) {
        return [root.helper, "noctalia-switch", "--extra", root.extra, path].concat(root.outputs)
    }
    function swap() {
        root.swapGen = root.gen
        if (root.noctalia) {
            awww.command = root.noctaliaSwitch(root.newPath)
            awww.running = true
            return
        }
        if (root.caelestia) {
            awww.command = [root.helper, "caelestia-set", "--extra", root.extra, root.newPath]
            awww.running = true
            return
        }
        awww.command = ["awww", "img"].concat(root.outputArgs(), ["--transition-type", "none", root.newPath])
        awww.running = true
    }
    // The daemon still does the "apply": state, matugen, skwd.wall.applied.
    function daemonApply(path) {
        if (root.noctalia) { Quickshell.execDetached(root.noctaliaSwitch(path)); return }
        if (root.caelestia) { Quickshell.execDetached([root.helper, "caelestia-set", "--extra", root.extra, path]); return }
        Quickshell.execDetached([root.helper, "daemon-apply", "--extra", root.extra, path].concat(root.outputs))
    }
    function finish() {
        fadeIn.stop(); run.stop(); fadeOut.stop(); watchdog.stop(); settle.stop()
        root.phase = "idle"; root.fade = 0; root.t = 0
        root.newPath = ""; root.fieldPath = ""; root.linePath = ""; root.oldPaths = ({}); root.crops = ({}); root.oldCrops = ({})
    }

    NumberAnimation { id: fadeIn; target: root; property: "fade"; from: 0; to: 1
        duration: root.msFade; easing.type: Easing.OutQuad
        onFinished: if (!root.scene) root.swap() }
    // `t` is time, linear; the shader eases each phase itself.
    NumberAnimation { id: run; target: root; property: "t"; from: 0; to: 1
        easing.type: Easing.Linear
        onFinished: root.maybeFinish() }
    NumberAnimation { id: fadeOut; target: root; property: "fade"; from: 1; to: 0
        duration: root.msFade; easing.type: Easing.OutQuad
        onFinished: root.finish() }

    // `ipc call wallfx stats`: how the last transition actually ran.
    property int statFrames: 0
    property real statWorst: 0
    property string lastStats: ""
    FrameAnimation {
        running: root.phase === "run"
        onRunningChanged: if (running) { root.statFrames = 0; root.statWorst = 0 }
                          else if (root.statFrames > 0)
                              root.lastStats = root.kind + ": " + root.statFrames + " frames in "
                                  + run.duration + " ms (" + Math.round(root.statFrames * 1000 / run.duration)
                                  + " fps), worst " + Math.round(root.statWorst * 1000) + " ms"
        onTriggered: { root.statFrames++; if (root.statFrames > 2) root.statWorst = Math.max(root.statWorst, frameTime) }
    }

    Process {
        id: awww
        // If awww did not switch, uncovering would bring the old one back:
        // stop and let the daemon apply it its own way.
        onExited: (code) => {
            if (root.swapGen !== root.gen) return
            const n = root.newPath
            // its crossfade; a scene: linux-wallpaperengine's first frames
            // Noctalia's own transition, out of sight
            if (code === 0 && root.noctalia) { settle.interval = root.hold; settle.restart(); return }
            if (code === 0 && root.caelestia) { settle.interval = root.scene ? 1500 : 700; settle.restart(); return }
            if (code === 0 && root.video) {
                // awww holds the first frame now; uncover once the video is up on top of it
                daemonProc.gen = root.gen
                daemonProc.command = [root.helper, "daemon-apply", "--extra", root.extra, n].concat(root.outputs)
                daemonProc.running = true
                return
            }
            if (code === 0) { root.daemonApply(n); settle.interval = 40; settle.restart(); return }
            root.finish()
            root.daemonApply(n)
        }
    }
    Process {
        id: daemonProc
        property int gen: -1
        // the player's first frames: a little longer than awww's
        onExited: if (gen === root.gen && root.active) { settle.interval = 200; settle.restart() }
    }
    // awww has the new image; give it a couple of frames to present it.
    Timer { id: settle; interval: 40; onTriggered: { root.swapped = true; root.maybeFinish() } }

    // Images never load → the daemon applies on its own; awww never answers →
    // the layer (already showing the new wallpaper) steps aside anyway.
    Timer {
        id: watchdog; interval: 2500
        onTriggered: {
            const n = root.newPath, loading = root.phase === "loading"
            root.finish()
            if (loading && n) root.daemonApply(n)
        }
    }

    IpcHandler {
        target: "wallfx"
        function play(newImg: string, kind: string, field: string, line: string,
                      ember: string, ink: string, olds: string, outputs: string, extra: string): string {
            root.prepare(newImg, kind, field, line, ember, ink, olds, outputs, extra); return "ok"
        }
        function state(): string { return root.phase }
        function stats(): string { return root.lastStats }
        function stop(): string { root.finish(); return "ok" }
        function tune(key: string, value: string): string {
            root[key] = Number(value)
            return key + "=" + root[key]
        }
    }

    Variants {
        id: screens
        model: Quickshell.screens.filter(s => root.covers(s.name))

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.active
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}                       // clicks go through to the desktop
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "quickshell:wallfx"

            // This output's current wallpaper; if awww had none, start from the new one.
            readonly property string oldPath: root.oldPaths[modelData.name] || root.newPath
            readonly property bool loaded: oldImg.status === Image.Ready && newImg.status === Image.Ready
                && fieldImg.status === Image.Ready && lineImg.status === Image.Ready
            onLoadedChanged: if (loaded) root.screenReady()

            // Decoded at screen size (cover), not file size.
            Image { id: oldImg; visible: false; asynchronous: true; cache: false
                source: win.oldPath ? "file://" + win.oldPath : ""
                sourceSize: Qt.size(win.width, win.height); fillMode: Image.PreserveAspectCrop }
            Image { id: newImg; visible: false; asynchronous: true; cache: false
                source: root.newPath ? "file://" + root.newPath : ""
                sourceSize: Qt.size(win.width, win.height); fillMode: Image.PreserveAspectCrop }
            // The maps hold numbers, not colours: contagion's are read texel by
            // texel (no filtering), the outline's are interpolated on purpose.
            Image { id: fieldImg; visible: false; asynchronous: true; cache: false
                smooth: root.kind === "perfil"
                source: root.fieldPath ? "file://" + root.fieldPath : "" }
            Image { id: lineImg; visible: false; asynchronous: true; cache: false
                source: root.linePath ? "file://" + root.linePath : "" }

            // awww's "crop": scale to cover the screen, centred. Or, when the helper gave this screen a window
            // (`rects`: the new picture's / the old one's), exactly that part of the picture.
            function crop(img, rects) {
                const r = rects[modelData.name]
                if (r) return Qt.vector4d(r[0], r[1], r[2], r[3])
                const iw = Math.max(img.implicitWidth, 1), ih = Math.max(img.implicitHeight, 1)
                const s = Math.max(win.width / iw, win.height / ih)
                const w = win.width / (iw * s), h = win.height / (ih * s)
                return Qt.vector4d((1 - w) / 2, (1 - h) / 2, w, h)
            }

            ShaderEffect {
                anchors.fill: parent
                visible: win.loaded
                opacity: root.fade
                property var oldTex: oldImg
                property var newTex: newImg
                property var fieldTex: fieldImg
                property var lineTex: lineImg
                property real t: root.t
                property real mode: root.kind === "perfil" ? 1 : 0
                property real sw: win.width
                property real sh: win.height
                property real fw: Math.max(fieldImg.implicitWidth, 1)
                property real fh: Math.max(fieldImg.implicitHeight, 1)
                property real lw: Math.max(lineImg.implicitWidth, 1)
                property real lh: Math.max(lineImg.implicitHeight, 1)
                property real glow: root.glow
                property real lineW: root.lineW
                property real sdRange: 16
                property real seed: root.seed
                property real zoom: root.zoom
                property vector4d cropOld: win.crop(oldImg, root.oldCrops)
                property vector4d cropNew: win.crop(newImg, root.crops)
                property color ember: root.ember
                property color ink: root.ink
                fragmentShader: Qt.resolvedUrl("shaders/wallfx.frag.qsb")
            }
        }
    }
}
