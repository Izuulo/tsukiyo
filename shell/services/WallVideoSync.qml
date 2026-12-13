// Izuulo/caelestia: keeps skwd-daemon's player in line with what Caelestia shows (rice piece 3, step 4).
// skwd-daemon restores its last wallpaper when it starts, and that state is shared with yomichi, so after a dots switch
// it would play yomichi's last video or scene over Caelestia's picture. Caelestia's own state wins:
//   - a picture (Wallpapers.video off): this session's players are stopped (skwd-paper, linux-wallpaperengine, and
//     awww-daemon, which a restored picture starts on the Background layer);
//   - a video / scene (Wallpapers.videoWhat): it's applied again through skwd if skwd has something else.
// Checked when Caelestia starts, a few seconds after it reaches the daemon (its restore), and on every wall.applied.
// While a video / scene is chosen its player is also watched: skwd reports a scene applied even when
// linux-wallpaperengine dies loading it, so a player missing for a few checks sets Wallpapers.playerDead and the
// picture is drawn instead of a bare screen. A player that turns up later clears it.

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property var wallpapers // the Wallpapers singleton (video, videoWhat, videoKnown, videoOff())

    readonly property string sockPath: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/skwd/daemon.sock`
    readonly property string lastPath: `${Quickshell.env("HOME")}/.cache/skwd-wall/last-wallpaper.json`

    // skwd's last apply as {type, path, we_id}, or null when unknown
    function same(last: var, what: var): bool {
        if (!last || last.type !== what.type)
            return false;
        return what.type === "we" ? String(last.we_id) === String(what.we_id) : last.path === what.path;
    }

    function reconcile(last: var): void {
        if (!wallpapers.videoKnown)
            return;
        if (!wallpapers.video) {
            stop.running = true;
            return;
        }
        const what = wallpapers.videoWhat;
        if (!what || !what.type || same(last, what))
            return; // nothing known to compare (an old flag), or skwd already plays it
        reapply.what = what;
        reapply.running = true;
    }

    function check(): void {
        lastFile.reload();
        Qt.callLater(() => root.reconcile(root.parseLast(lastFile.text())));
    }

    function parseLast(text: string): var {
        try {
            return JSON.parse(text);
        } catch (e) {
            return null;
        }
    }

    Connections {
        function onVideoKnownChanged(): void {
            root.check();
        }

        target: root.wallpapers
    }

    FileView {
        id: lastFile

        path: root.lastPath
        printErrors: false
        blockLoading: true
    }

    // Only this session's processes (same XDG_RUNTIME_DIR): a nested test shell must not touch the real desktop.
    Process {
        id: stop

        command: ["sh", "-c", `for p in $(pgrep -x skwd-paper) $(pgrep -f '^[^ ]*linux-wallpaperengine') $(pgrep -x awww-daemon); do
  tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && kill $p
done; true`]
    }

    Process {
        id: reapply

        property var what

        command: ["sh", "-c", `for p in $(pgrep -x skwd-paper) $(pgrep -f '^[^ ]*linux-wallpaperengine'); do
  tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && kill $p
done
exec skwd wall apply "$1"`, "sh", JSON.stringify(what?.type === "we" ? {
                type: "we",
                we_id: String(what.we_id),
                screens: Quickshell.screens.map(s => s.name) // a scene renders only on the screens given
            } : {
                type: "video",
                path: what?.path ?? ""
            })]
        onExited: code => {
            if (code !== 0) // gone (deleted, unsubscribed): show the picture (its first frame) instead
                root.wallpapers.videoOff();
        }
    }

    // Is this session's player for what's chosen running? linux-wallpaperengine for a scene, skwd-paper for a video.
    property int misses: 0
    readonly property int missesToDead: 3 // ~9 s: a player being (re)started isn't taken for a dead one

    Process {
        id: alive

        command: ["sh", "-c", `for p in $(if [ "$1" = we ]; then pgrep -f '^[^ ]*linux-wallpaperengine'; else pgrep -x skwd-paper; fi); do
  tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && exit 0
done; exit 1`, "sh", root.wallpapers.videoWhat?.type === "we" ? "we" : "video"]
        onExited: code => {
            if (code === 0) {
                root.misses = 0;
                root.wallpapers.playerDead = false;
            } else if (++root.misses >= root.missesToDead) {
                root.wallpapers.playerDead = true;
            }
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.wallpapers.video && !reapply.running
        onRunningChanged: root.misses = 0
        onTriggered: {
            if (!alive.running)
                alive.running = true;
        }
    }

    // wall.applied events, and a check a little after each (re)connect: the daemon restores right after it starts
    Socket {
        id: sock

        path: root.sockPath
        parser: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.event === "skwd.wall.applied")
                    root.reconcile(m.data);
            }
        }
        onConnectionStateChanged: {
            if (!connected)
                return;
            write(JSON.stringify({
                method: "subscribe",
                params: {
                    events: ["skwd.wall.applied"]
                },
                id: 1
            }) + "\n");
            flush();
            afterRestore.restart();
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: !sock.connected
        onTriggered: sock.connected = true
    }

    Timer {
        id: afterRestore

        interval: 3000
        onTriggered: root.check()
    }

    Component.onCompleted: sock.connected = true
}
