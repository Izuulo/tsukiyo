pragma Singleton

// Izuulo/caelestia: the Workshop tab of the >wallpaper strip (rice piece 3, step 4d).
// Ported from yomichi's picker (shell/wallpicker/qml/wallpaper/SteamWorkshopService.qml): the same Steam Web API
// search (IPublishedFileService/QueryFiles, Wallpaper Engine's app, adult tags left out) with skwd-wall's API key
// (`steam.apiKey`, read here and only ever sent to api.steampowered.com), and the same download: skwd-daemon's
// `steam download` (steamcmd or the Steam client, as skwd is set up), whose progress is in steam-dl-status.json.
// skwd-daemon watches the Workshop folder and lists a new item by itself; WallMeta applies it once it's there.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string query: ""
    property string sorting: "trend" // trend / new / toprated / popular
    property bool scenes: true
    property bool videos: true
    property string ratings: "100" // Everyone, Questionable, Mature: which age ratings show (the tags below are left out when off)
    property int days: 365 // how far back "trending" looks
    property bool wanted: false // the tab is open: search on changes

    property var results: []
    property int page: 1
    property bool more: false
    property bool loading: false
    property string error: ""

    property var local: ({}) // Workshop id -> true when it's in the Workshop folder
    property var status: ({}) // Workshop id -> skwd's status (queued / downloading / done / error / auth_error)
    property var progress: ({}) // Workshop id -> 0..1
    // skwd's line about the running download, or (loginNeeded) how to give steamcmd the Steam login it's missing
    readonly property string message: loginNeeded ? qsTr("Steam login needed: run `steamcmd +login %1 +quit` in a terminal, then click Download again").arg(steamUser || "<username>") : skwdMessage
    property string skwdMessage: ""
    property bool loginNeeded: false

    signal downloaded(string id, bool andApply)

    property string apiKey: ""
    property string steamUser: "" // skwd-wall's steam.username: steamcmd logs in as this (shown in the login hint)
    property string weDir: `${home}/.local/share/Steam/steamapps/workshop/content/431960`
    readonly property string home: Quickshell.env("HOME")
    readonly property string cacheDir: `${Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"}/skwd-wall`
    // tags left out per rating that is switched off (all three off is never allowed): the defaults, only "Everyone" on,
    // leave out exactly what the picker always did
    readonly property var ratingTags: [["Everyone"], ["Questionable", "Partial Nudity"], ["Mature", "NSFW", "Nudity", "Gore"]]
    readonly property var adult: ratingTags.filter((t, i) => ratings[i] !== "1").reduce((all, t) => all.concat(t), []) // (no Array.flat in QML)
    readonly property int perPage: 24
    property var wantApply: ({}) // Workshop id -> apply when it's here
    property bool restart: false

    function url(): string {
        const p = ["appid=431960", "return_previews=true", "return_tags=true", "return_metadata=true", "return_short_description=true", `numperpage=${perPage}`, `page=${page}`];
        // the search words filter every sort (yomichi switches to text ranking, 12, which left the sort chips idle)
        const type = ({
                    trend: 3,
                    new: 1,
                    toprated: 0,
                    popular: 9
                })[sorting] ?? 3;
        p.push(`query_type=${type}`);
        if (type === 3)
            p.push(`days=${days}`);
        if (query)
            p.push(`search_text=${encodeURIComponent(query)}`);
        const kinds = [scenes ? "Scene" : "", videos ? "Video" : ""].filter(k => k);
        kinds.forEach((k, i) => p.push(`requiredtags[${i}]=${k}`));
        if (kinds.length > 1)
            p.push("match_all_tags=false");
        adult.forEach((t, i) => p.push(`excludedtags[${i}]=${encodeURIComponent(t)}`));
        p.push(`key=${apiKey}`);
        return `https://api.steampowered.com/IPublishedFileService/QueryFiles/v1/?${p.join("&")}`;
    }

    function search(): void {
        page = 1;
        results = [];
        more = false;
        error = "";
        if (searchProc.running) {
            restart = true; // the answer in flight is for old settings: drop it and ask again
            return;
        }
        run();
    }

    function loadMore(): void {
        if (loading || !more)
            return;
        page++;
        run();
    }

    function run(): void {
        if (!apiKey) {
            loading = false;
            error = qsTr("Workshop browsing needs a Steam API key in skwd-wall's settings");
            return;
        }
        loading = true;
        searchProc.command = ["curl", "-fsSL", "--globoff", url()];
        searchProc.running = true;
    }

    // id: Workshop id, andApply: apply once skwd lists it
    function download(id: string, andApply: bool): void {
        const safe = id.replace(/[^0-9]/g, "");
        if (!safe)
            return;
        if (andApply) {
            const w = Object.assign({}, wantApply);
            w[safe] = true;
            wantApply = w;
        }
        if (local[safe]) {
            finish(safe);
            return;
        }
        if (["queued", "downloading"].includes(status[safe]))
            return;
        const s = Object.assign({}, status);
        s[safe] = "queued";
        status = s;
        // Izuulo/caelestia: after a failed Steam login skwd keeps its queue paused until told to retry; with the login
        // fixed, a click on Download is that retry (it also brings back anything else the failure set aside)
        if (loginNeeded) {
            loginNeeded = false;
            Quickshell.execDetached(["skwd", "steam", "retry"]);
        }
        Quickshell.execDetached(["skwd", "steam", "download", JSON.stringify({
                id: safe
            })]);
    }

    function finish(id: string): void {
        const andApply = !!wantApply[id];
        if (andApply) {
            const w = Object.assign({}, wantApply);
            delete w[id];
            wantApply = w;
        }
        downloaded(id, andApply);
    }

    function rescan(): void {
        scanProc.running = true;
    }

    function size(bytes: real): string {
        if (!bytes)
            return "";
        return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(1)} GB` : `${Math.max(1, Math.round(bytes / 1e6))} MB`;
    }

    function count(n: int): string {
        return n >= 1000 ? `${(n / 1000).toFixed(n >= 1e4 ? 0 : 1)}k` : `${n}`;
    }

    onQueryChanged: if (wanted) debounce.restart()
    onSortingChanged: if (wanted) search()
    onScenesChanged: if (wanted) search()
    onVideosChanged: if (wanted) search()
    onRatingsChanged: if (wanted) search()
    onDaysChanged: if (wanted) search()
    onApiKeyChanged: if (wanted) search()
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
        path: `${root.home}/.config/skwd-wall/config.json`
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(text());
                root.apiKey = c.steam?.apiKey ?? "";
                root.steamUser = c.steam?.username ?? "";
                if (c.paths?.steamWorkshop)
                    root.weDir = c.paths.steamWorkshop.replace(/^~/, root.home);
                else if (c.paths?.steam)
                    root.weDir = `${c.paths.steam.replace(/^~/, root.home)}/steamapps/workshop/content/431960`;
            } catch (e) {
                root.apiKey = "";
            }
        }
    }

    // skwd-daemon's download queue: written on every step of a download
    FileView {
        path: `${root.cacheDir}/wallpaper/steam-dl-status.json`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let obj;
            try {
                obj = JSON.parse(text());
            } catch (e) {
                return;
            }
            const st = {};
            const pr = {};
            const done = [];
            for (const [id, d] of Object.entries(obj.downloads ?? {})) {
                st[id] = d.status ?? "";
                pr[id] = d.progress ?? 0;
                // only a download seen running here (old entries in the file aren't news)
                if (st[id] === "done" && root.status[id] && root.status[id] !== "done")
                    done.push(id);
            }
            root.status = st;
            root.progress = pr;
            // Izuulo/caelestia: when steamcmd has no saved login skwd pauses the queue, but its "Logging in..." line
            // lands after its own "login required" one and stays up as if it were still trying. While paused with
            // nothing running, say what's actually needed instead (a new download clears it once it starts).
            const busy = Object.values(st).some(s => s === "queued" || s === "downloading");
            root.loginNeeded = !!obj.authPaused && !busy;
            root.skwdMessage = obj.activeMessage ?? "";
            if (done.length) {
                const l = Object.assign({}, root.local);
                for (const id of done)
                    l[id] = true;
                root.local = l;
                for (const id of done)
                    root.finish(id);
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
                root.error = qsTr("Can't reach the Steam Workshop");
                return;
            }
            let json;
            try {
                json = JSON.parse(out.text);
            } catch (e) {
                root.error = qsTr("Steam sent something odd");
                return;
            }
            const files = json.response?.publishedfiledetails ?? [];
            const items = files.filter(f => f.publishedfileid && f.result === 1).map(f => {
                const tags = (f.tags ?? []).map(t => t.display_name || t.tag).filter(t => t);
                return {
                    id: f.publishedfileid,
                    title: f.title || qsTr("Untitled"),
                    preview: f.preview_url ?? "",
                    size: parseInt(f.file_size) || 0,
                    favourites: f.favorited ?? 0,
                    subscriptions: f.lifetime_subscriptions ?? f.subscriptions ?? 0,
                    views: f.views ?? 0,
                    created: f.time_created ?? 0,
                    updated: f.time_updated ?? 0,
                    description: f.short_description ?? "",
                    kind: tags.includes("Scene") ? "scene" : tags.includes("Video") ? "video" : (tags[0] ?? "").toLowerCase(),
                    tags
                };
            });
            root.results = root.page === 1 ? items : root.results.concat(items);
            root.more = files.length >= root.perPage;
            root.error = "";
        }
    }

    Process {
        id: scanProc

        command: ["find", "-L", root.weDir, "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ids = {};
                for (const id of text.split("\n"))
                    if (/^\d+$/.test(id))
                        ids[id] = true;
                root.local = ids;
            }
        }
    }
}
