pragma Singleton

// tsukiyo: what the strip's Scene panel (modules/launcher/ScenePanel.qml) controls. Right-clicking a card opens it for
// that wallpaper (`target`: favourite, delete, and a scene's own settings, saved for when it plays); the Scene chip
// opens it for what's playing (also pause / resume and sound). A change to the playing scene restarts it.
//
// - Pause stops the player processes (SIGSTOP: the screen keeps the frame it was on) and resumes them (SIGCONT).
//   Only this session's players (same XDG_RUNTIME_DIR), like Wallpapers.stopVideo. wallfx resumes them itself before
//   it changes the wallpaper.
// - Settings: skwd-daemon lists them (`skwd wall we_properties`) and keeps your values per scene (`wall set_we_props`,
//   ~/.cache/skwd-wall/wallpaper/we-props/<id>.json), which it passes as --set-property whenever the scene starts.
//   linux-wallpaperengine can't change them on a running scene, so a change restarts it (`wall set_audio` with the
//   sound as it is: the daemon's lightest way to start the scene again, no recolouring).

import "../utils/scripts/sceneprops.js" as SceneProps
import QtQuick
import Quickshell
import Caelestia.Config
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property var what: Wallpapers.video ? Wallpapers.videoWhat : null // what's playing
    readonly property bool active: !!what
    readonly property string playingWeId: what?.type === "we" ? (what.we_id ?? "") : ""

    // the strip entry the panel is open for (right-click), or null for what's playing (the Scene chip)
    property var target: null
    // the panel is about what's playing: pause and sound apply, and a setting change restarts it
    readonly property bool isPlaying: target ? !!what && (target.type === "we" ? playingWeId !== "" && target.weId === playingWeId : target.type === "video" && what.type === "video" && what.path === target.file) : active
    readonly property string weId: target ? (target.type === "we" ? (target.weId ?? "") : "") : playingWeId
    readonly property string title: {
        if (target)
            return target.relativePath || target.key || "";
        if (weId)
            return WallMeta.weTitles[weId]?.title || weId;
        return what?.path ? what.path.slice(what.path.lastIndexOf("/") + 1) : "";
    }
    readonly property string kind: target ? (target.type ?? "static") : (what?.type ?? "")

    property bool panelOpen: false // the strip's Scene panel (ContentList; Esc closes it first)
    property bool paused: false
    property bool muted: true
    property int volume: 15 // skwd-daemon's default
    property var audio: ({}) // screen -> {mute, volume} from skwd's outputs.json, for the screens playing this

    property var properties: [] // the scene's own settings, as skwd lists them
    property var values: ({}) // what you set (saved by skwd), name -> value
    property bool loading: false
    property var pending: ({}) // changes made before the settings were read: put on top of them when they arrive
    property bool pendingReset: false
    property bool restarting: false
    property bool noParticles: false // every scene's particles off (skwd-wall's we_render.disableParticles)
    readonly property string skwdConfigPath: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/skwd-wall/config.json`
    // a change to the playing scene is waiting out the debounce: the panel already says it restarts
    readonly property bool restartQueued: restartTimer.running && isPlaying
    readonly property var rows: SceneProps.rows(properties, values)
    // the panel's grid is keyed by name (a list of strings only changes when a setting is shown or hidden), so a
    // change of value updates a card in place instead of building the grid again
    readonly property var rowMap: {
        const m = {};
        for (const r of rows)
            m[r.name] = r;
        return m;
    }
    property var rowNames: []
    onRowsChanged: {
        const names = rows.map(r => r.name);
        if (names.join("\u0000") !== rowNames.join("\u0000"))
            rowNames = names;
    }
    readonly property bool fetched: !weId || (propsProc.forId === weId && !loading) // its settings have been read
    readonly property bool loaded: !!weId && propsProc.forId === weId && !loading && properties.length > 0

    readonly property string outputsPath: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/skwd-wall/outputs.json`

    // a change still waiting for its restart: saved now (before the panel moves to another wallpaper)
    function flush(): void {
        if (restartTimer.running) {
            restartTimer.stop();
            _restart();
        }
    }

    // right-click on a strip card: the panel for it (again on the same card: closed)
    function openFor(entry: var): void {
        flush();
        const same = panelOpen && target && entry && target.path === entry.path && target.type === entry.type;
        if (same) {
            panelOpen = false;
            return;
        }
        target = entry;
        panelOpen = true;
        load();
    }

    // the Scene chip: the panel for what's playing
    function openPlaying(): void {
        flush();
        if (panelOpen && !target) {
            panelOpen = false;
            return;
        }
        target = null;
        panelOpen = true;
        load();
    }

    onPanelOpenChanged: {
        if (!panelOpen) {
            flush();
            forgetTarget.restart(); // after the panel has folded away, so it doesn't change while it closes
        } else {
            forgetTarget.stop();
        }
    }

    Timer {
        id: forgetTarget

        interval: 600
        onTriggered: {
            if (!root.panelOpen)
                root.target = null;
        }
    }

    // the panel opened: read what's playing now
    function load(): void {
        pauseCheck.running = false;
        pauseCheck.running = true;
        outputsFile.reload();
        if (weId && (propsProc.forId !== weId || (!loading && properties.length === 0))) {
            properties = [];
            values = {};
            propsProc.forId = weId;
            loading = true;
            propsProc.running = false;
            propsProc.running = true;
        } else if (!weId) {
            properties = [];
            values = {};
        }
    }

    function setPaused(on: bool): void {
        signalProc.sig = on ? "STOP" : "CONT";
        signalProc.running = false;
        signalProc.running = true;
        paused = on;
    }

    // before anything replaces the player (a stopped one can't take the daemon's next command)
    function resume(): void {
        if (paused)
            setPaused(false);
    }

    function setMuted(on: bool): void {
        muted = on;
        paused = false; // the daemon restarts the scene with the new sound
        run(["skwd", "wall", "set_audio", JSON.stringify({
                mute: on
            })]);
    }

    function setVolume(v: int): void {
        volume = Math.max(0, Math.min(100, v));
        paused = false;
        run(["skwd", "wall", "set_audio", JSON.stringify({
                volume: volume
            })]);
    }

    // a setting changed: saved and the scene restarted shortly after (a burst of changes restarts it once)
    function set(name: string, value: var): void {
        if (!loaded) {
            const p = Object.assign({}, pending);
            p[name] = value;
            pending = p;
            load();
            return;
        }
        const v = Object.assign({}, values);
        v[name] = value;
        values = v;
        restartTimer.interval = isPlaying ? 700 : 150; // nothing to restart: saved almost at once
        restartTimer.restart();
    }

    // back to the scene's own defaults
    function reset(): void {
        if (!loaded) {
            pending = {};
            pendingReset = true;
            load();
            return;
        }
        values = {};
        restartTimer.restart();
    }

    function run(cmd: var): void {
        Quickshell.execDetached(cmd);
    }

    function _restart(): void {
        if (!loaded)
            return; // never save without the scene's settings in hand (that would drop what's saved)
        const save = JSON.stringify({
            we_id: weId,
            values: SceneProps.toSave(properties, values)
        });
        if (!isPlaying) {
            run(["skwd", "wall", "set_we_props", save]); // used when it next plays
            return;
        }
        restarting = true;
        paused = false;
        saveProc.command = ["sh", "-c", 'skwd wall set_we_props "$1" >/dev/null && skwd wall set_audio "$2" >/dev/null', "sh", save, JSON.stringify(_audioParams())];
        saveProc.running = false;
        saveProc.running = true;
    }

    // the screens this scene plays on, each with the sound it has now (so a restart changes nothing about it but what
    // it was restarted for)
    function _audioParams(): var {
        const first = Object.keys(audio)[0];
        const params = {
            mute: first ? audio[first].mute : muted
        };
        if (first)
            params.outputs = [first];
        if (first && audio[first].volume !== undefined)
            params.volume = audio[first].volume;
        return params;
    }

    // particles on or off, for every scene (rain, snow, sparks, scratches: whatever a scene draws as particles).
    // skwd-wall's we_render.disableParticles, the picker's Settings → Wallpaper Engine → Disable particles; skwd-daemon
    // passes --disable-particles when it starts a scene, so the playing one restarts.
    function setNoParticles(on: bool): void {
        flush();
        noParticles = on;
        const restart = isPlaying && weId !== "";
        if (restart) {
            restarting = true;
            paused = false;
        }
        // written in place (the daemon watches the file), then a moment for it to read it before the restart
        particlesProc.command = ["sh", "-c", `f="$1"; t=$(mktemp) || exit 1
jq --argjson v "$2" '.we_render.disableParticles = $v' "$f" > "$t" && cat "$t" > "$f"; s=$?; rm -f "$t"
[ $s -eq 0 ] && [ -n "$3" ] || exit $s
sleep 0.5
skwd wall set_audio "$3" >/dev/null`, "sh", skwdConfigPath, on ? "true" : "false", restart ? JSON.stringify(_audioParams()) : ""];
        particlesProc.running = false;
        particlesProc.running = true;
    }

    // `qs -c caelestia ipc call scene <fn>`: keybinds for pausing, or the panel straight away
    IpcHandler {
        target: "scene"

        function togglePause(): void {
            if (root.active)
                root.setPaused(!root.paused);
        }

        function pause(): void {
            if (root.active)
                root.setPaused(true);
        }

        function resume(): void {
            root.setPaused(false);
        }

        // a scene setting, e.g. `set clock false` or `set speed 900` (names: `list`); restarts the scene
        function set(name: string, value: string): void {
            if (root.target) {
                root.flush();
                root.target = null;
            }
            if (!root.weId)
                return;
            const v = value === "true" ? true : value === "false" ? false : value !== "" && isFinite(+value) ? +value : value;
            root.set(name, v);
        }

        // every scene's particles: `particles off`, `particles on` or `particles toggle`; restarts the playing scene
        function particles(state: string): void {
            if (root.target) {
                root.flush();
                root.target = null;
            }
            root.setNoParticles(state === "toggle" ? !root.noParticles : state === "off");
        }

        // the scene's settings as name = value, one a line
        function list(): string {
            if (root.target) {
                root.flush();
                root.target = null;
            }
            if (!root.loaded) {
                root.load();
                return root.weId ? "reading the scene's settings, ask again" : "no scene playing";
            }
            return root.rows.filter(r => r.type !== "text" && r.type !== "group").map(r => `${r.name} = ${r.value}`).join("\n");
        }

        // back to the scene's own settings
        function defaults(): void {
            if (root.target) {
                root.flush();
                root.target = null;
            }
            if (root.weId)
                root.reset();
        }

        // opens the strip with the Scene panel
        function panel(): void {
            root.flush();
            root.target = null;
            root.panelOpen = true;
            root.load();
            const screenState = ShellState.forActive();
            if (!screenState)
                return;
            const strip = `${GlobalConfig.launcher.actionPrefix}wallpaper `;
            screenState.launcher = true;
            ShellState.launcherPrefill = ""; // a change, so an open drawer's search bar takes it too
            ShellState.launcherPrefill = strip;
        }
    }

    onWhatChanged: paused = false

    // another scene (or none): its own settings, read again
    onWeIdChanged: {
        restartTimer.stop();
        pending = {};
        pendingReset = false;
        properties = [];
        values = {};
        propsProc.forId = "";
        if (panelOpen)
            load();
    }

    Timer {
        id: restartTimer

        interval: 700
        onTriggered: root._restart()
    }

    Process {
        id: saveProc

        onExited: root.restarting = false
    }

    Process {
        id: particlesProc

        onExited: {
            root.restarting = false;
            skwdConfig.reload(); // back to what's saved, should the write have failed
        }
    }

    // skwd-wall's settings: only whether particles are off is read here
    FileView {
        id: skwdConfig

        path: root.skwdConfigPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.noParticles = JSON.parse(text()).we_render?.disableParticles === true;
            } catch (e) {}
        }
    }

    Process {
        id: propsProc

        property string forId

        command: ["skwd", "wall", "we_properties", JSON.stringify({
                we_id: forId
            })]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                if (propsProc.forId !== root.weId)
                    return;
                try {
                    const data = JSON.parse(text);
                    root.properties = data.properties ?? [];
                    const saved = data.values && typeof data.values === "object" && !root.pendingReset ? data.values : {};
                    const changed = root.pendingReset || Object.keys(root.pending).length > 0;
                    root.values = Object.assign({}, saved, root.pending);
                    root.pending = {};
                    root.pendingReset = false;
                    if (changed)
                        restartTimer.restart();
                } catch (e) {
                    root.properties = [];
                    root.values = {};
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.loading = false;
        }
    }

    // skwd's per-screen sound for the screens playing this scene / video
    FileView {
        id: outputsFile

        path: root.outputsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let data;
            try {
                data = JSON.parse(text());
            } catch (e) {
                return;
            }
            const audio = {};
            let anyOn = false;
            for (const screen in data) {
                const e = data[screen];
                if (!e || typeof e !== "object" || screen === "*")
                    continue;
                const mine = root.weId ? e.type === "we" && e.we_id === root.weId : e.type === "video";
                if (!mine)
                    continue;
                audio[screen] = {
                    mute: e.mute ?? true,
                    volume: e.volume
                };
                if (e.mute === false)
                    anyOn = true;
                if (typeof e.volume === "number")
                    root.volume = e.volume;
            }
            root.audio = audio;
            root.muted = !anyOn;
        }
    }

    // this session's players: a stopped one (state T) means paused
    readonly property string players: `for p in $(pgrep -x skwd-paper) $(pgrep -f '^[^ ]*linux-wallpaperengine'); do
  tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && echo $p
done; true`

    Process {
        id: pauseCheck

        command: ["sh", "-c", `for p in $(${root.players}); do awk '{print $3}' /proc/$p/stat; done`]
        stdout: StdioCollector {
            onStreamFinished: {
                const states = text.split("\n").filter(s => s);
                root.paused = states.length > 0 && states.every(s => s === "T");
            }
        }
    }

    Process {
        id: signalProc

        property string sig: "CONT"

        command: ["sh", "-c", `for p in $(${root.players}); do kill -${sig} $p; done; true`]
    }
}
