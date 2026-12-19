pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import ".."
import "../services"

// Advanced settings in the minimal style: sections on the left, rows on the right. Replaces
// wallpaper/SettingsPanel.qml for the minimal picker. Rows are data (see _sections): each one
// reads Config.<cfg> (or get()) and writes Config.saveKey(<key>) (or set()), so the keys are
// exactly the ones the classic pages write. Settings that only shape the classic selector
// (its display modes, grid sizes, bars, UI scale, keybind sheet) have no meaning here and are left out.
Item {
  id: st

  property var colors
  property var service
  property bool previewMode: false
  signal closeRequested()
  signal themeChanged(string scheme, string mode, int colorIndex)

  property string section: "general"
  property var _themes: []           // gowall theme names (effects.list -> theme.theme options)
  property var _ollamaModels: []
  property bool _ollamaFetching: false
  property string _optimizeResult: ""
  property bool _recomputing: false
  property bool _backdropRefreshing: false
  property bool _snippetCopied: false
  property string _notice: ""         // e.g. "restart required"

  implicitHeight: Math.min(820, (parent && parent.parent ? parent.parent.height : 900) - 140)
  height: implicitHeight
  focus: true
  Keys.onEscapePressed: {
    if (confirm.visible) confirm.visible = false
    else closeRequested()
  }

  function _font() { return colors ? colors.font : "sans" }
  function _fg(a) { return colors ? colors.alpha(colors.surfaceText, a) : Qt.rgba(1, 1, 1, a) }
  function _save(k, v) { Config.saveKey(k, v) }
  function _val(d) { return d.get ? d.get() : (d.cfg ? Config[d.cfg] : undefined) }
  function _put(d, v) {
    if (d.set) d.set(v)
    else if (d.key) _save(d.key, v)
  }
  function _retheme(scheme, mode, idx) { if (!previewMode) themeChanged(scheme, mode, idx) }
  function _restartNotice() { _notice = "Directory changes take effect after restarting the picker and the daemon (systemctl --user restart skwd-daemon)." }

  function _fetchOllamaModels() {
    _ollamaFetching = true
    ollamaFetch.out = ""
    ollamaFetch.command = ["curl", "-s", "--max-time", "5", (Config.ollamaUrl || "http://localhost:11434") + "/api/tags"]
    ollamaFetch.running = true
  }
  Process {
    id: ollamaFetch
    property string out: ""
    stdout: SplitParser { onRead: data => { ollamaFetch.out += data } }
    onExited: function(code) {
      st._ollamaFetching = false
      try { st._ollamaModels = code === 0 ? (JSON.parse(out.trim()).models || []).map(m => m.name).sort() : [] }
      catch (e) { st._ollamaModels = [] }
    }
  }

  Connections {
    target: ImageOptimizeService
    function onFinished(optimized, skippedCount, failed) {
      var parts = []
      if (optimized > 0) parts.push(optimized + " optimised")
      if (skippedCount > 0) parts.push(skippedCount + " skipped")
      if (failed > 0) parts.push(failed + " failed")
      st._optimizeResult = parts.join(" · ") || "Nothing to optimise"
    }
  }

  Component.onCompleted: {
    DaemonClient.call("effects.list", {}, function(result, err) {
      if (err || !result || !result.effects) return
      for (var i = 0; i < result.effects.length; i++) {
        var eff = result.effects[i]
        if (eff.id !== "theme" || !eff.params) continue
        for (var j = 0; j < eff.params.length; j++)
          if (eff.params[j].id === "theme") {
            st._themes = (eff.params[j].options || []).map(function(o) {
              return typeof o === "object" ? { value: o.mode, label: o.label || o.mode } : o
            })
            return
          }
      }
    })
    if (Config.ollamaEnabled) _fetchOllamaModels()
  }

  // ── sections and rows ──
  readonly property var _shaders: [
    "bounce", "chromatic-bloom", "circle-crop", "colour-distance", "crazy-parametric", "crosswarp",
    "crosshatch", "directional", "directional-scaled", "directional-wipe", "edge-transition", "fadecolor",
    "flyeye", "glitch", "glitch-displace", "heat-melt", "ink-splash", "inkwell-drop", "iris", "liquid-ripple",
    "morph", "mosaic-tumble", "overexposure", "parametric-glitch", "perlin", "pixelate", "pixelfade-wave",
    "plasma-flow", "polar-function", "polka-dots-curtain", "puzzle-right", "randomsquares", "smoke",
    "soft-warp-fade", "static-fade", "voronoi-shatter", "wave-warp", "zoom-blur-pull"
  ].map(function(k) {
    var l = k.replace(/-/g, " ")
    return { value: k, label: l.charAt(0).toUpperCase() + l.slice(1) }
  })

  function _randomGuard(self) {
    var all = { randomIncludeStatic: 0, randomIncludeVideo: 0, randomIncludeWE: 0 }
    return function(v) {
      if (!v) {
        var others = 0
        for (var k in all) if (k !== self.cfg && Config[k]) others++
        if (others === 0) return
      }
      st._save(self.key, v)
    }
  }

  readonly property var _sections: [
    { id: "general", label: "General", icon: "\u{f0493}", rows: [
      { t: "text", label: "Monitor", desc: "Restrict to one monitor (e.g. DP-1). Empty = all monitors.",
        cfg: "mainMonitor", key: "monitor", placeholder: "e.g. DP-1" },
      { t: "choice", label: "Colour source", desc: "Palette extraction for colour filters and sorting.",
        cfg: "colorSource", key: "colorSource",
        opts: [{ value: "ollama", label: "Ollama" }, { value: "magick", label: "ImageMagick" }] },
      { t: "text", label: "Locale", desc: "City name for the weather filter.", cfg: "locale", key: "general.locale",
        placeholder: "e.g. London" },
      { t: "head", label: "Features" },
      { t: "toggle", label: "Matugen", desc: "Generate Material 3 colour schemes from the active wallpaper.",
        cfg: "matugenEnabled", key: "features.matugen" },
      { t: "toggle", label: "Ollama", desc: "Automatic tagging with a local LLM.", cfg: "ollamaEnabled", key: "features.ollama",
        after: function(v) { if (v) st._fetchOllamaModels() } },
      { t: "toggle", label: "Steam Workshop", desc: "Browse and install Wallpaper Engine items.",
        cfg: "steamEnabled", key: "features.steam" },
      { t: "toggle", label: "Wallhaven", desc: "Browse and download wallpapers from wallhaven.cc.",
        cfg: "wallhavenEnabled", key: "features.wallhaven" },
      { t: "head", label: "Audio" },
      { t: "toggle", label: "Mute wallpaper audio", desc: "Silence video and Wallpaper Engine audio.",
        cfg: "wallpaperMute", key: "wallpaperMute" },
      { t: "slider", label: "Wallpaper volume", cfg: "wallpaperVolume", key: "wallpaperVolume",
        from: 0, to: 100, step: 1, suffix: "%", enable: function() { return !Config.wallpaperMute } },
      { t: "head", label: "Recolouring" },
      { t: "toggle", label: "Auto-recolour new wallpapers", desc: "Save a gowall theme-recoloured copy next to each new wallpaper.",
        cfg: "autoRecolorEnabled", key: "effects.autoRecolor" },
      { t: "choice", label: "Recolour theme", wide: true, cfg: "autoRecolorTheme", key: "effects.autoTheme",
        opts: function() { return st._themes }, enable: function() { return Config.autoRecolorEnabled } }
    ]},
    { id: "picker", label: "Picker", icon: "\u{f02e9}", rows: [
      { t: "choice", label: "Picker colours", wide: true,
        desc: "Neutral greys, the wallpaper's matugen palette, or the Caelestia shell's current theme (as the Alt+X strip).",
        get: function() { return Config.minimalUi.accent },
        set: function(v) { st._save("minimalUi.accent", v) },
        opts: [{ value: "white", label: "Neutral" }, { value: "matugen", label: "Wallpaper" },
               { value: "caelestia", label: "Caelestia theme" }] },
      { t: "toggle", label: "Smart folders",
        desc: "The Folders view groups wallpapers by character, franchise and scenery (landscapes, cities, space…) from their tags.",
        get: function() { return Config.minimalUi.smartFolders },
        set: function(v) { st._save("minimalUi.smartFolders", v) } },
      { t: "toggle", label: "Full-resolution previews",
        desc: "Large cards load the full picture, or a full-size still of a video or scene, instead of the small thumbnail.",
        get: function() { return Config.minimalUi.hiresPreviews },
        set: function(v) { st._save("minimalUi.hiresPreviews", v) } }
    ]},
    { id: "behaviour", label: "Behaviour", icon: "\u{f0493}", rows: [
      { t: "toggle", label: "Apply per monitor", desc: "Pick a different wallpaper for each monitor.",
        cfg: "wallpaperPerMonitor", key: "general.wallpaperPerMonitor" },
      { t: "toggle", label: "Video auto-scale", desc: "Scale videos to fit the wallpaper resolution.",
        cfg: "videoAutoScale", key: "features.videoAutoScale" },
      { t: "toggle", label: "Notify on wallpaper change", desc: "Send a notification each time the wallpaper changes.",
        cfg: "notifyOnWallpaperChange", key: "general.notifyOnWallpaperChange" },
      { t: "toggle", label: "Restore wallpaper on startup", desc: "Re-apply the last wallpaper when the daemon starts.",
        cfg: "restoreOnStartup", key: "restoreOnStartup" },
      { t: "toggle", label: "Noctalia favourites",
        desc: "Use the Noctalia shell's favourites: the hearts here and in Noctalia's wallpaper picker are one list.",
        get: function() { return Config.noctaliaFavourites },
        set: function(v) { st._save("minimalUi.noctaliaFavourites", v) },
        when: function() { return Config.yoakeFavourites !== "" } },
      { t: "head", label: "Random rotation" },
      { t: "number", label: "Interval", desc: "Seconds between random rotations.", cfg: "randomInterval",
        key: "general.randomInterval", min: 1, max: 86400, suffix: " s" },
      { t: "toggle", label: "Include images", cfg: "randomIncludeStatic", key: "general.randomIncludeStatic", guard: true },
      { t: "toggle", label: "Include video", cfg: "randomIncludeVideo", key: "general.randomIncludeVideo", guard: true },
      { t: "toggle", label: "Include Wallpaper Engine", cfg: "randomIncludeWE", key: "general.randomIncludeWE", guard: true },
      { t: "toggle", label: "Favourites only", desc: "Only pick favourited wallpapers.",
        cfg: "randomIncludeFavourites", key: "general.randomIncludeFavourites" }
    ]},
    { id: "display", label: "Display", icon: "\u{f0379}", rows: [
      { t: "choice", label: "Wallpaper engine", desc: "What draws static images. Video and Wallpaper Engine items always use the built-in path.",
        cfg: "wallpaperEngine", key: "paper.engine",
        opts: [{ value: "skwd-paper", label: "skwd-paper" }, { value: "awww", label: "awww" }] },
      { t: "choice", label: "Fill mode", desc: "How the wallpaper fits the screen.", cfg: "fillMode", key: "display.fillMode",
        opts: [{ value: "fill", label: "Fill" }, { value: "fit", label: "Fit" }, { value: "stretch", label: "Stretch" },
               { value: "center", label: "Center" }, { value: "tile", label: "Tile" }] },
      // skwd-paper
      { t: "head", label: "Transitions", when: function() { return Config.wallpaperEngine === "skwd-paper" } },
      { t: "toggle", label: "Enable transitions", desc: "Blend between wallpapers with a shader.",
        cfg: "transitionEnabled", key: "transition.enabled", when: function() { return Config.wallpaperEngine === "skwd-paper" } },
      { t: "slider", label: "Duration", cfg: "transitionDurationMs", key: "transition.durationMs", from: 100, to: 10000, step: 50,
        suffix: " ms", valueWidth: 70, when: function() { return Config.wallpaperEngine === "skwd-paper" },
        enable: function() { return Config.transitionEnabled } },
      { t: "toggle", label: "Random shader every time", when: function() { return Config.wallpaperEngine === "skwd-paper" },
        enable: function() { return Config.transitionEnabled },
        get: function() { return Config.transitionShader === "random" },
        set: function(v) {
          if (v) {
            if (Config.transitionShader !== "random") st._save("transition.lastShader", Config.transitionShader)
            st._save("transition.shader", "random")
          } else {
            var fb = (Config._data.transition && Config._data.transition.lastShader) || "morph"
            st._save("transition.shader", fb === "random" ? "morph" : fb)
          }
        } },
      { t: "choice", label: "Shader", wide: true, cfg: "transitionShader", key: "transition.shader",
        opts: function() { return st._shaders },
        when: function() { return Config.wallpaperEngine === "skwd-paper" },
        enable: function() { return Config.transitionEnabled && Config.transitionShader !== "random" } },
      // awww
      { t: "head", label: "awww transition", when: function() { return Config.wallpaperEngine === "awww" } },
      { t: "choice", label: "Type", wide: true, cfg: "awwwTransitionType", key: "paper.awww.transitionType",
        when: function() { return Config.wallpaperEngine === "awww" },
        opts: ["none", "simple", "fade", "wipe", "wave", "grow", "center", "outer", "left", "right", "top", "bottom", "any", "random"]
          .map(function(k) { return { value: k, label: k.charAt(0).toUpperCase() + k.slice(1) } }) },
      { t: "slider", label: "Duration", cfg: "awwwTransitionDurationMs", key: "paper.awww.transitionDurationMs",
        from: 100, to: 10000, step: 50, suffix: " ms", valueWidth: 70, when: function() { return Config.wallpaperEngine === "awww" } },
      { t: "slider", label: "FPS", cfg: "awwwTransitionFps", key: "paper.awww.transitionFps", from: 15, to: 240, step: 1,
        when: function() { return Config.wallpaperEngine === "awww" } },
      { t: "slider", label: "Step", cfg: "awwwTransitionStep", key: "paper.awww.transitionStep", from: 1, to: 255, step: 1,
        when: function() { return Config.wallpaperEngine === "awww" } },
      { t: "slider", label: "Angle", cfg: "awwwTransitionAngle", key: "paper.awww.transitionAngle", from: 0, to: 360, step: 1, suffix: "°",
        when: function() { return Config.wallpaperEngine === "awww" && (Config.awwwTransitionType === "wipe" || Config.awwwTransitionType === "wave") } },
      { t: "slider", label: "Wave width", cfg: "awwwTransitionWaveWidth", key: "paper.awww.transitionWaveWidth", from: 1, to: 500, step: 1,
        when: function() { return Config.wallpaperEngine === "awww" && Config.awwwTransitionType === "wave" } },
      { t: "slider", label: "Wave height", cfg: "awwwTransitionWaveHeight", key: "paper.awww.transitionWaveHeight", from: 1, to: 500, step: 1,
        when: function() { return Config.wallpaperEngine === "awww" && Config.awwwTransitionType === "wave" } },
      { t: "text", label: "Position", desc: "e.g. center, top-left, 0.5,0.5, 200,400", cfg: "awwwTransitionPos",
        key: "paper.awww.transitionPos", placeholder: "center",
        when: function() { return Config.wallpaperEngine === "awww" && (Config.awwwTransitionType === "grow" || Config.awwwTransitionType === "outer") } },
      { t: "toggle", label: "Invert Y", desc: "Flip the Y axis of the transition origin.", cfg: "awwwInvertY", key: "paper.awww.invertY",
        when: function() { return Config.wallpaperEngine === "awww" && (Config.awwwTransitionType === "grow" || Config.awwwTransitionType === "outer") } },
      { t: "text", label: "Bezier", desc: "Control points x1,y1,x2,y2", cfg: "awwwTransitionBezier", key: "paper.awww.transitionBezier",
        placeholder: "0.0,0.0,1.0,1.0", mono: true,
        when: function() { return Config.wallpaperEngine === "awww" && Config.awwwTransitionType === "fade" } },
      { t: "choice", label: "Filter", desc: "Image resampling filter.", wide: true, cfg: "awwwFilter", key: "paper.awww.filter",
        when: function() { return Config.wallpaperEngine === "awww" },
        opts: ["Nearest", "Bilinear", "CatmullRom", "Mitchell", "Lanczos3"] }
    ]},
    { id: "theme", label: "Theme", icon: "\u{f03d8}", rows: [
      { t: "choice", label: "Scheme", desc: "Material 3 colour-generation algorithm.", wide: true,
        get: function() { return Config.matugenScheme.replace("scheme-", "") },
        set: function(v) {
          var full = "scheme-" + v
          st._save("matugen.schemeType", full)
          st._retheme(full, Config.matugenMode, Config.matugenColorIndex)
        },
        opts: [{ value: "content", label: "Content" }, { value: "expressive", label: "Expressive" },
               { value: "fidelity", label: "Fidelity" }, { value: "fruit-salad", label: "Fruit salad" },
               { value: "monochrome", label: "Monochrome" }, { value: "neutral", label: "Neutral" },
               { value: "rainbow", label: "Rainbow" }, { value: "tonal-spot", label: "Tonal spot" },
               { value: "vibrant", label: "Vibrant" }] },
      { t: "choice", label: "Mode", cfg: "matugenMode",
        set: function(v) { st._save("matugen.mode", v); st._retheme(Config.matugenScheme, v, Config.matugenColorIndex) },
        opts: [{ value: "dark", label: "Dark" }, { value: "light", label: "Light" }] },
      { t: "choice", label: "Source colour", desc: "Palette slot used as the seed colour.", cfg: "matugenColorIndex",
        set: function(v) { var i = parseInt(v, 10) | 0; st._save("matugen.colorIndex", i); st._retheme(Config.matugenScheme, Config.matugenMode, i) },
        opts: [{ value: 0, label: "Primary" }, { value: 1, label: "2nd" }, { value: 2, label: "3rd" }, { value: 3, label: "4th" }] },
      { t: "slider", label: "Contrast", desc: "0 = standard, higher = more contrast.", cfg: "matugenContrast", key: "matugen.contrast",
        from: -1, to: 1, step: 0.1, dec: 1 },
      { t: "head", label: "External matugen", when: function() { return Config.matugenEnabled } },
      { t: "text", label: "Config path", desc: "An external matugen config (e.g. from your existing setup).", wide: true, mono: true,
        cfg: "defaultMatugenConfig", key: "defaultMatugenConfig", when: function() { return Config.matugenEnabled } },
      { t: "text", label: "Command", wide: true, mono: true, cfg: "externalMatugenCommand", key: "externalMatugenCommand",
        desc: "%config% = config path · %path% = wallpaper · %scheme% · %mode% · %index% = source colour",
        when: function() { return Config.matugenEnabled } },
      { t: "head", label: "Integrations", when: function() { return Config.matugenEnabled } },
      { t: "custom", c: "integrations", when: function() { return Config.matugenEnabled } }
    ]},
    { id: "performance", label: "Performance", icon: "\u{f04c5}", rows: [
      { t: "head", label: "Image optimisation" },
      { t: "toggle", label: "Auto-optimise new images", desc: "Convert PNG, JPEG and GIF dropped into the wallpaper folder to WebP.",
        cfg: "autoOptimizeImages", key: "performance.autoOptimizeImages" },
      { t: "choice", label: "Quality", desc: "Light q82 · Balanced q88 · Quality q94 (visually lossless)",
        cfg: "imageOptimizePreset", key: "performance.imageOptimizePreset",
        opts: [{ value: "light", label: "Light" }, { value: "balanced", label: "Balanced" }, { value: "quality", label: "Quality" }] },
      { t: "choice", label: "Max resolution", desc: "Larger images are downscaled, smaller ones never upscaled.",
        cfg: "imageOptimizeResolution", key: "performance.imageOptimizeResolution",
        opts: [{ value: "1080p", label: "1080p" }, { value: "2k", label: "2K" }, { value: "4k", label: "4K" }] },
      { t: "action", label: "Optimise all images",
        desc: function() {
          return ImageOptimizeService.running
            ? "Working… " + ImageOptimizeService.progress + " / " + ImageOptimizeService.total
            : (st._optimizeResult || "Run optimisation across the whole wallpaper library.")
        },
        btn: function() { return ImageOptimizeService.running ? "Cancel" : "Optimise…" },
        run: function() {
          if (ImageOptimizeService.running) { ImageOptimizeService.cancel(); return }
          var p = ImageOptimizeService.presets[Config.imageOptimizePreset]
          var r = ImageOptimizeService.resolutions[Config.imageOptimizeResolution]
          confirm.ask("Optimise all images?",
            "Every image in your wallpaper folder is converted to WebP"
              + (p && p.label ? " (" + p.label + ")" : "") + (r && r.label ? ", capped at " + r.label : "")
              + ". Originals go to the trash first.",
            "Optimise", "", function() { ImageOptimizeService.optimize(Config.imageOptimizePreset, Config.imageOptimizeResolution) })
        } },
      { t: "head", label: "Trash" },
      { t: "number", label: "Keep trashed originals", desc: "Days before trashed images are cleaned up.",
        cfg: "imageTrashDays", key: "performance.imageTrashDays", min: 1, max: 365, suffix: " d" },
      { t: "toggle", label: "Delete after retention", desc: "Permanently delete trashed images after that period.",
        cfg: "autoDeleteImageTrash", key: "performance.autoDeleteImageTrash" },
      { t: "head", label: "Cache" },
      { t: "number", label: "Parallel thumbnail jobs", desc: "Jobs that run at once during cache rebuilds.",
        cfg: "maxThumbJobs", key: "performance.maxThumbJobs", min: 1, max: 64 },
      { t: "action", label: "Clear all cached data", desc: "Erase cached thumbnails; they are rebuilt on the next scan.",
        btn: function() { return DaemonClient.cacheRunning ? "Clearing…" : "Clear" }, danger: true,
        run: function() {
          if (DaemonClient.cacheRunning) return
          confirm.ask("Clear the cache?", "All thumbnails are deleted and rebuilt on the next scan.", "Clear", "",
                      function() { if (st.service && st.service.clearData) st.service.clearData(); else DaemonClient.clearData() })
        } },
      { t: "action", label: "Recompute colours", desc: "Re-derive colour buckets and saturation from existing thumbnails. Tags and favourites stay.",
        btn: function() { return st._recomputing ? "Working…" : "Recompute" },
        run: function() {
          if (st._recomputing) return
          st._recomputing = true
          DaemonClient.recomputeColors(function() { recomputeReset.restart() })
        } }
    ]},
    { id: "post", label: "Post-processing", icon: "\u{f018d}", rows: [
      { t: "toggle", label: "Don't apply wallpapers myself", desc: "skwd only picks; drive your own setter with the commands below.",
        cfg: "pickOnlyMode", key: "pickOnlyMode" },
      { t: "toggle", label: "Run on startup restore", desc: "Also run the commands when the daemon restores the last wallpaper.",
        cfg: "postProcessOnRestore", key: "postProcessOnRestore" },
      { t: "head", label: "Commands" },
      { t: "note", label: "Run after every wallpaper change. %path% = file or WE folder · %thumb% = always an image · %type% = image/video/we · %name% = basename" },
      { t: "custom", c: "postCmds" }
    ]},
    { id: "paths", label: "Folders", icon: "\u{f024b}", rows: [
      { t: "text", label: "Wallpapers", wide: true, mono: true, cfg: "wallpaperDir", key: "paths.wallpaper",
        placeholder: "~/Pictures/Wallpapers", after: function() { st._restartNotice() } },
      { t: "text", label: "Videos", desc: "Defaults to the wallpaper folder.", wide: true, mono: true, cfg: "videoDir",
        key: "paths.videoWallpaper", after: function() { st._restartNotice() } },
      { t: "head", label: "Steam" },
      { t: "text", label: "Workshop content", wide: true, mono: true, cfg: "weDir", key: "paths.steamWorkshop",
        after: function() { st._restartNotice() } },
      { t: "text", label: "Wallpaper Engine assets", wide: true, mono: true, cfg: "weAssetsDir", key: "paths.steamWeAssets",
        after: function() { st._restartNotice() } },
      { t: "text", label: "Steam install", wide: true, mono: true, cfg: "steamDir", key: "paths.steam",
        after: function() { st._restartNotice() } }
    ]},
    { id: "we", label: "Wallpaper Engine", icon: "\u{f04d3}", rows: [
      { t: "slider", label: "FPS cap", desc: "Lower values save CPU and GPU.", cfg: "weRenderFps", key: "we_render.fps", from: 1, to: 240, step: 1 },
      { t: "choice", label: "Scaling", desc: "How a scene fits each monitor.", cfg: "weRenderScaling", key: "we_render.scaling",
        opts: ["default", "stretch", "fit", "fill"].map(function(k) { return { value: k, label: k.charAt(0).toUpperCase() + k.slice(1) } }) },
      { t: "choice", label: "Clamp", desc: "How textures wrap at the edges.", cfg: "weRenderClamp", key: "we_render.clamp",
        opts: [{ value: "border", label: "Border" }, { value: "repeat", label: "Repeat" }, { value: "mirror", label: "Mirror" }] },
      { t: "head", label: "Pausing" },
      { t: "toggle", label: "Keep running when fullscreen", desc: "Don't pause while another window is fullscreen.",
        cfg: "weRenderNoFullscreenPause", key: "we_render.noFullscreenPause" },
      { t: "toggle", label: "Only pause for the active fullscreen window",
        desc: "Wayland only. Ignored if the option above is on.",
        cfg: "weRenderFullscreenPauseOnlyActive", key: "we_render.fullscreenPauseOnlyActive" },
      { t: "head", label: "Audio & effects" },
      { t: "toggle", label: "Disable auto-mute", desc: "Keep audio when another app plays sound.",
        cfg: "weRenderNoautomute", key: "we_render.noautomute" },
      { t: "toggle", label: "Disable audio processing", desc: "Skip analysis for audio-reactive wallpapers.",
        cfg: "weRenderNoAudioProcessing", key: "we_render.noAudioProcessing" },
      { t: "toggle", label: "Disable particles", cfg: "weRenderDisableParticles", key: "we_render.disableParticles" },
      { t: "toggle", label: "Disable mouse interaction", cfg: "weRenderDisableMouse", key: "we_render.disableMouse" },
      { t: "toggle", label: "Disable parallax", cfg: "weRenderDisableParallax", key: "we_render.disableParallax" }
    ]},
    { id: "online", label: "Online", icon: "\u{f01da}", rows: [
      { t: "head", label: "Wallhaven" },
      { t: "text", label: "API key", desc: "Needed for NSFW results.", secret: true, mono: true,
        cfg: "wallhavenApiKey", key: "wallhaven.apiKey" },
      { t: "head", label: "Steam Workshop" },
      { t: "choice", label: "Download backend",
        desc: "steamcmd + API key works without Steam running. Steam Client needs Steam open. Takes effect after the daemon restarts.",
        cfg: "steamBackend", key: "steam.backend",
        opts: [{ value: "steamcmd", label: "steamcmd + API key" }, { value: "steam", label: "Steam Client" }] },
      { t: "text", label: "Steam username", desc: "steamcmd backend only.", cfg: "steamUsername", key: "steam.username",
        enable: function() { return Config.steamBackend === "steamcmd" } },
      { t: "text", label: "Steam Web API key", desc: "steamcmd backend only; used to browse the Workshop.", secret: true, mono: true,
        cfg: "steamApiKey", key: "steam.apiKey", enable: function() { return Config.steamBackend === "steamcmd" } }
    ]},
    { id: "ollama", label: "Ollama", icon: "\u{f0b79}", show: function() { return Config.ollamaEnabled }, rows: [
      { t: "text", label: "URL", desc: "Ollama server endpoint.", cfg: "ollamaUrl", key: "ollama.url", mono: true,
        placeholder: "http://localhost:11434", after: function() { st._fetchOllamaModels() } },
      { t: "choice", label: "Model", wide: true, cfg: "ollamaModel", key: "ollama.model",
        desc: function() { return st._ollamaFetching ? "Fetching models…" : st._ollamaModels.length ? "Model used for tagging." : "No models found at that URL." },
        opts: function() { return st._withCurrent(st._ollamaModels, Config.ollamaModel) } },
      { t: "choice", label: "Consolidation model", wide: true, cfg: "ollamaConsolidationModel", key: "ollama.consolidationModel",
        desc: "Merges synonym tags. Can be the same as the tagging model.",
        opts: function() { return st._withCurrent(st._ollamaModels, Config.ollamaConsolidationModel) } },
      { t: "toggle", label: "Tag consolidation", desc: "Experimental: merge synonymous tags.",
        cfg: "ollamaConsolidateEnabled", key: "ollama.consolidateEnabled" },
      { t: "action", label: "Refresh model list", btn: function() { return st._ollamaFetching ? "Fetching…" : "Refresh" },
        run: function() { st._fetchOllamaModels() } },
      { t: "head", label: "Tags" },
      { t: "toggle", label: "Tag new wallpapers", desc: "Tag anything without tags (new downloads too) whenever the picker opens.",
        cfg: "ollamaAutoTag", key: "ollama.autoTag" },
      { t: "action", label: "Tag untagged now", desc: "Run Ollama on wallpapers that have no tags yet.",
        btn: function() { return WallpaperAnalysisService.running ? "Running…" : "Tag" },
        enable: function() { return !WallpaperAnalysisService.running }, run: function() { WallpaperAnalysisService.start() } },
      { t: "action", label: "Re-tag all wallpapers", desc: "Run Ollama on every wallpaper again, including tagged ones.",
        btn: function() { return WallpaperAnalysisService.running ? "Running…" : "Re-tag" },
        enable: function() { return !WallpaperAnalysisService.running }, run: function() { WallpaperAnalysisService.rescanAll() } },
      { t: "action", label: "Consolidate tags now", desc: "Merge existing synonym tags. Needs consolidation on.",
        btn: function() { return "Consolidate" }, run: function() { WallpaperAnalysisService.consolidate() } },
      { t: "action", label: "Delete all tags", desc: "The next analysis pass tags everything again.", danger: true,
        btn: function() { return "Delete…" },
        run: function() {
          confirm.ask("Delete all tags?", "Every Ollama tag is removed. This can't be undone.", "Delete", "delete",
                      function() { WallpaperAnalysisService.regenerate() })
        } },
      { t: "head", label: "Tagging prompt" },
      { t: "custom", c: "prompt" }
    ]}
  ]

  readonly property var _niriSection: { return { id: "niri", label: "Niri", icon: "\u{f05c5}", rows: [
    { t: "toggle", label: "Show wallpaper in overview", desc: "A copy of the wallpaper becomes niri's overview backdrop.",
      cfg: "niriOverviewBackdrop", key: "niri.overviewBackdrop" },
    { t: "toggle", label: "Blur the backdrop", cfg: "niriOverviewBackdropBlurEnabled", key: "niri.overviewBackdropBlurEnabled",
      enable: function() { return Config.niriOverviewBackdrop } },
    { t: "slider", label: "Blur radius", cfg: "niriOverviewBackdropBlur", key: "niri.overviewBackdropBlur", from: 1, to: 200, step: 1,
      enable: function() { return Config.niriOverviewBackdrop && Config.niriOverviewBackdropBlurEnabled } },
    { t: "toggle", label: "Always use the current wallpaper", desc: "Ignore per-card backdrops.",
      cfg: "niriBackdropFollowWallpaper", key: "niri.backdropFollowWallpaper", enable: function() { return Config.niriOverviewBackdrop } },
    { t: "toggle", label: "Auto-theme the backdrop", desc: "Recolour it with a gowall theme.",
      cfg: "niriBackdropAutoTheme", key: "niri.backdropAutoTheme", enable: function() { return Config.niriOverviewBackdrop } },
    { t: "choice", label: "Backdrop theme", wide: true, cfg: "niriBackdropTheme", key: "niri.backdropTheme",
      opts: function() { return st._themes }, enable: function() { return Config.niriOverviewBackdrop && Config.niriBackdropAutoTheme } },
    { t: "slider", label: "Backdrop dimming", cfg: "niriBackdropDim", key: "niri.backdropDim", from: 0, to: 100, step: 1, suffix: "%",
      enable: function() { return Config.niriOverviewBackdrop } },
    { t: "action", label: "Refresh backdrop", desc: "Re-blur the current wallpaper and restart the backdrop renderer.",
      btn: function() { return st._backdropRefreshing ? "Refreshing…" : "Refresh" },
      enable: function() { return Config.niriOverviewBackdrop && !st._backdropRefreshing },
      run: function() {
        st._backdropRefreshing = true
        DaemonClient.call("wall.refresh_overview_backdrop", {}, function() { backdropReset.restart() })
      } },
    { t: "head", label: "Required niri layer-rule" },
    { t: "custom", c: "niriSnippet" }
  ]}}

  property string niriEnv: ""
  Process {
    running: true
    command: ["sh", "-c", "printf %s \"$NIRI_SOCKET\""]
    stdout: StdioCollector { onStreamFinished: st.niriEnv = text }
  }

  readonly property var _visibleSections: {
    var out = []
    for (var i = 0; i < _sections.length; i++) {
      var s = _sections[i]
      if (s.show && !s.show()) continue
      out.push(s)
    }
    if (niriEnv.length > 0) out.push(_niriSection)
    return out
  }
  readonly property var _current: {
    for (var i = 0; i < _visibleSections.length; i++) if (_visibleSections[i].id === section) return _visibleSections[i]
    return _visibleSections[0]
  }

  function _withCurrent(list, cur) {
    var l = list.slice()
    if (cur && l.indexOf(cur) < 0) l.unshift(cur)
    return l
  }
  function _opts(d) { return typeof d.opts === "function" ? d.opts() : (d.opts || []) }
  function _desc(d) { return typeof d.desc === "function" ? d.desc() : (d.desc || "") }

  Timer { id: recomputeReset; interval: 1500; onTriggered: st._recomputing = false }
  Timer { id: backdropReset; interval: 1500; onTriggered: st._backdropRefreshing = false }
  Timer { id: copiedReset; interval: 1500; onTriggered: st._snippetCopied = false }

  // ── left: sections ──
  Column {
    id: nav
    width: 200
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    spacing: 4

    Text {
      text: "Settings"
      font.family: st._font(); font.pixelSize: 18; font.weight: Font.DemiBold
      color: st._fg(1)
      bottomPadding: 14
      leftPadding: 10
    }
    Repeater {
      model: st._visibleSections
      Rectangle {
        id: navItem
        required property var modelData
        readonly property bool on: st._current && st._current.id === modelData.id
        width: nav.width
        height: 38
        radius: 12
        color: !st.colors ? "transparent"
          : on ? st.colors.alpha(st.colors.primary, 0.18)
          : navHover.hovered ? st.colors.alpha(st.colors.surfaceText, 0.06) : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        Row {
          anchors.left: parent.left
          anchors.leftMargin: 12
          anchors.verticalCenter: parent.verticalCenter
          spacing: 12
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            horizontalAlignment: Text.AlignHCenter
            text: navItem.modelData.icon
            font.family: st.colors ? st.colors.iconFont : "Symbols Nerd Font"
            font.pixelSize: 15
            color: navItem.on && st.colors ? st.colors.primary : st._fg(0.7)
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: navItem.modelData.label
            font.family: st._font(); font.pixelSize: 13
            font.weight: navItem.on ? Font.DemiBold : Font.Normal
            color: navItem.on ? st._fg(1) : st._fg(0.75)
          }
        }
        HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: { st.section = navItem.modelData.id; flick.contentY = 0 } }
      }
    }
  }

  Rectangle {
    id: divider
    anchors.left: nav.right
    anchors.leftMargin: 20
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: 1
    color: st._fg(0.08)
  }

  // ── right: rows ──
  Item {
    id: side
    anchors.left: divider.right
    anchors.leftMargin: 28
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: parent.bottom

    Item {
      id: header
      width: parent.width
      height: 40
      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: st._current ? st._current.label : ""
        font.family: st._font(); font.pixelSize: 18; font.weight: Font.DemiBold
        color: st._fg(1)
      }
      MButton {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        colors: st.colors
        icon: "\u{f0156}"
        onClicked: st.closeRequested()
      }
    }

    Rectangle {
      id: notice
      anchors.top: header.bottom
      anchors.topMargin: visible ? 10 : 0
      width: parent.width
      visible: st._notice !== ""
      height: visible ? noticeText.implicitHeight + 20 : 0
      radius: 12
      color: st.colors ? st.colors.alpha(st.colors.tertiary, 0.14) : "#333"
      Text {
        id: noticeText
        anchors.left: parent.left; anchors.right: noticeClose.left
        anchors.margins: 12
        anchors.verticalCenter: parent.verticalCenter
        wrapMode: Text.WordWrap
        text: st._notice
        font.family: st._font(); font.pixelSize: 12
        color: st._fg(0.85)
      }
      MButton {
        id: noticeClose
        anchors.right: parent.right; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 30; height: 30
        colors: st.colors
        icon: "\u{f0156}"
        onClicked: st._notice = ""
      }
    }

    Flickable {
      id: flick
      anchors.top: notice.bottom
      anchors.topMargin: 12
      anchors.bottom: parent.bottom
      width: parent.width
      contentHeight: body.implicitHeight + 24
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      NumberAnimation { id: wheelAnim; target: flick; property: "contentY"; duration: 160; easing.type: Easing.OutCubic }
      property real _target: 0
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(ev) {
          var maxY = Math.max(0, flick.contentHeight - flick.height)
          if (ev.device.type === PointerDevice.TouchPad && ev.pixelDelta.y !== 0) {
            wheelAnim.stop()
            flick.contentY = Math.max(0, Math.min(maxY, flick.contentY - ev.pixelDelta.y * 2.5))
            return
          }
          var from = wheelAnim.running ? flick._target : flick.contentY
          flick._target = Math.max(0, Math.min(maxY, from - ev.angleDelta.y / 120 * 240))
          wheelAnim.stop(); wheelAnim.to = flick._target; wheelAnim.start()
        }
      }

      Column {
        id: body
        width: flick.width - 8
        spacing: 4

        Repeater {
          model: st._current ? st._current.rows : []
          delegate: Item {
            id: rowItem
            required property var modelData
            readonly property var d: modelData
            width: body.width
            visible: d.when ? d.when() : true
            height: visible ? loader.height : 0
            Loader {
              id: loader
              width: parent.width
              sourceComponent: rowItem.d.t === "head" ? headC
                : rowItem.d.t === "note" ? noteC
                : rowItem.d.t === "custom" ? (rowItem.d.c === "postCmds" ? postCmdsC
                    : rowItem.d.c === "integrations" ? integrationsC
                    : rowItem.d.c === "prompt" ? promptC : snippetC)
                : rowC
              property var d: rowItem.d
            }
          }
        }
      }
    }
  }

  // ── row components ──
  Component {
    id: headC
    Item {
      property var d: parent ? parent.d : ({})
      height: 38
      SectionLabel {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        colors: st.colors
        text: parent.d.label
      }
    }
  }
  Component {
    id: noteC
    Text {
      property var d: parent ? parent.d : ({})
      wrapMode: Text.WordWrap
      text: d.label
      font.family: st._font(); font.pixelSize: 11
      lineHeight: 1.15
      color: st._fg(0.5)
      bottomPadding: 6
    }
  }
  Component {
    id: rowC
    MRow {
      id: r
      property var d: parent ? parent.d : ({})
      colors: st.colors
      label: d.label
      description: st._desc(d)
      wide: !!d.wide
      enabled: d.enable ? d.enable() : true

      Loader {
        width: r.wide ? r.width : implicitWidth
        sourceComponent: r.d.t === "toggle" ? toggleC
          : r.d.t === "slider" ? sliderC
          : r.d.t === "number" ? numberC
          : r.d.t === "text" ? textC
          : r.d.t === "choice" ? choiceC
          : r.d.t === "action" ? actionC : null
        property var d: r.d
      }
    }
  }
  Component {
    id: toggleC
    MToggle {
      property var d: parent ? parent.d : ({})
      colors: st.colors
      checked: !!st._val(d)
      onToggled: function(v) {
        if (d.guard) st._randomGuard(d)(v)
        else st._put(d, v)
        if (d.after) d.after(v)
      }
    }
  }
  Component {
    id: sliderC
    MSlider {
      property var d: parent ? parent.d : ({})
      width: 300
      colors: st.colors
      from: d.from; to: d.to; stepSize: d.step || 1; decimals: d.dec || 0
      suffix: d.suffix || ""
      valueWidth: d.valueWidth || 52
      value: Number(st._val(d)) || 0
      onCommitted: function(v) { st._put(d, v); if (d.after) d.after(v) }
    }
  }
  Component {
    id: numberC
    MNumber {
      property var d: parent ? parent.d : ({})
      colors: st.colors
      min: d.min; max: d.max; step: d.step || 1; suffix: d.suffix || ""
      value: Number(st._val(d)) || 0
      onCommitted: function(v) { st._put(d, Math.round(v)); if (d.after) d.after(v) }
    }
  }
  Component {
    id: textC
    MField {
      property var d: parent ? parent.d : ({})
      width: d.wide ? undefined : 300
      colors: st.colors
      text: st._val(d) || ""
      placeholder: d.placeholder || ""
      secret: !!d.secret
      mono: !!d.mono
      onCommitted: function(t) { st._put(d, t.trim()); if (d.after) d.after(t.trim()) }
    }
  }
  Component {
    id: choiceC
    MChoice {
      id: mc
      property var d: parent ? parent.d : ({})
      width: d.wide ? undefined : Math.min(measure.implicitWidth, 460)
      colors: st.colors
      model: st._opts(d)
      value: st._val(d)
      onChosen: function(v) { st._put(d, v); if (d.after) d.after(v) }
      // A Flow has no natural width; lay the same chips out in a hidden Row to get one.
      Row {
        id: measure
        visible: false
        spacing: mc.spacing
        Repeater {
          model: mc.d.wide ? [] : mc.model
          Chip {
            required property var modelData
            colors: st.colors
            text: (typeof modelData === "object" && modelData !== null) ? (modelData.label ?? String(modelData.value)) : String(modelData)
          }
        }
      }
    }
  }
  Component {
    id: actionC
    MButton {
      property var d: parent ? parent.d : ({})
      colors: st.colors
      danger: !!d.danger
      text: d.btn ? d.btn() : "Run"
      onClicked: d.run()
    }
  }

  // post-processing commands: [{ command, type: all|static|video|we }]
  Component {
    id: postCmdsC
    Column {
      property var d: parent ? parent.d : ({})
      spacing: 10
      readonly property var cmds: (Config.postProcessing || []).map(function(e) {
        return typeof e === "string" ? { command: e, type: "all" } : { command: e.command || "", type: e.type || "all" }
      })
      function _write(list) { st._save("postProcessing", list) }
      Repeater {
        model: parent.cmds
        Row {
          id: cmdRow
          required property var modelData
          required property int index
          readonly property var all: parent.cmds
          width: parent.width
          spacing: 8
          MChoice {
            anchors.verticalCenter: parent.verticalCenter
            colors: st.colors
            model: [{ value: "all", label: "All" }, { value: "static", label: "Image" },
                    { value: "video", label: "Video" }, { value: "we", label: "WE" }]
            value: cmdRow.modelData.type
            onChosen: function(v) {
              var l = cmdRow.all.slice(); l[cmdRow.index] = { command: l[cmdRow.index].command, type: v }
              cmdRow.parent._write(l)
            }
          }
          MField {
            anchors.verticalCenter: parent.verticalCenter
            width: cmdRow.width - x - delBtn.width - 8
            colors: st.colors
            mono: true
            text: cmdRow.modelData.command
            placeholder: "notify-send \"Wallpaper\" %name%"
            onCommitted: function(t) {
              var l = cmdRow.all.slice(); l[cmdRow.index] = { command: t, type: l[cmdRow.index].type }
              cmdRow.parent._write(l)
            }
          }
          MButton {
            id: delBtn
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            colors: st.colors
            danger: true
            icon: "\u{f01b4}"
            onClicked: { var l = cmdRow.all.slice(); l.splice(cmdRow.index, 1); cmdRow.parent._write(l) }
          }
        }
      }
      MButton {
        colors: st.colors
        icon: "\u{f0415}"
        text: "Add command"
        onClicked: { var l = parent.cmds.slice(); l.push({ command: "", type: "all" }); parent._write(l) }
      }
    }
  }

  // matugen integrations: [{ name, template, output, reload? }]
  Component {
    id: integrationsC
    Column {
      id: ic
      property var d: parent ? parent.d : ({})
      spacing: 12
      function _clone() { return Config.integrations.map(function(e) { return JSON.parse(JSON.stringify(e)) }) }
      Repeater {
        model: Config.integrations
        Rectangle {
          id: card
          required property var modelData
          required property int index
          width: ic.width
          height: fields.implicitHeight + 24
          radius: 14
          color: st._fg(0.04)
          border.width: 1
          border.color: st._fg(0.08)
          function _set(field, v) {
            var a = ic._clone()
            if (field === "reload" && !v) delete a[card.index].reload
            else a[card.index][field] = v
            st._save("integrations", a)
          }
          Column {
            id: fields
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 12
            spacing: 8
            Row {
              width: parent.width
              spacing: 8
              MField {
                width: parent.width - 42
                colors: st.colors
                text: card.modelData.name || ""
                placeholder: "Name"
                onCommitted: function(t) { card._set("name", t) }
              }
              MButton {
                width: 34
                colors: st.colors
                danger: true
                icon: "\u{f01b4}"
                onClicked: { var a = ic._clone(); a.splice(card.index, 1); st._save("integrations", a) }
              }
            }
            Repeater {
              model: [{ f: "template", p: "Template path" }, { f: "output", p: "Output path" }, { f: "reload", p: "Reload command (optional)" }]
              MField {
                required property var modelData
                width: fields.width
                colors: st.colors
                mono: true
                text: card.modelData[modelData.f] || ""
                placeholder: modelData.p
                onCommitted: function(t) { card._set(modelData.f, t) }
              }
            }
          }
        }
      }
      MButton {
        colors: st.colors
        icon: "\u{f0415}"
        text: "Add integration"
        onClicked: { var a = ic._clone(); a.push({ name: "", template: "", output: "" }); st._save("integrations", a) }
      }
    }
  }

  // Ollama prompt override
  Component {
    id: promptC
    Column {
      property var d: parent ? parent.d : ({})
      spacing: 10
      Rectangle {
        width: parent.width
        height: 220
        radius: 12
        color: st._fg(promptEdit.activeFocus ? 0.09 : 0.05)
        border.width: 1
        border.color: promptEdit.activeFocus && st.colors ? st.colors.alpha(st.colors.primary, 0.7) : st._fg(0.12)
        Flickable {
          id: pf
          anchors.fill: parent
          anchors.margins: 12
          contentHeight: promptEdit.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          TextEdit {
            id: promptEdit
            width: pf.width
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            text: Config.ollamaPrompt || ""
            font.family: "monospace"; font.pixelSize: 12
            color: st._fg(0.9)
            onTextChanged: if (activeFocus) promptSave.restart()
          }
          Text {
            visible: promptEdit.text.length === 0 && !promptEdit.activeFocus
            text: "Empty: the daemon's built-in prompt is used."
            font.family: st._font(); font.pixelSize: 12
            color: st._fg(0.4)
          }
        }
        Timer { id: promptSave; interval: 600; onTriggered: st._save("ollama.prompt", promptEdit.text) }
      }
      Row {
        spacing: 8
        MButton {
          colors: st.colors
          text: "Load default"
          onClicked: DaemonClient.call("analysis.default_prompt", {}, function(result, err) {
            if (!err && result && typeof result.prompt === "string") promptEdit.text = result.prompt
          })
        }
        MButton {
          colors: st.colors
          text: "Reset to built-in"
          onClicked: { promptEdit.text = ""; st._save("ollama.prompt", "") }
        }
      }
    }
  }

  // niri layer-rule snippet
  Component {
    id: snippetC
    Column {
      property var d: parent ? parent.d : ({})
      spacing: 10
      Rectangle {
        width: parent.width
        height: snip.implicitHeight + 24
        radius: 12
        color: st._fg(0.05)
        TextEdit {
          id: snip
          anchors.fill: parent
          anchors.margins: 12
          readOnly: true
          selectByMouse: true
          text: "layer-rule {\n    match namespace=\"^skwd-paper-backdrop$\"\n    place-within-backdrop true\n}"
          font.family: "monospace"; font.pixelSize: 12
          color: st._fg(0.9)
        }
      }
      MButton {
        colors: st.colors
        text: st._snippetCopied ? "Copied" : "Copy"
        onClicked: { snip.selectAll(); snip.copy(); snip.deselect(); st._snippetCopied = true; copiedReset.restart() }
      }
    }
  }

  // ── confirm dialog ──
  Rectangle {
    id: confirm
    anchors.fill: parent
    anchors.margins: -24
    radius: st.colors ? st.colors.radiusPanel : 18
    color: Qt.rgba(0, 0, 0, 0.5)
    visible: false
    z: 20
    property string title: ""
    property string message: ""
    property string okText: "OK"
    property string typeWord: ""
    property var onOk: null
    function ask(t, m, ok, word, fn) {
      title = t; message = m; okText = ok; typeWord = word; onOk = fn
      typed.text = ""
      visible = true
      if (word) typed.input.forceActiveFocus()
    }
    readonly property bool ready: typeWord === "" || typed.input.text.trim().toLowerCase() === typeWord

    MouseArea { anchors.fill: parent; onClicked: confirm.visible = false; onWheel: function(w) { w.accepted = true } }
    Rectangle {
      anchors.centerIn: parent
      width: 440
      height: cc.implicitHeight + 48
      radius: 18
      color: st.colors ? st.colors.surfaceContainerHigh : "#2a2a2b"
      border.width: 1
      border.color: st._fg(0.1)
      MouseArea { anchors.fill: parent }
      Column {
        id: cc
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 24
        spacing: 12
        Text {
          text: confirm.title
          font.family: st._font(); font.pixelSize: 16; font.weight: Font.DemiBold
          color: st._fg(1)
        }
        Text {
          width: parent.width
          wrapMode: Text.WordWrap
          text: confirm.message + (confirm.typeWord ? "\n\nType \"" + confirm.typeWord + "\" to confirm." : "")
          font.family: st._font(); font.pixelSize: 12
          lineHeight: 1.2
          color: st._fg(0.7)
        }
        MField {
          id: typed
          visible: confirm.typeWord !== ""
          width: parent.width
          colors: st.colors
          placeholder: confirm.typeWord
          onCommitted: if (confirm.ready) okBtn.clicked()
        }
        Item { width: 1; height: 4 }
        Row {
          anchors.right: parent.right
          spacing: 8
          MButton { colors: st.colors; text: "Cancel"; onClicked: confirm.visible = false }
          MButton {
            id: okBtn
            colors: st.colors
            primary: true
            danger: confirm.typeWord !== ""
            enabled: confirm.ready
            text: confirm.okText
            onClicked: { confirm.visible = false; if (confirm.onOk) confirm.onOk() }
          }
        }
      }
    }
  }
}
