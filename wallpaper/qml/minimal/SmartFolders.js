.pragma library

// Smart folders for the Folders view: wallpapers grouped by character, franchise and scenery,
// worked out from their tags (Wallhaven's and Ollama's), their names and Workshop titles.
//
//   build(items, cats, minCount) -> [{ id, kind, label, sub, icon, keys: {key: true}, n }]
//
// items: [{ key, tags: [...], text: "name + Workshop title" }]
// cats:  scripts/tag-categories' map, tag -> { c: Wallhaven category, a: [aliases] } (may be {})
//
// Characters: tags Wallhaven files under Characters, and any "name (franchise)" tag.
// Franchises: Series / Games / Movies / ... tags, and the "(franchise)" part of a character tag.
// Both are then looked for in every other wallpaper's tags, name and title, so a Workshop scene
// called "Mitaka Asa" or "JJK - Scenery" (Ollama only tagged "girl", "mountain") lands in its
// folder too, and a character's wallpapers also count for its franchise.
// Themes: fixed word lists over the tags (plus Wallhaven's Landscapes / Space / ... categories).
//
// A folder needs minCount wallpapers (default 2): a folder of one is no folder.

var CHARACTER_CATS = ["characters", "fictional characters"]
var FRANCHISE_CATS = ["series", "games", "video games", "movies", "tv", "tv series", "tv shows",
                      "comics", "cartoons", "books", "literature", "franchises", "entertainment"]
// Characters-category tags that name no one
var GENERIC = ["anime girls", "anime boys", "anime girl", "anime boy", "original characters", "original character",
               "video game characters", "video game girls", "video game boys", "video game art", "fan art",
               "chibi", "anime", "manga", "fictional character", "fictional characters", "characters", "character",
               "women", "men", "girls", "boys", "entertainment", "anime screenshot", "pixiv",
               "elf girl", "elf", "creature", "monster", "maid", "schoolgirl", "witch", "demon", "angel", "robot",
               "cyborg", "knight", "samurai", "ninja", "vampire", "catgirl", "cat girl", "fox girl", "princess",
               "mecha", "mecha girls", "soldier", "warrior", "pokémon", "pokemon"]
// one-word names that are also everyday words: only an exact tag (or the franchise beside it) counts
var COMMON = ["fern", "stark", "power", "angel", "demon", "rain", "snow", "sky", "star", "stars", "moon", "sun", "night",
              "dark", "light", "girl", "boy", "nature", "city", "ocean", "sea", "storm", "shadow", "ghost", "king",
              "queen", "knight", "witch", "eve", "hope", "grace", "joy", "may", "june", "summer", "winter", "autumn",
              "spring", "red", "blue", "black", "white", "rose", "lily", "iris", "ash", "jade", "ruby", "amber",
              "max", "art", "game", "games", "series", "edit", "wallpaper", "scenery", "background"]

