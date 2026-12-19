pragma Singleton

// tsukiyo: the wallpaper library's data for the >wallpaper strip (rice piece 3, step 1).
// Reads skwd-daemon (`skwd wall list`: type, tags, colour bucket, favourite, thumbnails) and filters by
// tab (all / static / animated / recent) and search words (names, tags, colour names, fav); see utils/scripts/wallsearch.js.
// Without skwd-daemon `available` stays false and the strip shows Caelestia's own list, unfiltered.

import "../utils/scripts/wallsearch.js" as WallSearch
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.utils

Singleton {
    id: root

    property bool available: false
    property var meta: ({}) // file name / Workshop id -> skwd entry
    property var extras: [] // videos and Wallpaper Engine scenes (not in Caelestia's file list)
    // Workshop id -> {title, tags} from the item's project.json. skwd names a Workshop item by its id, so without this
    // a scene is labelled "3509516240" and a search for a word in its title ("asa") can't find it.
    property var weTitles: ({})

    property string tab: "all"
    property int recentHours: 24 // the Recent tab only shows what came in within this many hours
    property string remote: "" // the download window is open on this source: "wallhaven" | "workshop" (DownloadBrowser sets it)

    // Strip entries: plain objects with path (what CachingImage shows), relativePath (label), file (picture to
    // apply), type, tags, favourite, key (skwd name).
    readonly property var entries: {
        const out = [];
        for (const w of Wallpapers.list) {
            const fileName = w.path.slice(w.path.lastIndexOf("/") + 1); // skwd keys pictures by file name
            const m = meta[fileName] ?? null;
            out.push({
                path: w.path,
                file: w.path,
                relativePath: w.relativePath,
                key: fileName,
                type: "static",
                tags: m ? m.tags : [],
                bucket: m ? m.bucket : -1,
                favourite: m ? m.favourite : false,
                uses: m ? m.uses : 0,
                mtime: m ? m.mtime : 0
            });
        }
        return out.concat(extras);
    }

    // An engine entry with its Workshop title as the label (searched and shown) and project.json's tags added.
    function withTitle(e: var): var {
        const t = e.type === "we" ? weTitles[e.weId] : null;
        if (!t)
            return e;
        return Object.assign({}, e, {
            relativePath: t.title || e.relativePath,
            tags: e.tags.concat(t.tags.filter(x => !e.tags.includes(x)))
        });
    }

    function bucketOf(hue: int): int {
        return hue === 99 ? 12 : hue;
    }

    // The Wallhaven tab: wallhaven.cc results (Wallhaven.qml runs the search).
    // Only the results shape the model: download state is read per thumbnail, so a download doesn't rebuild the strip.
    readonly property var wallhavenEntries: Wallhaven.results.map(r => ({
                path: r.thumb,
                full: r.full,
                orig: r.thumbOrig,
                relativePath: "", // no resolution / category label under the thumbnail
                resolution: r.resolution,
                stats: r,
                key: r.id,
                type: "wallhaven",
                tags: [],
                bucket: -1,
                favourite: false,
                uses: 0
            }))

    // The Workshop tab: Steam Workshop results (Workshop.qml searches; skwd-daemon downloads).
    readonly property var workshopEntries: Workshop.results.map(r => ({
                path: r.preview,
                relativePath: [r.title, r.kind, r.favourites ? Workshop.count(r.favourites) + " ♥" : ""].filter(x => x).join(" · "),
                key: r.id,
                size: r.size,
                title: r.title,
                stats: r,
                type: "workshop",
                tags: r.tags,
                bucket: -1,
                favourite: false,
                uses: 0
            }))

    // a Workshop item to apply once skwd-daemon lists it (it adds new items from its folder watcher)
    property string applyWhenListed: ""
    property int listTries: 0

    Binding {
        target: Workshop
        property: "wanted"
        value: root.remote === "workshop"
    }

    Binding {
        target: Wallhaven
        property: "wanted"
        value: root.remote === "wallhaven"
    }

    function query(search: string): var {
        const parsed = WallSearch.parse(search);
        const found = entries.filter(e => WallSearch.matches(e, parsed, tab));
        return tab === "recent" ? WallSearch.recent(found, 40, Date.now() / 1000 - recentHours * 3600) : found;
    }

    // Pictures and videos go to Caelestia through yomichi's wallfx: its outline transition plays on its own layer
    // while Caelestia switches underneath (`wallfx apply`, WALLFX_TARGET=caelestia). A video plays on its first
    // frame, which becomes Caelestia's picture (colours), then skwd-daemon plays the video under the shell
    // (Wallpapers.video). An Engine scene does the same on its Workshop preview (wallfx finds it; the thumbnail is
    // the fallback still). Without wallfx: a plain set, or for a video / scene skwd's apply with the colours as they are.
    function apply(entry: var): void {
        if (entry.type === "wallhaven") {
            Wallhaven.download(entry.key, entry.full, true); // applied when it's here (onDownloaded)
            return;
        }
        if (entry.type === "workshop") {
            Workshop.download(entry.key, true); // applied once skwd lists it (onDownloaded)
            return;
        }
        WallScene.resume(); // tsukiyo: a paused player must run again before it is replaced
        const we = entry.type === "we";
        if (we ? !entry.weId : entry.type !== "static" && entry.type !== "video" || !entry.file)
            return;
        fxProc.file = we ? entry.path : entry.file;
        fxProc.weId = we ? entry.weId : "";
        fxProc.video = entry.type !== "static";
        fxProc.running = false;
        fxProc.running = true;
    }

    // shift ↵ in the Wallhaven / Workshop tab: download (into skwd), not applied
    function download(entry: var): void {
        if (entry.type === "wallhaven")
            Wallhaven.download(entry.key, entry.full, false);
        else if (entry.type === "workshop")
            Workshop.download(entry.key, false);
    }

    function applyListed(): void {
        if (!applyWhenListed)
            return;
        const e = extras.find(x => x.weId === applyWhenListed);
        if (e) {
            applyWhenListed = "";
            apply(e);
        } else if (listTries++ < 30) {
            listRetry.restart(); // skwd is still reading the new item (thumbnail, type)
        } else {
            applyWhenListed = "";
        }
    }

    // A Wallhaven / Workshop entry: "local" (it's in the folder), "downloading" (queued too), "error", or "" (not here yet).
    // Reads the services' maps, so a binding that calls this updates as downloads progress.
    function remoteState(entry: var): string {
        const k = entry.key;
        if (entry.type === "workshop") {
            const s = Workshop.status[k] ?? "";
            return Workshop.local[k] || s === "done" ? "local" : s === "queued" || s === "downloading" ? "downloading" : s === "error" || s === "auth_error" ? "error" : "";
        }
        return Wallhaven.local[k] ? "local" : Wallhaven.status[k] ?? "";
    }

    function remoteProgress(entry: var): real {
        return (entry.type === "workshop" ? Workshop.progress : Wallhaven.progress)[entry.key] ?? 0;
    }

    function toggleFavourite(entry: var): void {
        const fav = !entry.favourite;
        favProc.command = ["skwd", "wall", "set_favourite", JSON.stringify({
                key: entry.key,
                favourite: fav
            })];
        favProc.running = true;
        if (meta[entry.key])
            meta[entry.key].favourite = fav;
        extras = extras.map(e => e.key === entry.key ? Object.assign({}, e, {
                favourite: fav
            }) : e);
        metaChanged();
    }

    // Permanently deletes a wallpaper from disk (the picture, the video file, or the Workshop item's folder) and
    // tells skwd-daemon to forget it; a Workshop item is also unsubscribed so Steam doesn't download it again. Not recoverable from the Trash. Remote results (Wallhaven / Workshop) can't be deleted.
    function remove(entry: var): bool {
        const type = entry.type ?? "static";
        let target = "";
        if (type === "static")
            target = entry.path ?? "";
        else if (type === "video")
            target = entry.file ?? "";
        else if (type === "we")
            target = /^[0-9]+$/.test(entry.weId ?? "") ? `${Workshop.weDir.replace(/\/+$/, "")}/${entry.weId}` : "";
        if (!target || target.charAt(0) !== "/" || target === "/" || delProc.running)
            return false;
        // a plain wallpaper must live in the wallpaper folder; nothing else is ever removed by path
        if (type === "static" && !target.startsWith(Paths.wallsdir + "/"))
            return false;
        delProc.command = ["sh", "-c", `if [ "$3" = we ]; then rm -rf -- "$1"; else rm -f -- "$1"; fi
skwd wall delete "$2" >/dev/null 2>&1; true`, "sh", target, JSON.stringify(type === "we" ? {
                name: entry.key,
                type,
                we_id: entry.weId
            } : {
                name: entry.key,
                type
            }), type];
        // gone from the strip at once; the daemon's list and the file watcher catch up behind it
        extras = extras.filter(e => e.key !== entry.key || e.type !== type);
        delProc.running = true;
        // a Workshop item comes back unless Steam is told to unsubscribe (queued until Steam runs: bin/we-unsubscribe)
        if (type === "we")
            Quickshell.execDetached(["sh", "-c", `exec "$HOME/.local/bin/we-unsubscribe" "$1" >/dev/null 2>&1`, "sh", entry.weId]);
        return true;
    }

    Process {
        id: delProc

        onExited: root.refresh()
    }

    function refresh(): void {
        listProc.running = true;
        titleProc.running = true;
    }

    Component.onCompleted: refresh()

    Connections {
        function onDownloaded(id: string, file: string, andApply: bool): void {
            root.refresh();
            if (andApply)
                root.apply({
                    type: "static",
                    file
                });
        }

        target: Wallhaven
    }

    Connections {
        function onDownloaded(id: string, andApply: bool): void {
            if (andApply) {
                root.applyWhenListed = id;
                root.listTries = 0;
            }
            root.refresh();
        }

        target: Workshop
    }

    Timer {
        id: listRetry

        interval: 1000
        onTriggered: root.refresh()
    }

    Process {
        id: listProc

        command: ["skwd", "wall", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                let data;
                try {
                    data = JSON.parse(text);
                } catch (e) {
                    root.available = false;
                    Wallpapers.previewPicture = true;
                    return;
                }
                const meta = {};
                const extras = [];
                for (const w of data.wallpapers ?? []) {
                    // skwd gives tags as an array or as a JSON string, depending on who wrote them
                    let tags = w.tags ?? [];
                    if (typeof tags === "string")
                        try {
                            tags = JSON.parse(tags || "[]");
                        } catch (e) {
                            tags = [];
                        }
                    if (!Array.isArray(tags))
                        tags = [];
                    const m = {
                        tags,
                        bucket: root.bucketOf(w.hue ?? 99),
                        favourite: !!w.favourite,
                        uses: w.apply_count ?? 0,
                        mtime: w.mtime ?? 0 // when it landed in the folder (seconds): the Recent tab
                    };
                    meta[w.name] = m;
                    if (w.type === "video" || w.type === "we")
                        extras.push(root.withTitle({
                            path: w.thumb || w.thumb_sm,
                            file: w.video_file || "",
                            relativePath: w.name, // the title (the badge says video / scene); searched like the tags
                            key: w.name,
                            weId: w.we_id || "",
                            type: w.type,
                            tags,
                            bucket: m.bucket,
                            favourite: m.favourite,
                            uses: m.uses,
                            mtime: m.mtime
                        }));
                }
                root.meta = meta;
                root.extras = extras;
                root.available = true;
                Wallpapers.previewPicture = false; // the outline plays from the picture on screen
                root.applyListed();
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.available = false;
                Wallpapers.previewPicture = true;
            }
        }
    }

    // Titles and tags of the downloaded Workshop items (their project.json).
    Process {
        id: titleProc

        command: ["python3", "-c", `import json,os,sys
d=sys.argv[1];out={}
for n in os.listdir(d):
    try:
        j=json.load(open(os.path.join(d,n,'project.json'),encoding='utf-8-sig'))
        out[n]={'title':str(j.get('title') or ''),'tags':[str(t).lower() for t in (j.get('tags') or [])]}
    except Exception:
        pass
print(json.dumps(out))`, Workshop.weDir]
        stdout: StdioCollector {
            onStreamFinished: {
                let titles;
                try {
                    titles = JSON.parse(text);
                } catch (e) {
                    return;
                }
                root.weTitles = titles;
                root.extras = root.extras.map(e => root.withTitle(e));
            }
        }
    }

    Process {
        id: favProc
    }

    // tsukiyo: full-size stills for the strip's video / scene cards (`wallfx stills`: the video's frame, the
    // scene rendered at screen size, else its Workshop preview), so a card isn't a 640×360 thumbnail of a
    // square preview. still(entry) is "" until wallfx answers (then `stills` changes and bindings follow).
    property var stills: ({})
    property var stillPending: ({})

    function still(e: var): string {
        if (!e || (e.type !== "video" && e.type !== "we"))
            return "";
        const k = e.weId ? "we:" + e.weId : (e.file || e.key || "");
        if (!k)
            return "";
        const s = stills[k];
        if (s !== undefined)
            return s;
        // asked outside the binding that called this (it reads / starts the process)
        if (!stillPending[k]) {
            stillPending[k] = true;
            Qt.callLater(root.askStill, k, e.file || "", e.weId ? String(e.weId) : "");
        }
        return "";
    }

    function askStill(k: string, file: string, weId: string): void {
        if (stillProc.deaths >= 2)
            return;
        const req = {
            key: k
        };
        if (file)
            req.video = file;
        if (weId)
            req.we = weId;
        const line = JSON.stringify(req) + "\n";
        if (stillProc.running)
            stillProc.write(line);
        else {
            stillProc.queued += line;
            stillProc.running = true;
        }
    }

    Process {
        id: stillProc

        property string queued: ""
        property int deaths: 0

        stdinEnabled: true
        command: ["sh", "-c", `for f in "$WALLFX" "$(realpath "$1" 2>/dev/null)/../wallpaper/wallfx/wallfx" \
"$HOME/tsukiyo/wallpaper/wallfx/wallfx" "$(command -v wallfx)"; do
  [ -n "$f" ] && [ -x "$f" ] && exec nice -n 10 "$f" stills
done
exit 127`, "sh", Quickshell.shellDir]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const a = JSON.parse(data);
                    const next = Object.assign({}, root.stills);
                    next[a.key] = a.still || "";
                    delete root.stillPending[a.key];
                    root.stills = next;
                } catch (e) {}
            }
        }
        onStarted: {
            if (queued) {
                stillProc.write(queued);
                queued = "";
            }
        }
        onExited: {
            root.stillPending = {};
            deaths++;
        }
    }

    // wallfx: $WALLFX, else this repo's copy (wallpaper/wallfx, next to shell/), else ~/tsukiyo's, else PATH.
    // 127 = no wallfx anywhere.
    Process {
        id: fxProc

        property string file
        property string weId
        property bool video

        command: ["sh", "-c", `for f in "$WALLFX" "$(realpath "$1" 2>/dev/null)/../wallpaper/wallfx/wallfx" \
"$HOME/tsukiyo/wallpaper/wallfx/wallfx" "$(command -v wallfx)"; do
  [ -n "$f" ] && [ -x "$f" ] && WALLFX_TARGET=caelestia exec "$f" apply --extra "$3" "$2"
done
exit 127`, "sh", Quickshell.shellDir, file, JSON.stringify(weId ? {
                _we: weId
            } : {})]
        onExited: code => {
            if (code === 0)
                return;
            if (!video) {
                Wallpapers.setWallpaper(file);
                return;
            }
            if (code !== 127) // wallfx ran and did its own plain change
                return;
            Quickshell.execDetached(["skwd", "wall", "apply", JSON.stringify(weId ? {
                    type: "we",
                    we_id: weId,
                    screens: Quickshell.screens.map(s => s.name) // a scene renders only on the screens given
                } : {
                    type: "video",
                    path: file
                })]);
            Wallpapers.videoOn("", weId ? {
                type: "we",
                we_id: weId
            } : {
                type: "video",
                path: file
            });
        }
    }
}
