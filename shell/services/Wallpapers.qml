pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Models
import qs.services
import qs.utils

Searcher {
    id: root

    readonly property string currentNamePath: `${Paths.state}/wallpaper/path.txt`
    readonly property list<string> smartArg: GlobalConfig.services.smartScheme ? [] : ["--no-smart"]
    readonly property string fallback: Quickshell.shellPath("assets/wallpaper.webp")

    property bool showPreview: false
    // Izuulo/caelestia: false while WallMeta's route applies pictures (wallfx's outline starts from the old one),
    // so browsing previews only the colours.
    property bool previewPicture: true
    // Izuulo/caelestia: scrolling the strip previews the picture only; the shell's colours (borders, accents) change
    // when a wallpaper is applied, not on every one the strip passes.
    property bool previewColours: false
    readonly property string current: showPreview && previewPicture ? previewPath : actualCurrent
    property string previewPath
    property string actualCurrent
    property bool previewColourLock
    property bool pendingPreviewClear
    // Izuulo/caelestia: a video or Wallpaper Engine scene plays under the shell (skwd-daemon's player, Background
    // layer). The picture stays current (its first frame, for colours) but isn't drawn. Kept across restarts.
    property bool video: false
    property var videoWhat: null // {type: "video", path} / {type: "we", we_id}: what skwd plays (WallVideoSync)
    property bool videoKnown: false // the flag has been read
    // Izuulo/caelestia: the player behind `video` isn't running (crashed on load, killed). Not saved: the video stays
    // chosen and is tried again next start; meanwhile Background draws the picture (its first frame / Workshop preview)
    // instead of leaving the screen bare. Kept by WallVideoSync.
    property bool playerDead: false
    readonly property string videoFlagPath: `${Paths.state}/wallpaper/video`

    // Izuulo/caelestia: wallfx (shell/wallpicker/wallfx) puts the subject in view on each screen: the part of the picture
    // every screen shows, {path, screens: {DP-1: {rect: [x, y, w, h] in the picture's 0..1 space, size: [w, h] of the
    // screen}}}. It holds only for `path`, and a screen whose size changed since gets the plain centred crop.
    readonly property string cropsPath: `${Paths.state}/wallpaper/crops.json`
    property var crops: ({
            path: "",
            screens: {}
        })

    // The window (x, y, w, h) of PATH a screen of this size shows, or null for the centred cover crop.
    function cropFor(path: string, screen: string, width: real, height: real): var {
        const e = crops.path === path ? crops.screens?.[screen] : null;
        if (!e || !Array.isArray(e.rect) || e.rect.length !== 4 || !(e.rect[2] > 0) || !(e.rect[3] > 0))
            return null;
        if (!e.size || Math.abs(e.size[0] - width) > 1 || Math.abs(e.size[1] - height) > 1)
            return null;
        return e.rect;
    }

    function getCategoryFor(w: FileSystemEntry): string {
        let category = w.parentDir.slice(Paths.wallsdir.length + 1);
        if (category.includes("/"))
            category = category.slice(0, category.indexOf("/"));
        return category;
    }

    function setRandom(): void {
        Quickshell.execDetached(["caelestia", "wallpaper", "-r", ...smartArg]);
    }

    function setWallpaper(path: string): void {
        stopVideo();
        actualCurrent = path;
        Quickshell.execDetached(["caelestia", "wallpaper", "-f", path, ...smartArg]);
    }

    // The video's first frame becomes the picture (colours follow); the player itself is started by the caller.
    // WHAT ({type, path} / {type, we_id}) is what it plays, so a restart can bring it back (WallVideoSync).
    function videoOn(frame: string, what: var): void {
        if (frame) {
            actualCurrent = frame;
            Quickshell.execDetached(["caelestia", "wallpaper", "-f", frame, ...smartArg]);
        }
        video = true;
        playerDead = false;
        videoWhat = what?.type ? what : null;
        videoFlag.setText(JSON.stringify(videoWhat ?? {}) + "\n");
    }

    function videoOff(): void {
        video = false;
        playerDead = false;
        videoWhat = null;
        videoFlag.setText("");
    }

    // A picture again: the picture comes back and the players go (skwd-daemon doesn't track Workshop video players).
    // Only this session's players (same XDG_RUNTIME_DIR): a nested test shell must not stop the real desktop's.
    function stopVideo(): void {
        if (!video)
            return;
        videoOff();
        Quickshell.execDetached(["sh", "-c", `for p in $(pgrep -x skwd-paper) $(pgrep -f '^[^ ]*linux-wallpaperengine'); do
  tr '\\0' '\\n' < /proc/$p/environ 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" && kill $p
done; true`]);
    }

    function preview(path: string): void {
        previewPath = path;
        showPreview = true;

        if (previewColours && Colours.scheme === "dynamic")
            getPreviewColoursProc.running = true;
    }

    function stopPreview(): void {
        showPreview = false;
        if (previewColourLock)
            pendingPreviewClear = true;
        else
            Colours.showPreview = false;
    }

    onPreviewColourLockChanged: {
        if (!previewColourLock && pendingPreviewClear)
            Colours.showPreview = false;
    }

    list: wallpapers.entries
    key: "relativePath"
    useFuzzy: GlobalConfig.launcher.useFuzzy.wallpapers
    extraOpts: useFuzzy ? ({}) : ({
            forward: false
        })

    IpcHandler {
        function get(): string {
            return root.actualCurrent;
        }

        function set(path: string): void {
            root.setWallpaper(path);
        }

        function list(): string {
            return root.list.map(w => w.path).join("\n");
        }

        // Izuulo/caelestia: a video / scene is playing underneath (FRAME: its first frame, for colours; "" keeps
        // the picture; WHAT: JSON {type: "video", path} / {type: "we", we_id}); videoOff shows the picture again
        // without stopping anything.
        function videoOn(frame: string, what: string): void {
            let w = null;
            try {
                w = JSON.parse(what || "null");
            } catch (e) {}
            root.videoOn(frame, w);
        }

        function videoOff(): void {
            root.videoOff();
        }

        function isVideo(): bool {
            return root.video;
        }

        target: "wallpaper"
    }

    FileView {
        path: root.cropsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const c = JSON.parse(text());
                root.crops = {
                    path: c.path ?? "",
                    screens: c.screens ?? {}
                };
            } catch (e) {
                root.crops = {
                    path: "",
                    screens: {}
                };
            }
        }
        onLoadFailed: root.crops = {
            path: "",
            screens: {}
        }
    }

    FileView {
        path: root.currentNamePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let wall = text().trim();
            if (!wall) {
                wall = root.fallback;
                Quickshell.execDetached(["caelestia", "wallpaper", "-f", root.fallback, ...root.smartArg]);
            }
            root.actualCurrent = wall;
            root.previewColourLock = false;
        }
        onLoadFailed: {
            root.actualCurrent = root.fallback;
            root.previewColourLock = false;
            Quickshell.execDetached(["caelestia", "wallpaper", "-f", root.fallback, ...root.smartArg]);
        }
    }

    FileView {
        id: videoFlag

        path: root.videoFlagPath
        printErrors: false
        onLoaded: {
            const t = text().trim();
            let w = null;
            try {
                w = JSON.parse(t);
            } catch (e) {}
            root.video = t !== "";
            root.videoWhat = w?.type ? w : null;
            root.videoKnown = true;
        }
        onLoadFailed: root.videoKnown = true
    }

    WallVideoSync {
        wallpapers: root
    }

    FileSystemModel {
        id: wallpapers

        recursive: true
        path: Paths.wallsdir
        filter: FileSystemModel.Images
    }

    Process {
        id: getPreviewColoursProc

        command: ["caelestia", "wallpaper", "-p", root.previewPath, ...root.smartArg]
        stdout: StdioCollector {
            onStreamFinished: {
                Colours.load(text, true);
                Colours.showPreview = true;
            }
        }
    }
}