// id, label, icon, words (tags or title words, singular), cats (Wallhaven categories)
var THEMES = [
  { id: "landscape", label: "Landscapes", icon: "\u{f02f5}",
    words: ["landscape", "mountain", "hill", "valley", "field", "meadow", "canyon", "desert", "waterfall", "mount fuji",
            "countryside", "scenery", "lake", "river", "cliff", "volcano", "glacier", "fjord", "plain"],
    cats: ["landscapes"] },
  { id: "city", label: "Cityscapes", icon: "\u{f0146}",
    words: ["city", "cityscape", "skyline", "skyscraper", "building", "street", "city light", "urban", "rooftop",
            "tokyo", "downtown", "neon", "architecture", "town", "alley"],
    cats: ["cities", "architecture"] },
  { id: "space", label: "Space", icon: "\u{f01e7}",
    words: ["space", "galaxy", "nebula", "planet", "universe", "earth", "solar system", "astronaut", "cosmos",
            "milky way", "star field", "spaceship", "black hole", "asteroid"],
    cats: ["space"] },
  { id: "nature", label: "Nature", icon: "\u{f0405}",
    words: ["nature", "forest", "tree", "pine tree", "flower", "plant", "foliage", "blossom", "cherry blossom", "leaf",
            "grass", "petal", "jungle", "wood", "moss"],
    cats: ["plants"] },
  { id: "water", label: "Ocean & water", icon: "\u{f078d}",
    words: ["sea", "ocean", "water", "wave", "beach", "coastline", "coast", "shore", "underwater", "island", "bay"],
    cats: [] },
  { id: "sunset", label: "Sunsets", icon: "\u{f059a}",
    words: ["sunset", "sunrise", "dusk", "dawn", "golden hour", "evening", "twilight"], cats: [] },
  { id: "night", label: "Night", icon: "\u{f0594}",
    words: ["night", "night sky", "moon", "moonlight", "starry night", "stars", "low light", "midnight"], cats: [] },
  { id: "winter", label: "Snow & winter", icon: "\u{f0717}",
    words: ["snow", "winter", "ice", "snowing", "snowflake", "frost", "snowy"], cats: [] },
  { id: "rain", label: "Rain", icon: "\u{f0597}",
    words: ["rain", "rainy", "raindrop", "storm", "thunderstorm", "wet"], cats: [] },
  { id: "sky", label: "Sky & clouds", icon: "\u{f02f3}",
    words: ["cloud", "sky", "skyscape", "overcast", "cloudy"], cats: [] },
  { id: "anime", label: "Anime", icon: "\u{f0674}",
    words: ["anime", "manga", "anime girl", "anime boy", "anime screenshot", "anime-girl"], cats: ["anime & manga"] },
  { id: "art", label: "Art & painting", icon: "\u{f00e3}",
    words: ["renaissance", "painting", "sculpture", "statue", "digital painting", "oil painting", "classical art",
            "fine art", "traditional art", "sketch", "drawing", "illustration"], cats: ["traditional"] },
  { id: "abstract", label: "Abstract", icon: "\u{f0831}",
    words: ["abstract", "shape", "gradient", "line", "geometry", "fractal", "swirl", "smoke", "pattern", "curve",
            "low poly", "glitch art"], cats: [] },
  { id: "minimal", label: "Minimal", icon: "\u{f0374}",
    words: ["minimalism", "minimalist", "simple background", "black background", "minimal", "emptiness", "void",
            "solid color"], cats: [] },
  { id: "pixel", label: "Pixel art", icon: "\u{f0297}",
    words: ["pixel art", "pixel", "8-bit", "16-bit", "retro game"], cats: [] },
  { id: "vehicle", label: "Cars & vehicles", icon: "\u{f010b}",
    words: ["car", "vehicle", "motorcycle", "train", "sports car", "jdm", "aircraft", "airplane", "ship", "boat"],
    cats: ["cars & motorcycles", "aircraft", "ships"] },
  { id: "animal", label: "Animals", icon: "\u{f03e9}",
    words: ["cat", "dog", "bird", "animal", "fox", "wolf", "dragon", "fish", "horse", "deer", "owl"],
    cats: ["animals"] }
]

var ICON_CHARACTER = "\u{f0004}"
var ICON_FRANCHISE = "\u{f0381}"

// lower-case, accents kept, everything that isn't a letter or digit -> one space
function norm(s) {
  return String(s || "").toLowerCase().replace(/[^0-9a-zÀ-ɏ぀-ヿ一-鿿]+/g, " ").trim()
}
// crude singular: "mountains" -> "mountain", "cities" -> "city" (leaves "glass", "nebula", "series")
function singular(w) {
  if (w.length > 4 && /ies$/.test(w)) return w.slice(0, -3) + "y"
  if (w.length > 3 && /[^su]s$/.test(w)) return w.slice(0, -1)
  return w
}
function phraseSingular(p) { return p.split(" ").map(singular).join(" ") }

function titleCase(s) {
  return String(s || "").split(" ").map(function(w) {
    return w ? w.charAt(0).toUpperCase() + w.slice(1) : w
  }).join(" ")
}

// "makima (chainsaw man)" -> { name: "makima", fr: "chainsaw man" }
function splitParen(tag) {
  var m = /^(.+?)\s*\(([^()]+)\)\s*$/.exec(tag)
  return m ? { name: m[1].trim(), fr: m[2].trim() } : null
}

