import QtQuick
import Quickshell

ShellRoot {
  id: root
  property int resultCode: -1
  property var fails: []
  property int checks: 0

  Timer {
    interval: 1
    repeat: false
    running: root.resultCode >= 0
    onTriggered: Qt.exit(root.resultCode)
  }

  function check(area, cond, msg) {
    root.checks++
    if (!cond)
      root.fails.push(area + ": " + msg)
  }

  function eq(a, b) {
    return JSON.stringify(a) === JSON.stringify(b)
  }

  function testColor(c) {
    if (!c) return
    check("color", c.colorToHue("red") === 0, "red->0 got " + c.colorToHue("red"))
    check("color", c.colorToHue("blue") === 8, "blue->8 got " + c.colorToHue("blue"))
    check("color", c.colorToHue("navy") === 9, "navy->9 got " + c.colorToHue("navy"))
    check("color", c.colorToHue("pink") === 11, "pink->11")
    check("color", c.colorToHue("gray") === 99, "gray->99")
    check("color", c.colorToHue("RED") === 0, "case-insensitive RED->0")
    check("color", c.colorToHue("reddish") === 0, "fuzzy reddish->0 got " + c.colorToHue("reddish"))
    check("color", c.colorToHue("xyzzy") === 99, "unknown xyzzy->99 got " + c.colorToHue("xyzzy"))
    check("color", c.colorToHue("") === 0, "empty-string quirk ''->0 got " + c.colorToHue(""))
    check("color", eq(c.mergeSynonyms(["mountains", "hills"]), ["mountain"]), "mergeSynonyms mountains+hills->[mountain] got " + JSON.stringify(c.mergeSynonyms(["mountains", "hills"])))
    check("color", eq(c.mergeSynonyms(["serene", "calm"]), ["peaceful"]), "serene+calm->[peaceful]")
    check("color", eq(c.mergeSynonyms(["foo", "bar"]), ["foo", "bar"]), "no-synonym passthrough")
    check("color", eq(c.mergeSynonyms([]), []), "empty array")
    check("color", eq(c.mergeSynonyms(["city", "urban"]), ["city"]), "canonical+source dedup")
  }

  function testImage(im) {
    if (!im) return
    check("image", im.hueBucket(200, 5) === 99, "low-sat->99")
    check("image", im.hueBucket(0, 50) === 0, "hue0->0")
    check("image", im.hueBucket(350, 50) === 0, "hue350->0")
    check("image", im.hueBucket(24, 50) === 0, "hue24->0")
    check("image", im.hueBucket(25, 50) === 1, "hue25->1 got " + im.hueBucket(25, 50))
    check("image", im.hueBucket(55, 50) === 2, "hue55->2 got " + im.hueBucket(55, 50))
    check("image", im.hueBucket(339, 50) === 11, "hue339->11 got " + im.hueBucket(339, 50))
    check("image", im.hueBucket(340, 50) === 0, "hue340->0 wraps")
    check("image", im.hueBucket(100, 10) === 3, "sat exactly 10 not mono got " + im.hueBucket(100, 10))
    check("image", im.smallThumbPath("/c/thumbs/x.webp") === "/c/thumbs-sm/x.webp", "thumbs-sm")
    check("image", im.smallThumbPath("/c/we-thumbs/y.webp") === "/c/thumbs-sm/we-y.webp", "we-thumbs prefix")
    check("image", im.smallThumbPath("/c/video-thumbs/z.webp") === "/c/thumbs-sm/vid-z.webp", "video-thumbs prefix")
    check("image", im.fileUrl("") === "", "empty fileUrl")
    check("image", im.fileUrl("/a b/c.png") === "file:///a%20b/c.png", "fileUrl escapes space got " + im.fileUrl("/a b/c.png"))
    check("image", im.thumbKey("x.jpg") === "x", "thumbKey jpg")
    check("image", im.thumbKey("x.webp") === "x", "thumbKey webp")
    check("image", im.thumbKey("/p/y.webp") === "y", "thumbKey path")
    check("image", im.thumbKey("noext") === "noext", "thumbKey no-ext")
    check("image", im.thumbKey("", "fallback") === "fallback", "thumbKey fallback")
    check("image", im.thumbKey("", "") === "", "thumbKey empty")
    check("image", im.findExtPattern(["jpg", "png"]) === '\\( -iname "*.jpg" -o -iname "*.png" \\)', "findExtPattern got " + im.findExtPattern(["jpg", "png"]))
  }

  function testMeta(m) {
    if (!m) return
    check("meta", m.formatSize(0) === "0 B", "0 B")
    check("meta", m.formatSize(512) === "512 B", "512 B")
    check("meta", m.formatSize(1023) === "1023 B", "1023 B")
    check("meta", m.formatSize(1024) === "1 KB", "1 KB got " + m.formatSize(1024))
    check("meta", m.formatSize(2048) === "2 KB", "2 KB")
    check("meta", m.formatSize(1048576) === "1.0 MB", "1.0 MB got " + m.formatSize(1048576))
    check("meta", m.formatSize(1073741824) === "1.0 GB", "1.0 GB got " + m.formatSize(1073741824))
    check("meta", m.formatExt("photo.JPG") === "JPG", "ext uppercase")
    check("meta", m.formatExt("a.tar.gz") === "GZ", "ext last segment")
    check("meta", m.formatExt("noext") === "", "ext none")
    check("meta", m.formatExt(".bashrc") === "", "ext dotfile->empty got " + m.formatExt(".bashrc"))
    check("meta", m.formatExt("Image.webp") === "WEBP", "ext webp")
  }

  function testWatcher(w) {
    if (!w) return
    check("watcher", w._fileType("a.jpg") === "static", "jpg static")
    check("watcher", w._fileType("a.png") === "static", "png static")
    check("watcher", w._fileType("a.webp") === "static", "webp static")
    check("watcher", w._fileType("a.mp4") === "video", "mp4 video")
    check("watcher", w._fileType("a.mkv") === "video", "mkv video")
    check("watcher", w._fileType("a.gif") === "video", "gif video")
    check("watcher", w._fileType("a.JPG") === "static", "uppercase ext")
    check("watcher", w._fileType("a.txt") === "", "txt unknown")
    check("watcher", w._fileType("noext") === "", "no extension")
  }

  function testTagCloud(t) {
    if (!t) return
    check("tagcloud", t._stem("running") === "run", "running->run got " + t._stem("running"))
    check("tagcloud", t._stem("cats") === "cat", "cats->cat")
    check("tagcloud", t._stem("berries") === "berry", "berries->berry got " + t._stem("berries"))
    check("tagcloud", t._stem("leaves") === "leaf", "leaves->leaf got " + t._stem("leaves"))
    check("tagcloud", t._stem("walked") === "walk", "walked->walk")
    check("tagcloud", t._stem("stopped") === "stop", "stopped->stop got " + t._stem("stopped"))
    check("tagcloud", t._stem("faster") === "fast", "faster->fast")
    check("tagcloud", t._stem("quickly") === "quick", "quickly->quick")
    check("tagcloud", t._stem("go") === "go", "short word unchanged")
    check("tagcloud", t._stem("kiss") === "kiss", "ss not stripped got " + t._stem("kiss"))
    check("tagcloud", t._editDist("", "") === 0, "editDist empty")
    check("tagcloud", t._editDist("a", "") === 1, "editDist insert")
    check("tagcloud", t._editDist("cat", "cat") === 0, "editDist identical")
    check("tagcloud", t._editDist("cat", "bat") === 1, "editDist sub")
    check("tagcloud", t._editDist("kitten", "sitting") === 3, "editDist kitten/sitting got " + t._editDist("kitten", "sitting"))
    check("tagcloud", t._fuzzyMatch("mountain", "mount") === true, "fuzzy substring")
    check("tagcloud", t._fuzzyMatch("mountains", "mountain") === true, "fuzzy stem")
    check("tagcloud", t._fuzzyMatch("cat", "dog") === false, "fuzzy no-match")
  }

  function testWallhaven(wh) {
    if (!wh) return
    var u = wh._buildUrl()
    check("wallhaven", u.indexOf("https://wallhaven.cc/api/v1/search?") === 0, "base url")
    check("wallhaven", u.indexOf("categories=111") !== -1, "default categories")
    check("wallhaven", u.indexOf("purity=100") !== -1, "default purity")
    check("wallhaven", u.indexOf("topRange=1M") !== -1, "toplist adds topRange")
    check("wallhaven", u.indexOf("page=1") !== -1, "default page")
    wh.query = "cool cars"
    wh.selectedColor = 0
    wh.apiKey = "KEY123"
    var u2 = wh._buildUrl()
    check("wallhaven", u2.indexOf("q=cool%20cars") !== -1, "query encoded got " + u2)
    check("wallhaven", u2.indexOf("colors=cc0000") !== -1, "color 0 -> cc0000")
    check("wallhaven", u2.indexOf("apikey=KEY123") !== -1, "apikey present")
    wh.selectedColor = 8
    check("wallhaven", wh._buildUrl().indexOf("colors=333399") !== -1, "color 8 -> 333399")
    wh.sorting = "date_added"
    check("wallhaven", wh._buildUrl().indexOf("topRange=") === -1, "non-toplist omits topRange")
  }

  // a filter change while a search is in flight must not be dropped
  function testSupersede(svc, area) {
    if (!svc) return
    var updates = 0
    var onUpd = function() { updates++ }
    svc.resultsUpdated.connect(onUpd)
    svc.results = [{ id: "old" }]
    svc.loading = true
    svc.search(2)
    check(area, !svc._restart && svc.results.length === 1, "loadMore while loading is still ignored")
    svc.search(1)
    check(area, svc._restart, "page-1 search while loading is queued")
    check(area, svc.results.length === 0 && updates === 1, "queued search clears stale results at once")
    check(area, svc._superseded() === true && !svc.loading && !svc._restart, "in-flight answer is discarded")
    check(area, svc._superseded() === false, "normal answers are not discarded")
    svc.loading = true   // keep the re-run that callLater schedules off the network
    svc.resultsUpdated.disconnect(onUpd)
  }

  function testSteam(sw) {
    if (!sw) return
    sw.requiredType = ""
    sw.excludedTags = []
    sw.sorting = "new"
    var u = sw._buildUrl()
    check("steam", u.indexOf("https://api.steampowered.com/IPublishedFileService/QueryFiles/v1/?") === 0, "base url")
    check("steam", u.indexOf("query_type=1") !== -1, "new -> query_type 1 got " + u)
    sw.sorting = "toprated"
    check("steam", sw._buildUrl().indexOf("query_type=0") !== -1, "toprated -> 0")
    sw.sorting = "popular"
    check("steam", sw._buildUrl().indexOf("query_type=9") !== -1, "popular -> 9")
    sw.sorting = "trend"
    sw.query = ""
    check("steam", sw._buildUrl().indexOf("query_type=3") !== -1, "trend -> 3")
    check("steam", sw._buildUrl().indexOf("days=7") !== -1, "trend no-query adds days")
    sw.query = "forest"
    var uq = sw._buildUrl()
    check("steam", uq.indexOf("query_type=12") !== -1, "query overrides type to 12")
    check("steam", uq.indexOf("search_text=forest") !== -1, "search_text present")
    check("steam", uq.indexOf("days=") === -1, "query suppresses days")
    sw.apiKey = "K"
    check("steam", sw._buildUrl().indexOf("key=K") !== -1, "apikey present")
    sw.query = ""
    sw.requiredType = "Video"
    check("steam", sw._buildUrl().indexOf("requiredtags[0]=Video") !== -1, "requiredType tag")
  }

  // cached first page + on-disk thumbnails (no network, no helper process)
  function testSteamCache(mk) {
    var file = Quickshell.env("XDG_RUNTIME_DIR") + "/steam-browse.json"
    var sw = mk()
    if (!sw) return
    sw._thumbsOff = false
    sw.thumbs = { "https://a/1": "/c/one.jpg", "https://a/2": "" }
    check("steamcache", sw.thumbSource("https://a/1") === "file:///c/one.jpg", "cached thumb -> file url")
    check("steamcache", sw.thumbSource("https://a/2") === "https://a/2", "failed thumb -> preview url")
    check("steamcache", sw.thumbSource("https://a/3") === "", "pending thumb -> empty")
    check("steamcache", sw.thumbSource("") === "", "no url -> empty")
    sw._thumbReady("https://a/3\t/c/three.jpg")
    sw._thumbReady("garbage")
    sw._commitThumbs()
    check("steamcache", sw.thumbs["https://a/3"] === "/c/three.jpg" && sw.thumbs["https://a/1"] === "/c/one.jpg",
          "helper line lands in thumbs")
    sw._thumbsOff = true
    check("steamcache", sw.thumbSource("https://a/9") === "https://a/9", "helper gone -> preview url")

    sw._pageCachePath = file
    sw.sorting = "new"
    check("steamcache", sw._cachedPage() === null, "nothing cached yet")
    sw.currentPage = 1
    sw.lastPage = 5
    sw._gotPage([{ id: "1", previewUrl: "https://a/1" }, { id: "2", previewUrl: "https://a/2" }])
    check("steamcache", sw.results.length === 2, "page 1 shown")
    sw._gotPage([{ id: "3", previewUrl: "https://a/3" }])
    check("steamcache", sw.results.length === 1 && sw.results[0].id === "3", "a fresh page 1 replaces the cached one")
    sw.currentPage = 2
    sw._gotPage([{ id: "4", previewUrl: "https://a/4" }])
    check("steamcache", sw.results.length === 2 && sw.results[1].id === "4", "page 2 appends")
    var c = sw._cachedPage()
    check("steamcache", !!c && c.items.length === 1 && c.items[0].id === "3" && c.lastPage === 5,
          "page 1 cached with lastPage")
    sw.sorting = "toprated"
    check("steamcache", sw._cachedPage() === null, "other filters have their own entry")

    var sw2 = mk()
    sw2._thumbsOff = true
    sw2._pageCachePath = file
    sw2.sorting = "new"
    var c2 = sw2._cachedPage()
    check("steamcache", !!c2 && c2.items.length === 1 && c2.items[0].id === "3", "cache survives a restart")
  }

  function testTagPillFlow(tf) {
    if (!tf) return
    tf.retagging = false
    tf.tags = ["a", "b"]
    check("tagflow", eq(tf._displayed, ["a", "b"]), "non-retag change swaps immediately got " + JSON.stringify(tf._displayed))
    tf.retagging = true
    tf.tags = ["c", "d"]
    check("tagflow", tf.tagsExiting === true, "retag change starts exit transition")
    check("tagflow", eq(tf._displayed, ["a", "b"]), "retag keeps old tags until swap got " + JSON.stringify(tf._displayed))
    tf.tagsExiting = false
    tf.retagging = false
    tf.tags = ["x"]
    check("tagflow", eq(tf._displayed, ["x"]), "manual change after retag swaps immediately got " + JSON.stringify(tf._displayed))
  }

  function mkItem(o) {
    return {
      name: o.name !== undefined ? o.name : "",
      type: o.type !== undefined ? o.type : "static",
      thumb: o.thumb !== undefined ? o.thumb : (o.name || "x") + ".webp",
      path: o.path !== undefined ? o.path : "/tmp/wp/" + (o.name || "x"),
      weId: o.weId !== undefined ? o.weId : "",
      videoFile: o.videoFile !== undefined ? o.videoFile : "",
      mtime: o.mtime !== undefined ? o.mtime : 0,
      hue: o.hue !== undefined ? o.hue : 0,
      saturation: o.saturation !== undefined ? o.saturation : 0,
      richness: o.richness !== undefined ? o.richness : 0,
      applyCount: o.applyCount !== undefined ? o.applyCount : 0,
      placeholder: false
    }
  }

  // the order you arranged (sort "custom"): new ones first, newest first; moves write the whole order
  function testCustomOrder(co, svc) {
    if (!co) return
    co._file.path = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/custom-order-test.json"
    co.keys = []
    var items = [{ name: "a", mtime: 1 }, { name: "b", mtime: 3 }, { name: "c", mtime: 2 }, { name: "x", weId: "9", mtime: 0 }]
    function order(list) { return co.sort((list || items).slice()).map(co.keyOf) }
    check("custom", eq(order(), ["b", "c", "a", "9"]), "nothing arranged: newest first, got " + JSON.stringify(order()))
    co.move(items, "a", "", false)
    check("custom", eq(order(), ["a", "b", "c", "9"]), "to the front, got " + JSON.stringify(order()))
    co.move(items, "9", "b", false)
    check("custom", eq(order(), ["a", "9", "b", "c"]), "before b, got " + JSON.stringify(order()))
    co.move(items, "a", "c", true)
    check("custom", eq(order(), ["9", "b", "c", "a"]), "after c, got " + JSON.stringify(order()))
    co.move(items, "9", "", true)
    check("custom", eq(order(), ["b", "c", "a", "9"]), "to the back, got " + JSON.stringify(order()))
    check("custom", eq(order(items.concat([{ name: "n", mtime: 5 }])), ["n", "b", "c", "a", "9"]),
      "a new wallpaper comes first")
    check("custom", co.move(items, "zz", "", false) === false && co.move(items, "b", "zz", false) === false,
      "unknown keys move nothing")
    check("custom", eq(co.keys, ["b", "c", "a", "9"]), "a failed move keeps the order")
    if (!svc) return
    svc.customOrder._file.path = co._file.path
    svc.customOrder.keys = ["c", "a"]
    svc.sortMode = "custom"
    svc._wallpaperData = [{ name: "a", thumb: "t", mtime: 1 }, { name: "c", thumb: "t", mtime: 2 },
                          { name: "new", thumb: "t", mtime: Date.now() / 1000 }]
    svc.updateFilteredModel(true)
    svc.commitFilteredModel()
    var got = []
    for (var i = 0; i < svc.filteredModel.count; i++) got.push(svc.filteredModel.get(i).name)
    check("custom", eq(got, ["new", "c", "a"]), "selector in custom order, got " + JSON.stringify(got))
    check("custom", svc._daemonConn._findInsertIndex({ name: "z", mtime: 0 }) === 1,
      "an unarranged wallpaper goes with the new ones (newest first), before the arranged")
    svc.sortMode = "color"

    // yoake's Noctalia favourites: its names (Workshop id, video file, picture path) -> favourite keys
    svc._wallpaperData = [{ name: "a.webp", type: "static", path: "/tmp/wp/a.webp" },
                          { name: "b.webp", type: "static", path: "/tmp/wp/b.webp" },
                          { name: "Scene", type: "we", weId: "9", path: "" },
                          { name: "clip.mp4", type: "video", path: "/v/clip.mp4", videoFile: "/v/clip.mp4" }]
    svc.noctaliaFavourites._apply("9\n/tmp/wp/a.webp\n/v/clip.mp4\n/elsewhere/x.png\n")
    check("noctalia-favs", eq(Object.keys(svc.favouritesDb).sort(), ["9", "a.webp", "clip.mp4"]),
      "Noctalia's favourites as keys, got " + JSON.stringify(svc.favouritesDb))
    check("noctalia-favs", svc.isFavourite("a.webp", "") && svc.isFavourite("Scene", "9") && !svc.isFavourite("b.webp", ""),
      "isFavourite follows Noctalia's list")
  }

  function testSelector(svc, analysis) {
    if (!svc) return

    function namesOf() {
      var out = []
      for (var i = 0; i < svc.filteredModel.count; i++)
        out.push(svc.filteredModel.get(i).name)
      return out
    }
    function resetCache(mode) {
      svc.sortMode = mode
      svc._wallpaperData = []
      svc._wallpaperDataKeys = ({})
      svc.filteredModel.clear()
    }
    function cache(o) {
      svc._daemonConn.onItemCached(o)
    }
    function applyFilter(items) {
      svc._wallpaperData = items
      svc.updateFilteredModel(true)
      svc.commitFilteredModel()
      return namesOf()
    }

    resetCache("date")
    cache({ name: "a", thumb: "t", mtime: 100 })
    cache({ name: "b", thumb: "t", mtime: 300 })
    cache({ name: "c", thumb: "t", mtime: 200 })
    check("selector", eq(namesOf(), ["b", "c", "a"]), "incremental date order got " + JSON.stringify(namesOf()))

    resetCache("color")
    cache({ name: "unknown", thumb: "t", hue: 99, sat: 5 })
    cache({ name: "low", thumb: "t", hue: 10, sat: 5 })
    cache({ name: "mid", thumb: "t", hue: 50, sat: 5 })
    check("selector", eq(namesOf(), ["low", "mid", "unknown"]), "incremental color order unknown-hue-last")

    // fork: anything added in the last day comes first in every sort, newest first,
    // so a fresh Wallhaven download isn't lost somewhere in the colour order
    svc._nowOverride = 1000000
    resetCache("color")
    cache({ name: "old-red", thumb: "t", hue: 0, sat: 50, mtime: 10 })
    cache({ name: "new-blue", thumb: "t", hue: 8, sat: 5, mtime: 999000 })
    cache({ name: "newer-grey", thumb: "t", hue: 99, sat: 5, mtime: 999500 })
    cache({ name: "old-green", thumb: "t", hue: 4, sat: 5, mtime: 20 })
    check("selector", eq(namesOf(), ["newer-grey", "new-blue", "old-red", "old-green"]), "incremental: recent first, newest first got " + JSON.stringify(namesOf()))
    var addedSeen = []
    var onAdded = function(item) { addedSeen.push(item.name) }
    svc.itemAdded.connect(onAdded)
    cache({ name: "fresh", thumb: "t", hue: 2, mtime: 999900 })
    cache({ name: "fresh", thumb: "t", hue: 2, mtime: 999900 })
    svc.itemAdded.disconnect(onAdded)
    check("selector", eq(addedSeen, ["fresh"]), "itemAdded fires once per new item got " + JSON.stringify(addedSeen))
    svc.sortMode = "color"
    check("selector", eq(applyFilter([
      mkItem({ name: "old-red", hue: 0, saturation: 50, mtime: 10 }),
      mkItem({ name: "day-old", hue: 1, saturation: 50, mtime: 1000000 - 90000 }),
      mkItem({ name: "new-blue", hue: 8, saturation: 5, mtime: 999000 }),
      mkItem({ name: "newer-grey", hue: 99, saturation: 5, mtime: 999500 })
    ]), ["newer-grey", "new-blue", "old-red", "day-old"]), "full filter: recent first in colour sort got " + JSON.stringify(namesOf()))
    svc._nowOverride = 0

    // fork: a line from scripts/wallhaven-tags updates the open picker's tags, so the search finds it
    svc.sortMode = "date"
    svc.tagsDb = ({})
    var whItems = [
      mkItem({ name: "wallhaven-abc123.webp", thumb: "/c/thumbs/wallhaven-abc123.webp.webp", mtime: 2 }),
      mkItem({ name: "other.webp", thumb: "/c/thumbs/other.webp.webp", mtime: 1 })
    ]
    svc.nameQuery = "frieren"
    check("selector", applyFilter(whItems).length === 0, "untagged download not found by frieren")
    var taggedBefore = svc._whTagged
    svc._onWallhavenTags('{"key":"wallhaven-abc123.webp","tags":["sousou no frieren","elf girl"]}')
    svc._onWallhavenTags("not json")
    svc.commitFilteredModel()
    check("selector", eq(namesOf(), ["wallhaven-abc123.webp"]), "tagged download found by frieren got " + JSON.stringify(namesOf()))
    check("selector", svc._whTagged === taggedBefore + 1, "only valid lines count as tagged")
    svc.nameQuery = ""
    svc.tagsDb = ({})
    var thenRan = false
    svc.tagWallhaven([], "q", function() { thenRan = true })
    check("selector", thenRan, "tagWallhaven with no ids still continues")

    // a Workshop item is named by its id; the title comes from project.json (weSearchText)
    svc.sortMode = "date"
    svc.tagsDb = ({})
    svc.weSearchText = ({ "3509516240": "Mitaka Asa-Ly0 Anime" })
    svc.nameQuery = "asa"
    var weItems = [
      mkItem({ name: "3509516240", type: "we", weId: "3509516240", path: "", thumb: "/c/thumbs/3509516240.webp" }),
      mkItem({ name: "other.webp", thumb: "/c/thumbs/other.webp.webp" })
    ]
    check("selector", eq(applyFilter(weItems), ["3509516240"]), "workshop item found by a word in its title got " + JSON.stringify(namesOf()))
    svc.weSearchText = ({})
    check("selector", applyFilter(weItems).length === 0, "workshop item with an unknown title isn't found")
    svc.nameQuery = ""
    // a Workshop item that arrives while the list is open gets an auto-tag pass queued (and its title rescanned: the Process starts async, so that part is checked by hand)
    resetCache("date")
    svc.autoTagSoon.stop()
    cache({ name: "3624053922", type: "we", we_id: "3624053922", thumb: "/c/we-thumbs/3624053922.webp", mtime: 5 })
    check("selector", svc.autoTagSoon.running, "a new Workshop item queues an auto-tag pass")
    svc.autoTagSoon.stop()
    cache({ name: "fresh2.webp", thumb: "/c/thumbs/fresh2.webp.webp", mtime: 6 })
    check("selector", svc.autoTagSoon.running, "a new picture queues an auto-tag pass")
    svc.autoTagSoon.stop()

    resetCache("date")
    cache({ name: "dup", thumb: "t", mtime: 1 })
    cache({ name: "dup", thumb: "t", mtime: 999 })
    check("selector", svc.filteredModel.count === 1, "dedup by key")

    resetCache("date")
    cache({ name: "x", thumb: "", mtime: 1 })
    cache({ name: "", thumb: "t", mtime: 1 })
    check("selector", svc.filteredModel.count === 0, "skip missing name/thumb")

    resetCache("date")
    cache({ name: "pic.webp", thumb: "t", mtime: 1, type: "static" })
    check("selector", svc.filteredModel.count === 1 && svc.filteredModel.get(0).path === "/tmp/wp/pic.webp", "static path built")

    svc.selectedTypeFilter = ""
    svc.selectedColorFilter = -1
    svc.favouriteFilterActive = false
    svc.selectedTags = []
    svc.tagsMatchAny = false
    svc.weatherFilterActive = false
    svc.tagsDb = ({})
    svc.weatherDb = ({})
    svc.favouritesDb = ({})

    svc.sortMode = "pop"
    var popOut = applyFilter([
      mkItem({ name: "lowpop", saturation: 10, richness: 60 }),
      mkItem({ name: "hipop", saturation: 90, richness: 0 })
    ])
    check("selector", eq(popOut, ["hipop", "lowpop"]), "pop sort got " + JSON.stringify(popOut))

    svc.sortMode = "richness"
    var richOut = applyFilter([
      mkItem({ name: "plain", richness: 2 }),
      mkItem({ name: "busy", richness: 9 }),
      mkItem({ name: "mid", richness: 5 })
    ])
    check("selector", eq(richOut, ["busy", "mid", "plain"]), "richness desc got " + JSON.stringify(richOut))

    svc.sortMode = "minimalist"
    var minOut = applyFilter([
      mkItem({ name: "plain", richness: 2 }),
      mkItem({ name: "busy", richness: 9 })
    ])
    check("selector", eq(minOut, ["plain", "busy"]), "minimalist asc")

    svc.sortMode = "applied"
    var appOut = applyFilter([
      mkItem({ name: "rare", applyCount: 1, mtime: 9 }),
      mkItem({ name: "fav", applyCount: 8, mtime: 1 })
    ])
    check("selector", eq(appOut, ["fav", "rare"]), "applied desc")

    svc.sortMode = "date"
    svc.selectedTypeFilter = "video"
    var typeOut = applyFilter([
      mkItem({ name: "img", type: "static", mtime: 2 }),
      mkItem({ name: "vid", type: "video", mtime: 1 })
    ])
    check("selector", eq(typeOut, ["vid"]), "type filter video-only got " + JSON.stringify(typeOut))
    svc.selectedTypeFilter = ""

    svc.selectedColorFilter = 4
    var colorOut = applyFilter([
      mkItem({ name: "green", hue: 4, mtime: 2 }),
      mkItem({ name: "red", hue: 0, mtime: 1 })
    ])
    check("selector", eq(colorOut, ["green"]), "color filter hue4 got " + JSON.stringify(colorOut))
    svc.selectedColorFilter = -1

    svc.sortMode = "date"
    var folderItems = [
      mkItem({ name: "root1.webp", mtime: 6 }),
      mkItem({ name: "effects/root1-invert.webp", mtime: 5 }),
      mkItem({ name: "nature/forest.webp", mtime: 4 }),
      mkItem({ name: "root2.webp", mtime: 3 }),
      mkItem({ name: "Zero Two/002 [Darling]", type: "we", weId: "zt", mtime: 2 }),
      mkItem({ name: "Winter / anime 4K", type: "video", videoFile: "/v/w.mp4", mtime: 1 })
    ]
    svc.selectedFolder = ""
    // fork (5291bdb): Workshop scenes sit in Main next to the pictures; only static subfolders are folders
    check("selector", eq(applyFilter(folderItems), ["root1.webp", "root2.webp", "Zero Two/002 [Darling]", "Winter / anime 4K"]), "folder default Main: root statics + WE + video got " + JSON.stringify(namesOf()))
    check("selector", eq(svc.availableFolders, ["effects", "nature"]), "availableFolders: static subfolders only got " + JSON.stringify(svc.availableFolders))
    svc.selectedFolder = "effects"
    check("selector", eq(applyFilter(folderItems), ["effects/root1-invert.webp"]), "folder effects-only excludes WE/video got " + JSON.stringify(namesOf()))
    svc.selectedFolder = "*"
    check("selector", applyFilter(folderItems).length === 6, "folder all shows everything got " + JSON.stringify(namesOf()))
    svc.selectedFolder = ""

    svc.favouriteFilterActive = true
    svc.favouritesDb = ({ "favone": true })
    var favOut = applyFilter([
      mkItem({ name: "favone", mtime: 2 }),
      mkItem({ name: "plain", mtime: 1 })
    ])
    check("selector", eq(favOut, ["favone"]), "favourites filter got " + JSON.stringify(favOut))
    svc.favouriteFilterActive = false
    svc.favouritesDb = ({})

    svc.tagsDb = ({ "ka": ["sunset", "beach"], "kb": ["forest"] })
    var tagItems = [
      mkItem({ name: "a", thumb: "ka.webp", mtime: 2 }),
      mkItem({ name: "b", thumb: "kb.webp", mtime: 1 })
    ]
    svc.selectedTags = ["sunset"]
    check("selector", eq(applyFilter(tagItems), ["a"]), "tag single match got " + JSON.stringify(namesOf()))
    svc.selectedTags = ["sunset", "beach"]
    check("selector", eq(applyFilter(tagItems), ["a"]), "tag AND both present")
    svc.selectedTags = ["sunset", "forest"]
    check("selector", eq(applyFilter(tagItems), []), "tag AND no single item has both")
    svc.tagsMatchAny = true
    svc.selectedTags = ["sunset", "forest"]
    check("selector", eq(applyFilter(tagItems), ["a", "b"]), "tag OR matches either got " + JSON.stringify(namesOf()))
    svc.tagsMatchAny = false
    svc.selectedTags = ["-forest"]
    check("selector", eq(applyFilter(tagItems), ["a"]), "tag NOT excludes forest got " + JSON.stringify(namesOf()))
    svc.selectedTags = []
    svc.tagsDb = ({})

    svc.weatherFilterActive = true
    check("selector", svc.weatherFilterActive === false, "weatherFilterActive auto-disables when weather cannot be fetched")
    svc.weatherFilterActive = false
    svc.currentWeather = []
    svc.weatherDb = ({})

    svc.tagsDb = ({ "k1": ["sunset", "beach"], "k2": ["sunset", "forest"], "k3": ["beach"] })
    svc._rebuildPopularTags()
    var pt = {}
    for (var pi = 0; pi < svc.popularTags.length; pi++)
      pt[svc.popularTags[pi].tag] = svc.popularTags[pi].count
    check("selector", pt["sunset"] === 2 && pt["beach"] === 2 && pt["forest"] === 1, "popular tag counts got " + JSON.stringify(pt))
    check("selector", svc.popularTags.length > 0 && svc.popularTags[0].count === 2, "popular tags sorted desc")
    svc.tagsDb = ({})

    svc.filteredModel.clear()
    for (var ni = 0; ni < 5; ni++)
      svc.filteredModel.append({ name: "n" + ni, path: "p" + ni })
    check("selector", eq(svc._collectNeighbors("p2"), ["p3", "p1", "p4", "p0"]), "neighbors alternate fwd/back got " + JSON.stringify(svc._collectNeighbors("p2")))
    check("selector", eq(svc._collectNeighbors("nope"), []), "neighbors not-found empty")
    svc.filteredModel.clear()
    svc.filteredModel.append({ name: "only", path: "ponly" })
    check("selector", eq(svc._collectNeighbors("ponly"), []), "neighbors single item empty")

    resetCache("date")
    cache({ name: "keep", thumb: "t", mtime: 2 })
    cache({ name: "old", thumb: "t", mtime: 1 })
    svc._daemonConn.onFileRenamed("old", "renamed")
    check("selector", namesOf().indexOf("renamed") !== -1 && namesOf().indexOf("old") === -1, "rename updates model got " + JSON.stringify(namesOf()))
    check("selector", svc._wallpaperDataKeys["renamed"] === true && svc._wallpaperDataKeys["old"] === undefined, "rename updates keys")

    resetCache("date")
    cache({ name: "a", thumb: "t", mtime: 3 })
    cache({ name: "b", thumb: "t", mtime: 2 })
    cache({ name: "c", thumb: "t", mtime: 1 })
    svc._daemonConn.onFileRemoved("b", "static")
    check("selector", eq(namesOf(), ["a", "c"]), "remove drops item got " + JSON.stringify(namesOf()))
    check("selector", svc._wallpaperDataKeys["b"] === undefined, "remove clears key")

    resetCache("date")
    cache({ name: "p1", thumb: "t", mtime: 3 })
    cache({ name: "p2", thumb: "t", mtime: 2 })
    cache({ name: "keep", thumb: "t", mtime: 1 })
    svc._daemonConn.onFolderRemoved(["p1", "p2"])
    check("selector", eq(namesOf(), ["keep"]), "folder-remove batch got " + JSON.stringify(namesOf()))

    svc.favouritesDb = ({ "fav1": true, "we42": true })
    check("selector", svc.isFavourite("fav1", "") === true, "isFavourite by name")
    check("selector", svc.isFavourite("nope", "we42") === true, "isFavourite by weId")
    check("selector", svc.isFavourite("nope", "") === false, "isFavourite false")
    svc.favouritesDb = ({})

    svc.tagsDb = ({ "we99": ["alpha", "beta"] })
    check("selector", eq(svc.getWallpaperTags("name", "we99", "thumb"), ["alpha", "beta"]), "getWallpaperTags by weId got " + JSON.stringify(svc.getWallpaperTags("name", "we99", "thumb")))
    check("selector", eq(svc.getWallpaperTags("missing", "", "missing.webp"), []), "getWallpaperTags missing empty")
    svc.tagsDb = ({})

    resetCache("date")
    cache({ name: "photo.jpg", thumb: "t", mtime: 1, apply_count: 2 })
    svc._daemonConn.onWallpaperApplied("static", "photo.jpg", "/p", "", "")
    check("selector", svc._wallpaperData[0].applyCount === 3, "applyCount increments in data got " + svc._wallpaperData[0].applyCount)
    check("selector", svc.filteredModel.get(0).applyCount === 3, "applyCount increments in model")
    svc._daemonConn.onWallpaperApplied("static", "nomatch.jpg", "/p", "", "")
    check("selector", svc._wallpaperData[0].applyCount === 3, "applyCount unchanged for non-match")

    var appliedSignals = 0
    var failedSignals = 0
    svc.wallpaperApplied.connect(function() { appliedSignals++ })
    svc.wallpaperApplyFailed.connect(function() { failedSignals++ })
    svc._handleApplyResult({ applied: "photo.jpg" }, null)
    check("selector", appliedSignals === 1, "successful RPC emits wallpaperApplied")
    check("selector", failedSignals === 0, "successful RPC does not emit wallpaperApplyFailed")
    check("selector", svc.lastApplyError === "", "successful RPC clears apply error")
    svc._handleApplyResult(null, { code: 4, message: "qdbus missing" })
    check("selector", appliedSignals === 1, "failed RPC does not emit wallpaperApplied")
    check("selector", failedSignals === 1, "failed RPC emits wallpaperApplyFailed")
    check("selector", svc.lastApplyError === "qdbus missing", "failed RPC preserves daemon error")

    resetCache("color")
    cache({ name: "a", thumb: "ka.webp", hue: 0, sat: 50, mtime: 1 })
    svc.tagsDb = ({})
    if (analysis) analysis.running = true
    svc._analysisConn.onItemAnalyzed("ka", ["freshtag"], { hue: 0, saturation: 50 }, [])
    check("selector", eq(svc.tagsDb["ka"], ["freshtag"]), "onItemAnalyzed stores tags got " + JSON.stringify(svc.tagsDb["ka"]))
    check("selector", svc._analysisItemsDirty === true, "full-scan onItemAnalyzed batches (stays dirty)")
    svc._analysisConn.onAnalysisComplete()
    check("selector", svc._analysisItemsDirty === false, "onAnalysisComplete clears dirty")
    var hasFresh = false
    for (var ai = 0; ai < svc.popularTags.length; ai++)
      if (svc.popularTags[ai].tag === "freshtag") hasFresh = true
    check("selector", hasFresh, "onAnalysisComplete rebuilds popular tags with new tag")
    svc.tagsDb = ({})

    if (analysis) analysis.running = false
    svc._analysisItemsDirty = false
    svc._analysisConn.onItemAnalyzed("kb", ["instant"], { hue: 0, saturation: 0 }, [])
    check("selector", eq(svc.tagsDb["kb"], ["instant"]), "single retag stores tags got " + JSON.stringify(svc.tagsDb["kb"]))
    check("selector", svc._analysisItemsDirty === false, "single retag applies immediately (reassigns, no pending dirty)")
    svc.tagsDb = ({})
  }

  function testMinimalLogic(L) {
    if (!L) { root.fails.push("minimal: MinimalLogic.js not loaded"); return }
    var d = L.normalizeConfig({})
    check("minimal", d.selectorUi === "classic", "default selectorUi classic got " + d.selectorUi)
    check("minimal", d.rail.side === "left", "default side left")
    check("minimal", L.normalizeConfig({ minimalUi: { rail: { side: "right" } } }).rail.side === "right", "right side honoured")
    check("minimal", L.normalizeConfig({ minimalUi: { rail: { side: "top" } } }).rail.side === "left", "bad side -> left")
    check("minimal", d.rail.autoHide === false, "rail autoHide default off")
    check("minimal", L.normalizeConfig({ minimalUi: { rail: { autoHide: true } } }).rail.autoHide === true, "rail autoHide on")
    check("minimal", d.view === "grid", "default view grid")
    check("minimal", L.normalizeConfig({ minimalUi: { view: "hex" } }).view === "hex", "hex view kept")
    check("minimal", L.normalizeConfig({ minimalUi: { view: "carousel" } }).view === "grid", "unknown view -> grid")
    check("minimal", L.viewFile("coverflow") === "CoverflowView.qml" && L.viewFile("nope") === "WallGrid.qml", "viewFile")
    check("minimal", L.VIEWS.every(function(v) { return !!L.VIEW_LABELS[v] }), "every view has a label")
    // view registry (MinimalLogic.js VIEW_REGISTRY)
    check("minimal", L.VIEW_REGISTRY.every(function(e) { return e.external || (!!e.file && L.VIEW_GROUPS.indexOf(e.group) >= 0) }), "every view has a file and a known group")
    check("minimal", L.VIEWS.indexOf("caelestia") < 0 && !!L.viewEntry("caelestia") && L.viewEntry("caelestia").external, "caelestia is a hand-off, not a view")
    check("minimal", L.normalizeConfig({ minimalUi: { view: "caelestia" } }).view === "grid", "caelestia never saved as the view")
    check("minimal", L.viewFile("masonry") === "WallLayoutView.qml" && L.viewOptions("masonry", {}).layout === "masonry", "shared file + fixed options")
    var ho = L.viewOptions("hand", { cards: 99, fan: 20, junk: 1 })
    check("minimal", ho.cards === 9 && ho.fan === 20 && ho.junk === undefined, "viewOptions clamps and drops unknown got " + JSON.stringify(ho))
    check("minimal", L.viewOptions("hex", { curve: "zigzag" }).curve === "flat" && L.viewOptions("hex", { curve: "wave" }).curve === "wave", "choice options validated")
    check("minimal", L.viewOptions("nope", {}) && Object.keys(L.viewOptions("nope", {})).length === 0, "unknown view -> no options")
    check("minimal", L.nextView(L.VIEWS[L.VIEWS.length - 1], 1) === L.VIEWS[0] && L.nextView(L.VIEWS[0], -1) === L.VIEWS[L.VIEWS.length - 1], "nextView wraps")
    check("minimal", L.PRESETS.every(function(p) { return L.VIEWS.indexOf(p.view) >= 0 }), "presets name real views")
    var pr = L.normalizeConfig({ minimalUi: { presets: [{ label: " Mine ", view: "hand", options: { cards: 5 } }, { label: "bad", view: "nope" }, { view: "hex" }] } }).presets
    check("minimal", pr.length === 1 && pr[0].label === "Mine" && pr[0].options.cards === 5, "user presets validated got " + JSON.stringify(pr))
    check("minimal", d.dockAutoHide === true && L.normalizeConfig({ minimalUi: { dockAutoHide: false } }).dockAutoHide === false, "dock auto-hide default on")
    check("minimal", d.rail.views === true && L.railItems(d.rail)[0].id === "views", "views rail button first")
    check("minimal", L.rowNav(3, "right", 10) === 4 && L.rowNav(3, "down", 10) === 4, "rowNav next")
    check("minimal", L.rowNav(3, "left", 10) === 2 && L.rowNav(3, "up", 10) === 2, "rowNav prev")
    check("minimal", L.rowNav(0, "left", 10) === 0 && L.rowNav(9, "right", 10) === 9, "rowNav clamps")
    check("minimal", L.rowNav(2, "pagedown", 10) === 7 && L.rowNav(2, "pageup", 10) === 0, "rowNav pages")
    check("minimal", L.rowNav(4, "home", 10) === 0 && L.rowNav(4, "end", 10) === 9, "rowNav home/end")
    check("minimal", L.rowNav(0, "right", 0) === -1 && L.rowNav(-1, "right", 3) === 0, "rowNav empty / no selection")
    check("minimal", d.rail.filter && d.rail.wallhaven && d.rail.steam && d.rail.random && d.rail.lightDark && d.rail.effects && d.rail.audio, "all rail items default on")
    check("minimal", d.rail.settings === true, "settings always on")
    check("minimal", d.hideWindows === true && d.previewOnSelect === true, "hide+preview default on")
    check("minimal", d.grid.columns === 5 && d.grid.thumbHeight === 180, "grid defaults got " + JSON.stringify(d.grid))
    check("minimal", d.colorsFile === "~/.config/quickshell/lockscreen/colors.json", "default colorsFile")
    var c = L.normalizeConfig({ selectorUi: "minimal", minimalUi: { rail: { steam: false, settings: false }, grid: { columns: 99, thumbHeight: 10 }, hideWindows: false } })
    check("minimal", c.selectorUi === "minimal", "selectorUi minimal")
    check("minimal", c.rail.steam === false && c.rail.wallhaven === true, "steam off, others on")
    check("minimal", c.rail.settings === true, "settings cannot be disabled")
    check("minimal", c.grid.columns === 10 && c.grid.thumbHeight === 80, "grid clamped got " + JSON.stringify(c.grid))
    check("minimal", c.hideWindows === false, "hide off")
    check("minimal", L.normalizeConfig({}).minimalUi === undefined && L.normalizeConfig({}).font === "Adwaita Sans", "default font")
    check("minimal", L.normalizeConfig({ minimalUi: { font: " Fira Sans " } }).font === "Fira Sans", "custom font trimmed")
    check("minimal", L.normalizeConfig({ minimalUi: { font: 3 } }).font === "Adwaita Sans", "bad font ignored")
    check("minimal", L.normalizeConfig({ minimalUi: { coverOtherMonitors: false } }).hideWindows === false, "legacy coverOtherMonitors honoured")
    check("minimal", L.normalizeConfig({}).accent === "white", "accent defaults to white")
    check("minimal", L.normalizeConfig({}).blockKeybinds === true, "keybinds blocked by default")
    check("minimal", L.normalizeConfig({}).waitForTransition === false, "wait for transition off by default")
    check("minimal", L.normalizeConfig({ minimalUi: { waitForTransition: true } }).waitForTransition === true, "wait for transition on")
    check("minimal", L.normalizeConfig({ minimalUi: { blockKeybinds: false } }).blockKeybinds === false, "keybind block opt-out")
    check("minimal", JSON.stringify(L.normalizeConfig({}).toggleKeys) === JSON.stringify(["ALT + X", "SUPER + ALT + X"]), "default toggle keys")
    check("minimal", JSON.stringify(L.normalizeConfig({ minimalUi: { toggleKeys: ["SUPER + W", "bad\"key", 3] } }).toggleKeys) === JSON.stringify(["SUPER + W"]), "toggle keys sanitised")
    check("minimal", L.normalizeConfig({ minimalUi: { accent: "matugen" } }).accent === "matugen", "matugen accent opt-in")
    check("minimal", L.normalizeConfig({ minimalUi: { accent: "blue" } }).accent === "white", "unknown accent -> white")
    check("minimal", L.normalizeConfig({ selectorUi: "bogus" }).selectorUi === "classic", "unknown selectorUi -> classic")
    check("minimal", L.normalizeConfig(null).selectorUi === "classic", "null data ok")

    var m = L.mapMatugen({ primary: "#9499b2", on_primary: "#181e32", surface: "#131315", surface_container: "#201f21",
                           surface_container_high: "#2a2a2b", on_surface: "#c2bfc1", on_surface_variant: "#9a99a1", outline: "#77777e" })
    check("minimal", m.primary === "#9499b2" && m.primaryText === "#181e32", "primary/onPrimary mapped")
    check("minimal", m.surfaceText === "#c2bfc1" && m.surfaceContainer === "#201f21", "surface mapped")
    check("minimal", m.surfaceVariant === "#2a2a2b", "surfaceVariant falls back to surface_container_high got " + m.surfaceVariant)
    check("minimal", m.surfaceVariantText === "#9a99a1" && m.outline === "#77777e", "variant text/outline")
    check("minimal", m.background === "#131315" && m.backgroundText === "#c2bfc1", "background from surface")
    check("minimal", !("tertiary" in m), "missing keys omitted")

    check("minimal", L.gridNav(0, "right", 5, 12) === 1, "right")
    check("minimal", L.gridNav(11, "right", 5, 12) === 11, "right clamps at end")
    check("minimal", L.gridNav(0, "left", 5, 12) === 0, "left clamps at 0")
    check("minimal", L.gridNav(2, "down", 5, 12) === 7, "down one row")
    check("minimal", L.gridNav(9, "down", 5, 12) === 11, "down past end -> last")
    check("minimal", L.gridNav(10, "down", 5, 12) === 10, "down on last row stays")
    check("minimal", L.gridNav(7, "down", 5, 12) === 11, "down into partial last row -> last")
    check("minimal", L.gridNav(7, "up", 5, 12) === 2, "up one row")
    check("minimal", L.gridNav(3, "up", 5, 12) === 3, "up on first row stays")
    check("minimal", L.gridNav(4, "home", 5, 12) === 0 && L.gridNav(4, "end", 5, 12) === 11, "home/end")
    check("minimal", L.gridNav(0, "pagedown", 5, 40) === 15 && L.gridNav(20, "pageup", 5, 40) === 5, "page = 3 rows")
    check("minimal", L.gridNav(0, "down", 5, 0) === -1, "empty -> -1")
    check("minimal", L.gridNav(-1, "right", 5, 3) === 0, "no selection -> first")

    var r = L.railItems(L.normalizeConfig({}).rail)
    var ids = r.map(function(x) { return x.id })
    check("minimal", eq(ids, ["views", "filter", "wallhaven", "steam", "random", "lightDark", "effects", "audio", "spacer", "settings"]), "rail order got " + JSON.stringify(ids))
    check("minimal", r[0].kind === "sheet" && r[1].kind === "panel" && r[2].kind === "sheet" && r[4].kind === "action" && r[7].kind === "panel" && r[9].kind === "sheet", "rail kinds")
    var r2 = L.railItems(c.rail).map(function(x) { return x.id })
    check("minimal", r2.indexOf("steam") === -1 && r2.indexOf("settings") !== -1, "disabled item hidden got " + JSON.stringify(r2))
  }

  function testSmartFolders(SF) {
    if (!SF) { root.fails.push("smart: SmartFolders.js not loaded"); return }
    var cats = {
      "makima (chainsaw man)": { c: "Characters", a: [] },
      "chainsaw man": { c: "Series", a: ["csm"] },
      "jujutsu kaisen": { c: "Series", a: ["jjk"] },
      "satoru gojo": { c: "Characters", a: ["gojo satoru"] },
      "anime girls": { c: "Characters", a: [] },
      "fern (sousou no frieren)": { c: "Characters", a: [] }
    }
    var items = [
      { key: "a", tags: ["makima (chainsaw man)", "anime girls"], text: "wallhaven-a.webp" },
      { key: "b", tags: ["woman", "red hair"], text: "123 Makima Bloody" },              // a scene, by its title
      { key: "c", tags: ["mountain", "clouds"], text: "456 JJK - Scenery" },             // alias in a title
      { key: "d", tags: ["satoru gojo", "jujutsu kaisen"], text: "wallhaven-d.webp" },
      { key: "e", tags: ["Satoru Gojo"], text: "789 Gojo Satoru edit" },
      { key: "f", tags: ["fern", "plant", "leaf"], text: "Dark Leaf Plant" },            // a fern, not Fern
      { key: "g", tags: ["fern (sousou no frieren)"], text: "" },
      { key: "h", tags: ["landscapes", "hills"], text: "Animated Forest Snow 4k" }
    ]
    var out = SF.build(items, cats, 2)
    var by = {}
    out.forEach(function(f) { by[f.id] = Object.keys(f.keys).sort().join(",") })
    check("smart", by["char:makima (chainsaw man)"] === "a,b", "makima by tag and title got " + by["char:makima (chainsaw man)"])
    check("smart", by["fr:chainsaw man"] === "a,b", "a character counts for its franchise got " + by["fr:chainsaw man"])
    check("smart", by["fr:jujutsu kaisen"] === "c,d,e", "jjk alias in a title, gojo's franchise by company got " + by["fr:jujutsu kaisen"])
    check("smart", by["char:satoru gojo"] === "d,e", "gojo got " + by["char:satoru gojo"])
    check("smart", by["char:anime girls"] === undefined, "generic Characters tags are no folder")
    check("smart", by["char:fern (sousou no frieren)"] === undefined, "the fern plant isn't Fern (one wallpaper left: no folder)")
    check("smart", by["theme:landscape"] === "c,h", "landscapes from tags (plural) got " + by["theme:landscape"])
    check("smart", by["theme:winter"] === undefined, "one-wallpaper themes are no folder")
    check("smart", by["theme:nature"] === "f,h", "nature from tags and a title word got " + by["theme:nature"])
    var one = SF.build(items, cats, 1)
    check("smart", one.some(function(f) { return f.id === "theme:winter" }), "a title word finds a theme (snow)")
    check("smart", out[0].kind === "franchise" && out[out.length - 1].kind === "theme", "franchises, characters, then themes")
    check("smart", SF.build([], {}, 2).length === 0, "empty library -> no folders")
  }

  function testMatugenColors(mc, ML) {
    if (!mc) return
    check("matugen", Qt.colorEqual(mc.primary, "#f2f2f2"), "fallback primary is white, got " + mc.primary)
    mc.followMatugen = false
    mc.applyText('{"primary":"#112233"}')
    check("matugen", Qt.colorEqual(mc.primary, "#f2f2f2"), "white accent ignores the matugen file")
    mc.followMatugen = true
    mc.applyText('{"primary":"#112233","on_surface":"#eeeeee","surface_container_high":"#333333"}')
    check("matugen", Qt.colorEqual(mc.primary, "#112233"), "primary from file got " + mc.primary)
    check("matugen", Qt.colorEqual(mc.surfaceText, "#eeeeee"), "surfaceText from on_surface")
    check("matugen", Qt.colorEqual(mc.surfaceVariant, "#333333"), "surfaceVariant from container_high")
    check("matugen", Qt.colorEqual(mc.backgroundText, "#eeeeee"), "backgroundText follows")
    mc.applyText("not json")
    check("matugen", Qt.colorEqual(mc.primary, "#112233"), "bad json keeps colours")
    // Caelestia's scheme.json: camelCase keys, hex without #
    mc.followMatugen = false
    mc.followCaelestia = true
    mc.applyText('{"name":"dynamic","mode":"light","colours":{"primary":"8aa9f9","onSurface":"2f323a","surfaceContainerHigh":"e6e8f1","bogus":"zz"}}')
    check("caelestia", Qt.colorEqual(mc.primary, "#8aa9f9"), "primary from the Caelestia scheme got " + mc.primary)
    check("caelestia", Qt.colorEqual(mc.surfaceText, "#2f323a"), "surfaceText from onSurface")
    check("caelestia", Qt.colorEqual(mc.surfaceVariant, "#e6e8f1"), "surfaceVariant falls back to container_high")
    check("caelestia", Qt.colorEqual(mc.outline, "#7a7a7e"), "missing keys keep the neutral default")
    mc.followCaelestia = false
    mc.applyMap({})
    check("caelestia", Qt.colorEqual(mc.primary, "#f2f2f2"), "an empty palette goes back to white")
    check("caelestia", ML.normalizeConfig({ minimalUi: { accent: "caelestia" } }).accent === "caelestia", "accent caelestia kept")
    check("caelestia", ML.normalizeConfig({ minimalUi: { accent: "nope" } }).accent === "white", "unknown accent -> white")
  }

  Component.onCompleted: {
    var qmlDir = Quickshell.env("SKWD_WALL_QML")
    if (!qmlDir) {
      console.error("QMLTEST ENV ERROR: SKWD_WALL_QML unset")
      root.resultCode = 2
      return
    }

    var S = Qt.createQmlObject(
      'import QtQuick\n' +
      'import "services"\n' +
      'QtObject {\n' +
      '  property var color: ColorMapping\n' +
      '  property var image: ImageService\n' +
      '  property var meta: FileMetadataService\n' +
      '  property var watch: WatcherService\n' +
      '  property var analysis: WallpaperAnalysisService\n' +
      '}',
      root, "file://" + qmlDir + "/__singletons.qml")

    function comp(rel, props) {
      var c = Qt.createComponent("file://" + qmlDir + "/" + rel)
      if (c.status !== Component.Ready) {
        root.fails.push("LOAD " + rel + ": " + c.errorString())
        return null
      }
      return c.createObject(root, props || {})
    }

    var ML = null
    try {
      ML = Qt.createQmlObject('import QtQuick\nimport "minimal/MinimalLogic.js" as L\nQtObject { property var lib: L }',
        root, "file://" + qmlDir + "/__minimal.qml").lib
    } catch (e) { root.fails.push("LOAD minimal/MinimalLogic.js: " + e) }
    testMinimalLogic(ML)
    var SFL = null
    try {
      SFL = Qt.createQmlObject('import QtQuick\nimport "minimal/SmartFolders.js" as SF\nQtObject { property var lib: SF }',
        root, "file://" + qmlDir + "/__smart.qml").lib
    } catch (e) { root.fails.push("LOAD minimal/SmartFolders.js: " + e) }
    testSmartFolders(SFL)
    testMatugenColors(comp("minimal/MatugenColors.qml", { filePath: "" }), ML)
    testColor(S ? S.color : null)
    testImage(S ? S.image : null)
    testMeta(S ? S.meta : null)
    testWatcher(S ? S.watch : null)
    testTagCloud(comp("wallpaper/TagCloud.qml", {}))
    testTagPillFlow(comp("wallpaper/TagPillFlow.qml", {}))
    testWallhaven(comp("wallpaper/WallhavenService.qml", { wallpaperDir: "/tmp/wp" }))
    testSteam(comp("wallpaper/SteamWorkshopService.qml", { weDir: "/tmp/we" }))
    testSupersede(comp("wallpaper/WallhavenService.qml", { wallpaperDir: "/tmp/wp" }), "wallhaven")
    testSupersede(comp("wallpaper/SteamWorkshopService.qml", { weDir: "/tmp/we" }), "steam")
    testSteamCache(function() { return comp("wallpaper/SteamWorkshopService.qml", { weDir: "/tmp/we", _thumbsOff: true }) })
    testSelector(comp("wallpaper/WallpaperSelectorService.qml", {
      scriptsDir: "/tmp", homeDir: "/tmp", wallpaperDir: "/tmp/wp", videoDir: "/tmp/vid",
      cacheBaseDir: "/tmp/cache", weDir: "/tmp/we", weAssetsDir: "/tmp/wea", showing: false
    }), S ? S.analysis : null)
    testCustomOrder(comp("wallpaper/CustomOrder.qml", {}), comp("wallpaper/WallpaperSelectorService.qml", {
      scriptsDir: "/tmp", homeDir: "/tmp", wallpaperDir: "/tmp/wp", videoDir: "/tmp/vid",
      cacheBaseDir: "/tmp/cache", weDir: "/tmp/we", weAssetsDir: "/tmp/wea", showing: false
    }))

    if (root.fails.length > 0) {
      console.error("QMLTEST FAIL (" + root.fails.length + " of " + root.checks + " checks):")
      for (var i = 0; i < root.fails.length; i++)
        console.error("  - " + root.fails[i])
      root.resultCode = 1
    } else {
      console.warn("QMLTEST PASS (" + root.checks + " checks)")
      root.resultCode = 0
    }
  }
}
