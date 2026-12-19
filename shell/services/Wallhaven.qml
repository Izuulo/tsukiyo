pragma Singleton

// Izuulo/caelestia: the Wallhaven tab of the >wallpaper strip (rice piece 3, step 3).
// Ported from yomichi's picker (shell/wallpicker/qml/wallpaper/WallhavenService.qml): the same search request
// (wallhaven.cc API v1, SFW, yomichi's colour buckets mapped to Wallhaven's palette) and the same checked download
// (curl to a .tmp, must be an image, then moved into the wallpaper folder as wallhaven-<id>.<ext>).
// API key: $WALLHAVEN_API_KEY, else skwd-wall's config (`wallhaven.apiKey`), as in yomichi.
// Every download is imported into skwd-daemon (`skwd wall import`), so yomichi's picker has it too.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property string query: ""
    property string sorting: "toplist" // toplist / date_added / relevance
    property string categories: "111" // general, anime, people
    property int colour: -1 // yomichi bucket 0-11, 12 = grey
    property string purity: "100" // sfw, sketchy, nsfw (nsfw needs the API key)
    property string atleast: "" // minimum resolution, e.g. "2560x1440"; "" = any
    property string ratios: "" // e.g. "16x9"; "" = any
    property string apiKey: Quickshell.env("WALLHAVEN_API_KEY") || skwdKey

    property var results: []
    property int page: 1
    property int lastPage: 1
    property bool loading: false
    property string error: ""
    property bool wanted: false // the tab is open: search on changes

    property var local: ({}) // wallhaven id -> file already in the wallpaper folder
    property var status: ({}) // wallhaven id -> "downloading" / "done" / "error"
    property var progress: ({}) // wallhaven id -> 0..1

    signal downloaded(string id, string file, bool andApply)

    readonly property string dir: Paths.wallsdir
    readonly property string userAgent: "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    readonly property var colours: ["cc0000", "ff6600", "ffcc33", "77cc33", "669900", "66cccc", "0099cc", "0066cc", "333399", "663399", "993399", "ea4c88", "999999"]
    property string skwdKey: ""

    function url(): string {
        const p = [`categories=${categories}`, `purity=${purity}`, `sorting=${sorting}`, "order=desc", `page=${page}`];
        if (query)
            p.push(`q=${encodeURIComponent(query)}`);
        if (sorting === "toplist")
            p.push("topRange=1y"); // always the widest window, so the most posts show up
        if (atleast)
            p.push(`atleast=${atleast}`);
        if (ratios)
            p.push(`ratios=${ratios}`);
        if (colour >= 0 && colour < colours.length)
            p.push(`colors=${colours[colour]}`);
        if (apiKey)
            p.push(`apikey=${apiKey}`);
        return `https://wallhaven.cc/api/v1/search?${p.join("&")}`;
    }

    function search(): void {
        page = 1;
        results = [];
        error = "";
        if (searchProc.running) {
            restart = true; // the answer in flight is for old settings: drop it and ask again
            return;
        }
        loading = true;
        searchProc.command = ["curl", "-fsSL", "-A", userAgent, url()];
        searchProc.running = true;
    }

    function loadMore(): void {
        if (loading || page >= lastPage)
            return;
        page++;
        loading = true;
        searchProc.command = ["curl", "-fsSL", "-A", userAgent, url()];
        searchProc.running = true;
    }

    property bool restart: false

    // id: wallhaven id, full: the image URL (w.wallhaven.cc only), andApply: apply once it's here
    function download(id: string, full: string, andApply: bool): void {
        const safe = id.replace(/[^a-zA-Z0-9]/g, "");
        if (!safe)
            return;
        if (local[safe]) {
            downloaded(safe, local[safe], andApply);
            return;
        }
        if (status[safe] === "downloading")
            return;
        let u;
        try {
            u = new URL(full);
        } catch (e) {
            return;
        }
        if (u.protocol !== "https:" || u.hostname !== "w.wallhaven.cc")
            return;
        let ext = full.split(".").pop().split("?")[0].toLowerCase();
        if (!["jpg", "jpeg", "png", "webp"].includes(ext))
            ext = "jpg";
        setStatus(safe, "downloading");
        dlComp.createObject(root, {
            whId: safe,
            src: full,
            dest: `${dir}/wallhaven-${safe}.${ext}`,
            andApply
        });
    }

    function setStatus(id: string, s: string): void {
        const o = Object.assign({}, status);
        o[id] = s;
        status = o;
    }

    function rescan(): void {
        scanProc.running = true;
    }

    onQueryChanged: if (wanted) debounce.restart()
    onSortingChanged: if (wanted) search()
    onCategoriesChanged: if (wanted) search()
    onColourChanged: if (wanted) search()
    onPurityChanged: if (wanted) search()
    onAtleastChanged: if (wanted) search()
    onRatiosChanged: if (wanted) search()
    onWantedChanged: if (wanted) {
        rescan();
        search();
    }

    Timer {
        id: debounce

        interval: 400
        onTriggered: if (root.wanted) root.search()
    }

    FileView {
        path: `${Quickshell.env("HOME")}/.config/skwd-wall/config.json`
        printErrors: false
        onLoaded: {
            try {
                root.skwdKey = JSON.parse(text()).wallhaven?.apiKey ?? "";
            } catch (e) {
                root.skwdKey = "";
            }
        }
    }

    Process {
        id: searchProc

        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            root.loading = false;
            if (root.restart) {
                root.restart = false;
                root.search();
                return;
            }
            if (code !== 0) {
                root.error = qsTr("Can't reach wallhaven.cc");
                return;
            }
            let json;
            try {
                json = JSON.parse(out.text);
            } catch (e) {
                root.error = qsTr("Wallhaven sent something odd");
                return;
            }
            if (json.error) {
                root.error = json.error;
                return;
            }
            const items = (json.data ?? []).map(i => ({
                        id: i.id,
                        full: i.path,
                        thumb: i.thumbs?.large ?? i.thumbs?.small ?? "",
                        thumbOrig: i.thumbs?.original ?? "", // the only thumbnail in the picture's own shape (large is a 16:9 crop)
                        resolution: i.resolution ?? "",
                        category: i.category ?? "",
                        purity: i.purity ?? "",
                        views: i.views ?? 0,
                        favourites: i.favorites ?? 0,
                        size: i.file_size ?? 0,
                        fileType: i.file_type ?? "",
                        ratio: i.ratio ?? "",
                        created: i.created_at ?? "",
                        source: i.source ?? "",
                        url: i.url ?? "",
                        colours: i.colors ?? []
                    }));
            root.results = root.page === 1 ? items : root.results.concat(items);
            root.lastPage = json.meta?.last_page ?? 1;
            root.error = "";
        }
    }

    Process {
        id: scanProc

        command: ["find", root.dir, "-maxdepth", "1", "-name", "wallhaven-*", "-not", "-name", "*.tmp"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ids = {};
                for (const f of text.split("\n")) {
                    const m = f.match(/\/wallhaven-([a-zA-Z0-9]+)\.[a-z]+$/);
                    if (m)
                        ids[m[1]] = f;
                }
                root.local = ids;
            }
        }
    }

    Component {
        id: dlComp

        // curl to .tmp → must be an image → mv into place → skwd import (→ .webp when skwd optimizes new pictures):
        // the file that exists afterwards is printed and is what gets applied. Removes itself.
        Process {
            id: dl

            property string whId
            property string src
            property string dest
            property bool andApply

            command: ["sh", "-c", `set -e
tmp="$2.tmp"
curl -#fSL -A "$3" -o "$tmp" "$1" || { rm -f "$tmp"; exit 1; }
case $(file --brief --mime-type "$tmp") in image/*) ;; *) rm -f "$tmp"; exit 2 ;; esac
mv -f "$tmp" "$2"
skwd wall import "{\\"path\\":\\"$2\\"}" >/dev/null 2>&1 || true
# skwd-daemon's autoOptimizeImages turns new pictures into .webp a little later and deletes the original:
# wait for that copy, so Caelestia isn't handed a file that is about to go
opt=$(python3 -I -c 'import json,os,sys; print(json.load(open(os.path.expanduser("~/.config/skwd-wall/config.json"))).get("performance",{}).get("autoOptimizeImages",False))' 2>/dev/null) || true
webp="\${2%.*}.webp"
if [ "$opt" = True ] && [ "$2" != "$webp" ]; then
  for _ in $(seq 100); do
    [ -f "$webp" ] && [ ! -f "$2" ] && { echo "$webp"; exit 0; }
    sleep 0.2
  done
fi
[ -f "$2" ] && { echo "$2"; exit 0; }
[ -f "$webp" ] && { echo "$webp"; exit 0; }
exit 3`, "sh", src, dest, root.userAgent]
            running: true
            stdout: StdioCollector {
                id: dlOut
            }
            stderr: SplitParser {
                splitMarker: "\r"
                onRead: data => {
                    const m = data.match(/([\d.]+)\s*%/);
                    if (m) {
                        const p = Object.assign({}, root.progress);
                        p[dl.whId] = parseFloat(m[1]) / 100;
                        root.progress = p;
                    }
                }
            }
            onExited: code => {
                const file = dlOut.text.trim();
                if (code === 0 && file) {
                    const l = Object.assign({}, root.local);
                    l[dl.whId] = file;
                    root.local = l;
                    root.setStatus(dl.whId, "done");
                    root.downloaded(dl.whId, file, dl.andApply);
                } else {
                    root.setStatus(dl.whId, "error");
                }
                dl.destroy();
            }
        }
    }
}