// does the haystack (" " + normalised words + " ") hold this name? Multi-word names also match
// in any order ("asa mitaka" finds "Mitaka Asa").
function _has(hay, words, name) {
  var n = norm(name)
  if (!n) return false
  if (hay.indexOf(" " + n + " ") >= 0) return true
  var parts = n.split(" ")
  if (parts.length < 2) return false
  for (var i = 0; i < parts.length; i++) if (!words[parts[i]]) return false
  return true
}

function build(items, cats, minCount) {
  cats = cats || {}
  var min = minCount > 0 ? minCount : 2
  var generic = {}
  GENERIC.forEach(function(g) { generic[g] = true })
  var common = {}
  COMMON.forEach(function(g) { common[g] = true })
  var charCats = {}, frCats = {}
  CHARACTER_CATS.forEach(function(c) { charCats[c] = true })
  FRANCHISE_CATS.forEach(function(c) { frCats[c] = true })

  function catOf(tag) { var e = cats[tag]; return e && e.c ? String(e.c).toLowerCase() : "" }
  function aliasesOf(tag) { var e = cats[tag]; return e && Array.isArray(e.a) ? e.a : [] }

  // ── 1. who and what exists: from the tags ──
  var chars = {}   // tag -> { label, fr (franchise key or ""), names: [...] }
  var frs = {}     // key -> { label, names: [...] }
  function addFr(key, label) {
    key = norm(key)
    if (!key || generic[key]) return ""
    if (!frs[key]) {
      var names = [key].concat(aliasesOf(key).filter(function(a) { return norm(a).length >= 3 }))
      frs[key] = { label: label || titleCase(key), names: names }
    }
    return key
  }
  var prepared = []
  for (var i = 0; i < items.length; i++) {
    var it = items[i]
    var tags = (it.tags || []).map(function(t) { return String(t || "").toLowerCase().trim() }).filter(function(t) { return t })
    prepared.push({ key: it.key, tags: tags, text: it.text || "" })
    for (var t = 0; t < tags.length; t++) {
      var tag = tags[t]
      if (generic[tag]) continue
      var c = catOf(tag)
      var p = splitParen(tag)
      if (p && (charCats[c] || !c)) {
        var fk = addFr(p.fr)
        if (!chars[tag]) chars[tag] = { label: titleCase(p.name), fr: fk, names: [p.name] }
      } else if (charCats[c]) {
        if (!chars[tag]) chars[tag] = { label: titleCase(tag), fr: "", names: [tag] }
      } else if (frCats[c]) {
        addFr(tag, titleCase(tag))
      }
    }
  }
  for (var ck in chars) {
    var al = aliasesOf(ck).filter(function(a) { return norm(a).length >= 3 && !generic[a] })
    chars[ck].names = chars[ck].names.concat(al)
  }

  // ── 2. a character's franchise from the company it keeps (most common franchise tag beside it) ──
  var votes = {}
  for (var vi = 0; vi < prepared.length; vi++) {
    var pt = prepared[vi].tags
    var here = pt.filter(function(x) { return !!frs[x] })
    if (here.length === 0) continue
    for (var vt = 0; vt < pt.length; vt++) {
      var ch = chars[pt[vt]]
      if (!ch || ch.fr) continue
      var v = votes[pt[vt]] || (votes[pt[vt]] = {})
      here.forEach(function(f) { v[f] = (v[f] || 0) + 1 })
    }
  }
  for (var vk in votes) {
    var best = "", bn = 0
    for (var f in votes[vk]) if (votes[vk][f] > bn) { best = f; bn = votes[vk][f] }
    chars[vk].fr = best
  }

  // ── 3. who is in each wallpaper ──
  var charKeys = {}, frKeys = {}
  function put(map, k, key) { (map[k] || (map[k] = {}))[key] = true }
  // can this name match free text (a title), or only a tag?
  function textOk(name, frMatched) {
    var n = norm(name)
    if (n.indexOf(" ") >= 0) return n.length >= 5
    if (frMatched) return n.length >= 3
    return n.length >= 5 && !common[n]
  }
  for (var pi = 0; pi < prepared.length; pi++) {
    var P = prepared[pi]
    var tagSet = {}
    P.tags.forEach(function(x) { tagSet[x] = true })
    var hayNorm = norm(P.tags.join(" | ") + " " + P.text)
    var hay = " " + hayNorm + " "
    var words = {}
    hayNorm.split(" ").forEach(function(w) { if (w) words[w] = true })
    var textHay = " " + norm(P.text) + " "
    var textWords = {}
    norm(P.text).split(" ").forEach(function(w) { if (w) textWords[w] = true })

    var frHere = {}
    for (var fk2 in frs) {
      var F = frs[fk2]
      var hit = !!tagSet[fk2]
      for (var fn = 0; !hit && fn < F.names.length; fn++) {
        var nm = F.names[fn]
        if (tagSet[nm]) hit = true
        else if (textOk(nm, false) && _has(hay, words, nm)) hit = true
        else if (norm(nm).length >= 3 && norm(nm).indexOf(" ") < 0 && textHay.indexOf(" " + norm(nm) + " ") >= 0
                 && !common[norm(nm)]) hit = true   // short aliases ("jjk", "wuwa") in a title
      }
      if (hit) { frHere[fk2] = true; put(frKeys, fk2, P.key) }
    }
    for (var ck2 in chars) {
      var C = chars[ck2]
      var chit = !!tagSet[ck2]
      var frOk = !!(C.fr && frHere[C.fr])
      for (var cn = 0; !chit && cn < C.names.length; cn++) {
        var cnm = C.names[cn]
        // a bare everyday word ("fern" the plant) only names the character beside its franchise
        if (tagSet[cnm] && (frOk || !common[norm(cnm)])) chit = true
        else if (textOk(cnm, frOk) && _has(textHay, textWords, cnm)) chit = true
      }
      if (chit) {
        put(charKeys, ck2, P.key)
        if (C.fr) put(frKeys, C.fr, P.key)
      }
    }
  }

  // ── 4. themes ──
  var themeKeys = {}
  var themeWords = THEMES.map(function(th) {
    var w = {}
    th.words.forEach(function(x) { w[phraseSingular(norm(x))] = true })
    var c = {}
    th.cats.forEach(function(x) { c[x] = true })
    return { w: w, c: c }
  })
  for (var qi = 0; qi < prepared.length; qi++) {
    var Q = prepared[qi]
    var cand = {}
    Q.tags.forEach(function(x) { cand[phraseSingular(norm(x))] = true })
    norm(Q.text).split(" ").forEach(function(x) { if (x.length >= 3) cand[singular(x)] = true })
    for (var ti = 0; ti < THEMES.length; ti++) {
      var tw = themeWords[ti], hitT = false
      for (var cw in cand) if (tw.w[cw]) { hitT = true; break }
      for (var qt = 0; !hitT && qt < Q.tags.length; qt++) if (tw.c[catOf(Q.tags[qt])]) hitT = true
      if (hitT) put(themeKeys, THEMES[ti].id, Q.key)
    }
  }

  // ── 5. folders, biggest first ──
  function count(m) { return m ? Object.keys(m).length : 0 }
  function byCount(a, b) { return b.n - a.n || (a.label < b.label ? -1 : a.label > b.label ? 1 : 0) }
  var outC = [], outF = [], outT = []
  for (var a in chars) {
    var n = count(charKeys[a])
    if (n >= min) outC.push({ id: "char:" + a, kind: "character", label: chars[a].label,
                              sub: chars[a].fr && frs[chars[a].fr] ? frs[chars[a].fr].label : "",
                              icon: ICON_CHARACTER, keys: charKeys[a], n: n })
  }
  for (var b in frs) {
    var nf = count(frKeys[b])
    if (nf >= min) outF.push({ id: "fr:" + b, kind: "franchise", label: frs[b].label, sub: "",
                               icon: ICON_FRANCHISE, keys: frKeys[b], n: nf })
  }
  for (var tj = 0; tj < THEMES.length; tj++) {
    var nt = count(themeKeys[THEMES[tj].id])
    if (nt >= min) outT.push({ id: "theme:" + THEMES[tj].id, kind: "theme", label: THEMES[tj].label, sub: "",
                               icon: THEMES[tj].icon, keys: themeKeys[THEMES[tj].id], n: nt })
  }
  outC.sort(byCount); outF.sort(byCount); outT.sort(byCount)
  return outF.concat(outC, outT)
}
