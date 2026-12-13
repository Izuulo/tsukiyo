"""wallfx's Caelestia target: the outline plays over Caelestia, which is switched by its own IPC;
awww is never touched, skwd-daemon only plays videos. Everything outside wallfx is stubbed."""
import importlib.machinery
import importlib.util
import json
import os
import subprocess
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
WALLFX = os.path.join(HERE, "..", "wallfx", "wallfx")


def load():
    loader = importlib.machinery.SourceFileLoader("wallfx_mod", WALLFX)
    spec = importlib.util.spec_from_loader("wallfx_mod", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    # Never pause the real desktop's video player / Engine scene, nor resume anything from its real pid file.
    mod._real_freeze_players = mod._freeze_players
    mod._freeze_players = lambda: False
    mod.FROZEN = os.path.join(tempfile.mkdtemp(), "wallfx-frozen")
    return mod


class CaelestiaTarget(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.new = os.path.join(self.tmp.name, "new.png")
        self.old = os.path.join(self.tmp.name, "old.jpg")
        for p in (self.new, self.old):
            open(p, "wb").close()
        self.fx = fx = load()
        self.calls = []
        self.play_ok = True
        self.choice = ("perfil", "/m.png", "/l.png")
        fx.STATE = os.path.join(self.tmp.name, "state")
        fx.CROPS_FILE = os.path.join(self.tmp.name, "crops.json")      # never the real one
        fx._monitors = lambda: [{"name": "DP-3", "width": 2560, "height": 1440, "transform": 0, "scale": 1},
                                {"name": "DP-1", "width": 2560, "height": 1440, "transform": 3, "scale": 1}]
        fx.choose = lambda img, wait=True: self.choice
        fx.colors = lambda img: ("#ff0000", "#ffffff")

        def ipc(*args):
            self.calls.append(("ipc",) + args)
            return type("R", (), {"returncode": 0, "stdout": self.old + "\n"})()
        fx.caelestia_ipc = ipc

        def play(args):
            self.calls.append(("play", args))
            return self.play_ok
        fx._play = play
        fx.daemon_apply = lambda *a, **k: self.calls.append(("daemon",) + a) or True
        fx.daemon_apply_we = lambda we, screens, extra=None: self.calls.append(("daemon-we", we, screens, extra)) or True
        fx.awww_current = lambda: self.calls.append(("awww",)) or {}
        fx._ensure_awww = lambda: self.calls.append(("awww",)) or True
        fx._clear_covers = lambda *a, **k: self.calls.append(("covers",))
        os.environ["WALLFX_TARGET"] = "caelestia"
        os.environ["WALLFX_HIDE_WINDOWS"] = "0"      # the real desktop's windows are never touched by a test

    def tearDown(self):
        os.environ.pop("WALLFX_TARGET", None)
        os.environ.pop("WALLFX_HIDE_WINDOWS", None)
        self.tmp.cleanup()

    def kinds(self):
        return [c[0] for c in self.calls]

    def played(self):
        """The arguments of the last play call."""
        return [c for c in self.calls if c[0] == "play"][-1][1]

    def test_target_from_env(self):
        self.assertEqual(self.fx.target(), "caelestia")
        os.environ["WALLFX_TARGET"] = "skwd"
        self.assertEqual(self.fx.target(), "skwd")

    def test_picture_plays_over_caelestia(self):
        self.assertEqual(self.fx.apply(self.new, [], {}), 0)
        self.assertEqual(self.kinds(), ["ipc", "play"])         # get, then play; no set, awww or daemon
        args = self.calls[1][1]
        self.assertEqual(args[0], os.path.realpath(self.new))
        self.assertEqual(json.loads(args[6]), {"DP-3": self.old, "DP-1": self.old})
        self.assertEqual(args[7], "")                           # every screen
        self.assertEqual(json.loads(args[8]), {"_target": "caelestia"})

    def test_no_maps_is_a_plain_set(self):
        self.choice = None
        self.assertEqual(self.fx.apply(self.new, [], {}), 0)
        self.assertEqual(self.calls[-1], ("ipc", "set", os.path.realpath(self.new)))
        self.assertNotIn("daemon", self.kinds())
        self.assertNotIn("awww", self.kinds())

    def test_fx_instance_down_is_a_plain_set(self):
        self.play_ok = False
        self.fx.apply(self.new, [], {})
        self.assertEqual(self.calls[-1], ("ipc", "set", os.path.realpath(self.new)))
        with open(self.fx.STATE) as f:
            self.assertEqual(f.read(), "skip")

    def video(self, framed=True):
        vid = os.path.join(self.tmp.name, "v.mp4")
        still = os.path.join(self.tmp.name, "v-frame.png")
        open(vid, "wb").close()
        open(still, "wb").close()
        self.fx.frame = lambda v: still if framed else None
        return os.path.realpath(vid), still

    def test_video_plays_on_its_first_frame(self):
        vid, still = self.video()
        self.assertEqual(self.fx.apply(vid, [], {}), 0)
        self.assertEqual(self.kinds(), ["ipc", "play"])         # nothing changes until the layer covers it
        args = self.calls[1][1]
        self.assertEqual(args[0], still)
        self.assertEqual(json.loads(args[8]), {"_target": "caelestia", "_video": vid})

    def test_video_swap_frame_then_video_on(self):
        # what the fx instance runs under its cover: `caelestia-set --extra EXTRA FRAME`
        vid, still = self.video()
        self.assertTrue(self.fx.caelestia_set(still, {"_target": "caelestia", "_video": vid}))
        self.assertEqual(self.kinds(), ["covers", "ipc", "daemon"])
        self.assertEqual(self.calls[1][:3], ("ipc", "videoOn", still))
        self.assertEqual(json.loads(self.calls[1][3]), {"type": "video", "path": vid})   # what to bring back on start
        self.assertEqual(self.calls[2][1:3], (vid, []))         # skwd-daemon plays the video itself, every screen
        self.assertEqual(self.calls[2][3], {})                  # no _target / _video leak into wall.apply

    def test_video_without_frame_is_a_plain_video_change(self):
        vid, _ = self.video(framed=False)
        self.assertEqual(self.fx.apply(vid, [], {}), 0)
        self.assertEqual(self.kinds(), ["covers", "ipc", "daemon"])
        self.assertEqual(self.calls[1][:3], ("ipc", "videoOn", ""))

    def scene(self, preview="preview.jpg"):
        d = os.path.join(self.tmp.name, "431960", "123")
        os.makedirs(d)
        if preview:
            open(os.path.join(d, preview), "wb").close()
        self.fx._we_preview = lambda we: os.path.join(d, preview) if preview and we == "123" else None
        return os.path.join(d, preview) if preview else None

    def test_scene_plays_on_its_preview(self):
        still = self.scene()
        self.assertEqual(self.fx.apply("", [], {"_we": "123"}), 0)
        self.assertEqual(self.kinds(), ["ipc", "play"])
        args = self.calls[1][1]
        self.assertEqual(args[0], still)
        self.assertEqual(json.loads(args[8]), {"_target": "caelestia", "_we": "123"})

    def test_scene_gif_preview_uses_its_first_frame(self):
        self.scene("preview.gif")
        gif_frame = os.path.join(self.tmp.name, "gif-frame.png")
        open(gif_frame, "wb").close()
        self.fx.frame = lambda v: gif_frame if v.endswith(".gif") else None
        self.fx.apply("", [], {"_we": "123"})
        self.assertEqual(self.calls[1][1][0], gif_frame)

    def test_scene_swap_preview_then_engine(self):
        still = self.scene()
        self.assertTrue(self.fx.caelestia_set(still, {"_target": "caelestia", "_we": "123"}))
        self.assertEqual(self.kinds(), ["covers", "ipc", "daemon-we"])
        self.assertEqual(self.calls[1][:3], ("ipc", "videoOn", still))
        self.assertEqual(json.loads(self.calls[1][3]), {"type": "we", "we_id": "123"})
        self.assertEqual(self.calls[2][:3], ("daemon-we", "123", ["DP-3", "DP-1"]))   # every screen

    def test_scene_without_preview_falls_back_to_the_given_still(self):
        self.scene(preview=None)
        thumb = os.path.join(self.tmp.name, "thumb.webp")
        open(thumb, "wb").close()
        self.assertEqual(self.fx.apply(thumb, [], {"_we": "123"}), 0)
        self.assertEqual(self.calls[1][1][0], os.path.realpath(thumb))

    def test_scene_with_nothing_to_show_is_a_plain_scene_change(self):
        self.scene(preview=None)
        self.assertEqual(self.fx.apply("", [], {"_we": "123"}), 0)
        self.assertEqual(self.kinds(), ["covers", "ipc", "daemon-we"])
        self.assertEqual(self.calls[1][:3], ("ipc", "videoOn", ""))

    def test_picture_set_is_only_the_ipc(self):
        self.assertTrue(self.fx.caelestia_set(self.new, {"_target": "caelestia"}))
        self.assertEqual(self.calls, [("ipc", "set", self.new)])

    def test_picture_gets_a_window_per_screen(self):
        self.fx._subject_crops = lambda img, field: {"DP-3": [0, 0, 1, 1], "DP-1": [0.5, 0, 0.3, 1]}
        self.fx.apply(self.new, [], {})
        extra = json.loads(self.played()[8])
        self.assertEqual(extra["_crops"]["DP-1"], [0.5, 0, 0.3, 1])
        path, rects = self.fx._read_crops()                       # and Caelestia is told, before the transition ends
        self.assertEqual((path, rects["DP-1"]), (os.path.realpath(self.new), [0.5, 0, 0.3, 1]))

    def test_old_picture_keeps_the_window_it_is_drawn_with(self):
        self.fx._write_crops(os.path.realpath(self.old), {"DP-1": [0.2, 0, 0.3, 1]})
        self.fx.apply(self.new, [], {})
        extra = json.loads(self.played()[8])
        self.assertEqual(extra["_oldCrops"], {"DP-1": [0.2, 0, 0.3, 1]})
        self.assertNotIn("_crops", extra)                          # the stub's maps hold no subject: centred, as before

    def test_other_old_picture_is_centred(self):
        self.fx._write_crops("/somewhere/else.png", {"DP-1": [0.2, 0, 0.3, 1]})
        self.fx.apply(self.new, [], {})
        self.assertNotIn("_oldCrops", json.loads(self.played()[8]))

    def test_scene_and_video_stay_centred(self):
        self.fx._subject_crops = lambda img, field: {"DP-1": [0.5, 0, 0.3, 1]}
        self.fx._scene_still = lambda we, fallback: self.new
        self.fx.apply(self.new, [], {"_we": "123"})
        self.assertNotIn("_crops", json.loads(self.played()[8]))
        self.assertEqual(self.fx._read_crops()[1], {})

    def test_failed_play_forgets_the_window(self):
        self.fx._subject_crops = lambda img, field: {"DP-1": [0.5, 0, 0.3, 1]}
        self.play_ok = False
        self.fx.apply(self.new, [], {})
        self.assertEqual(self.fx._read_crops()[1], {})

    def test_scene_keeps_per_screen_audio(self):
        self.scene(preview=None)
        self.fx.apply("", [], {"_we": "123", "outputs_audio": {"DP-1": False}, "neighbors": ["/x"]})
        we = [c for c in self.calls if c[0] == "daemon-we"][-1]
        self.assertEqual(self.fx._audio(we[3]), {"outputs_audio": {"DP-1": False}})

    def test_skwd_target_scene_goes_straight_to_the_daemon(self):
        # the picker sends scenes through wallfx too; without Caelestia there is no transition for one
        os.environ["WALLFX_TARGET"] = "skwd"
        self.assertEqual(self.fx.apply("", [], {"_we": "123", "screens": ["DP-1"]}), 0)
        self.assertEqual(self.kinds(), ["covers", "daemon-we"])
        self.assertEqual(self.calls[-1][1:3], ("123", ["DP-1"]))
        with open(self.fx.STATE) as f:
            self.assertEqual(f.read(), "skip")              # the picker stops waiting at once

    def test_skwd_target_unchanged(self):
        os.environ["WALLFX_TARGET"] = "skwd"
        self.fx.apply(self.new, [], {})
        self.assertNotIn("ipc", self.kinds())


def field_map(path, box, size=(64, 36)):
    """A tiny outline map whose subject is the rectangle BOX (x0, y0, x1, y1 in 0..1): blue < 128 inside, as perfil() writes it."""
    from PIL import Image
    w, h = size
    img = Image.new("RGB", size, (0, 0, 255))
    for y in range(h):
        for x in range(w):
            if box[0] * w <= x < box[2] * w and box[1] * h <= y < box[3] * h:
                img.putpixel((x, y), (0, 0, 0))
    img.save(path)


class SubjectCrops(unittest.TestCase):
    """Each screen's window on the picture, placed on the subject (the transition and Caelestia draw the same rect)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.fx = load()
        self.fx.CROPS_FILE = os.path.join(self.tmp.name, "crops.json")
        self.fx._monitors = lambda: [
            {"name": "DP-3", "width": 2560, "height": 1440, "transform": 0, "scale": 1},
            {"name": "DP-1", "width": 2560, "height": 1440, "transform": 3, "scale": 1}]

    def tearDown(self):
        self.tmp.cleanup()

    def test_screen_sizes_apply_rotation_and_scale(self):
        self.fx._monitors = lambda: [{"name": "A", "width": 2560, "height": 1440, "transform": 3, "scale": 1},
                                     {"name": "B", "width": 3840, "height": 2160, "transform": 0, "scale": 1.5}]
        self.assertEqual(self.fx._screen_sizes(), {"A": (1440, 2560), "B": (2560, 1440)})

    def test_box_from_the_map(self):
        f = os.path.join(self.tmp.name, "f.png")
        field_map(f, (0.5, 0.25, 0.75, 0.75))
        x0, y0, x1, y1, cx, cy = self.fx._subject_box(f)
        self.assertAlmostEqual(x0, 0.5, delta=0.03)
        self.assertAlmostEqual(x1, 0.75, delta=0.03)
        self.assertAlmostEqual(cx, 0.625, delta=0.03)
        self.assertAlmostEqual(cy, 0.5, delta=0.03)

    def test_no_subject_in_the_map(self):
        f = os.path.join(self.tmp.name, "f.png")
        field_map(f, (0, 0, 0, 0))
        self.assertIsNone(self.fx._subject_box(f))

    def test_landscape_screen_on_a_matching_picture_shows_all_of_it(self):
        self.assertEqual(self.fx._crop_rect(2560, 1440, 2560, 1440, (0.4, 0.2, 0.6, 0.8, 0.5, 0.5)), [0.0, 0.0, 1.0, 1.0])

    def test_portrait_window_follows_a_subject_on_the_right(self):
        x, y, w, h = self.fx._crop_rect(2560, 1440, 1440, 2560, (0.55, 0.1, 0.85, 0.95, 0.7, 0.5))
        self.assertAlmostEqual(w, 0.3164, places=3)             # 1440 of the 4551 px the picture is drawn at
        self.assertEqual((y, h), (0.0, 1.0))
        self.assertAlmostEqual(x + w / 2, 0.70, delta=0.002)    # centred on the box

    def test_window_stays_inside_the_picture(self):
        right = self.fx._crop_rect(2560, 1440, 1440, 2560, (0.9, 0.1, 1.0, 0.9, 0.96, 0.5))
        left = self.fx._crop_rect(2560, 1440, 1440, 2560, (0.0, 0.1, 0.1, 0.9, 0.04, 0.5))
        self.assertAlmostEqual(right[0] + right[2], 1.0, places=3)
        self.assertEqual(left[0], 0.0)

    def test_a_subject_wider_than_the_window_gets_its_mass(self):
        x, _, w, _ = self.fx._crop_rect(2560, 1440, 1440, 2560, (0.05, 0.1, 0.95, 0.9, 0.3, 0.5))
        self.assertAlmostEqual(x + w / 2, 0.3, delta=0.002)

    def test_taller_screen_slides_vertically_on_a_tall_picture(self):
        x, y, w, h = self.fx._crop_rect(1440, 2560, 2560, 1440, (0.1, 0.62, 0.9, 0.9, 0.5, 0.7))
        self.assertEqual((x, w), (0.0, 1.0))
        self.assertAlmostEqual(y + h / 2, 0.76, delta=0.002)    # the box fits: centred on it, not on the mass

    def test_rect_is_on_whole_pixels_of_the_picture_as_drawn(self):
        x, _, w, _ = self.fx._crop_rect(2560, 1440, 1440, 2560, (0.31, 0.1, 0.52, 0.9, 0.4, 0.5))
        self.assertAlmostEqual(x * 4551, round(x * 4551), places=6)

    def test_crops_for_every_screen(self):
        from PIL import Image
        img, f = os.path.join(self.tmp.name, "i.png"), os.path.join(self.tmp.name, "f.png")
        Image.new("RGB", (256, 144)).save(img)
        field_map(f, (0.6, 0.1, 0.9, 0.95))
        crops = self.fx._subject_crops(img, f)
        self.assertEqual(sorted(crops), ["DP-1", "DP-3"])
        self.assertEqual(crops["DP-3"], [0.0, 0.0, 1.0, 1.0])
        self.assertGreater(crops["DP-1"][0], 0.4)

    def test_crops_fall_back_to_none(self):
        self.assertIsNone(self.fx._subject_crops("/missing.png", "/missing-map.png"))

    def test_crops_file_round_trip(self):
        self.fx._write_crops("/p.png", {"DP-1": [0.5, 0.0, 0.3, 1.0], "DP-9": [0, 0, 1, 1]})
        path, rects = self.fx._read_crops()
        self.assertEqual(path, "/p.png")
        self.assertEqual(rects, {"DP-1": [0.5, 0.0, 0.3, 1.0]})      # a screen that is not there is left out
        with open(self.fx.CROPS_FILE) as f:
            self.assertEqual(json.load(f)["screens"]["DP-1"]["size"], [1440, 2560])
        self.fx._write_crops("/q.png", None)
        self.assertEqual(self.fx._read_crops(), ("/q.png", {}))

    def test_no_crops_file(self):
        self.assertEqual(self.fx._read_crops(), ("", {}))


class WindowsAway(unittest.TestCase):
    """The windows slide away before the transition and come back after it (Hyprland and the fx instance are stubbed)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.fx = fx = load()
        fx.CACHE = self.tmp.name
        fx.HIDDEN = os.path.join(self.tmp.name, "hidden-windows")
        fx.STATE = os.path.join(self.tmp.name, "state")
        self.lua = []
        self.reply = "DP-3=2=91 DP-1=1=92"
        fx._hypr_lua = lambda code: self.lua.append(code) or self.reply
        fx._slide_lua = lambda: ("BEFORE ", "AFTER ")
        fx._windows_showing = lambda outputs: True
        os.environ.pop("WALLFX_HIDE_WINDOWS", None)
        self._clock = (time.sleep, time.monotonic)         # some tests fake the clock: `time` is shared with everything

    def tearDown(self):
        time.sleep, time.monotonic = self._clock
        os.environ.pop("WALLFX_HIDE_WINDOWS", None)
        self.tmp.cleanup()

    def test_hide_slides_every_monitor_to_an_empty_workspace(self):
        self.assertEqual(self.fx._windows_hide(), "DP-3=2=91 DP-1=1=92")
        lua = self.lua[0]
        self.assertTrue(lua.startswith("BEFORE ") and "AFTER " in lua)      # borrows the slide, then gives it back
        self.assertIn("set_workspace(id)", lua)
        with open(self.fx.HIDDEN) as f:
            self.assertEqual(f.read(), "DP-3=2=91 DP-1=1=92")                # kept, so a crash can be undone by hand

    def test_nothing_showing_hides_nothing(self):
        self.fx._windows_showing = lambda outputs: False
        self.assertEqual(self.fx._windows_hide(), "")
        self.assertEqual(self.lua, [])

    def test_off_switch(self):
        os.environ["WALLFX_HIDE_WINDOWS"] = "0"
        self.assertIsNone(self.fx._windows_hide())
        self.assertEqual(self.lua, [])

    def test_hyprland_failure_is_not_fatal(self):
        self.fx._hypr_lua = lambda code: None
        self.assertIsNone(self.fx._windows_hide())
        self.assertFalse(os.path.exists(self.fx.HIDDEN))

    def test_garbage_in_the_reply_is_dropped(self):
        self.reply = 'DP-3=2=91 x";os.exit()=1=2 junk'
        self.assertEqual(self.fx._windows_hide(), "DP-3=2=91")

    def test_show_puts_each_monitor_back_the_focused_one_last(self):
        self.fx._windows_show("DP-3=2=91 DP-1=1=92")
        lua = self.lua[0]
        self.assertLess(lua.index('"DP-1"'), lua.index('"DP-3"'))
        self.assertIn("id == 91 then m:set_workspace(2)", lua)               # only if it is still on the empty one
        self.assertIn("id == 92 then m:set_workspace(1)", lua)

    def test_show_forgets_the_spec(self):
        self.fx._windows_hide()
        self.fx._windows_show()                                              # no argument: from the kept file
        self.assertFalse(os.path.exists(self.fx.HIDDEN))
        self.assertIn("set_workspace(2)", self.lua[-1])
        self.lua.clear()
        self.fx._windows_show()                                              # again: nothing to do
        self.assertEqual(self.lua, [])

    def test_watcher_waits_for_the_transition_to_end(self):
        seq = iter(["preparing", "loading", "run", "run", "fadeout"])
        self.fx._read_state = lambda: next(seq)
        self.fx.time.sleep = lambda s: None
        self.fx._windows_watch("DP-3=2=91", str(os.getpid()))
        self.assertIn("set_workspace(2)", self.lua[0])
        self.assertEqual(list(seq), [])                                      # it read right up to the end phase

    def test_watcher_ignores_an_idle_that_is_left_over(self):
        states = ["idle", "preparing", "idle", "loading", "run", "idle"]
        seq = iter(states)
        self.fx._read_state = lambda: next(seq)
        self.fx.time.sleep = lambda s: None
        self.fx._windows_watch("DP-3=2=91", str(os.getpid()))
        self.assertEqual(list(seq), [])                                      # not before a transition had begun

    def test_watcher_restores_on_a_plain_change(self):
        self.fx._read_state = lambda: "skip"
        self.fx._windows_watch("DP-3=2=91", str(os.getpid()))
        self.assertEqual(len(self.lua), 1)

    def test_watcher_restores_when_apply_died_without_a_transition(self):
        dead = subprocess.Popen(["true"])
        dead.wait()
        clock = iter(x * 0.5 for x in range(1000))
        self.fx.time.monotonic = lambda: next(clock)
        self.fx.time.sleep = lambda s: None
        self.fx._read_state = lambda: "preparing"
        self.fx._windows_watch("DP-3=2=91", str(dead.pid))
        self.assertEqual(len(self.lua), 1)

    def test_apply_hides_before_it_plays_and_waits_for_the_slide(self):
        calls = []
        fx = self.fx
        new = os.path.join(self.tmp.name, "new.png")
        open(new, "wb").close()
        fx._windows_away = lambda: calls.append("hide") or 100.0
        fx._wait_slide = lambda at: calls.append(("wait", at))
        fx._play = lambda args: calls.append("play") or True
        fx.choose = lambda img, wait=True: ("perfil", "/m.png", "/l.png")
        fx.colors = lambda img: ("#ff0000", "#ffffff")
        fx.caelestia_ipc = lambda *a: type("R", (), {"returncode": 0, "stdout": ""})()
        fx._monitors = lambda: [{"name": "DP-3"}]
        fx._write_crops = lambda *a: None
        fx._read_crops = lambda: ("", {})
        fx._caelestia_apply(new, [], {})
        self.assertEqual(calls, ["hide", ("wait", 100.0), "play"])


class LiveWallpaperStart(unittest.TestCase):
    """The "jump": a playing video / Engine scene must not snap to its first frame or still when a change starts."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.new = os.path.join(self.tmp.name, "new.png")
        open(self.new, "wb").close()
        self.old = os.path.join(self.tmp.name, "old-first-frame.png")    # what Caelestia holds: the first frame
        open(self.old, "wb").close()
        self.fx = fx = load()
        self.calls = []
        fx.STATE = os.path.join(self.tmp.name, "state")
        fx.CROPS_FILE = os.path.join(self.tmp.name, "crops.json")
        fx._monitors = lambda: [{"name": "DP-3", "width": 2560, "height": 1440, "transform": 0, "scale": 1}]
        fx.choose = lambda img, wait=True: ("perfil", "/m.png", "/l.png")
        fx.colors = lambda img: ("#ff0000", "#ffffff")
        fx.caelestia_ipc = lambda *a: type("R", (), {"returncode": 0, "stdout": self.old + "\n"})()
        fx._windows_away = lambda: None
        fx._wait_slide = lambda at: self.calls.append("slid")
        fx._read_crops = lambda: (self.old, {"DP-3": [0.1, 0, 0.5, 1]})
        fx._write_crops = lambda *a: None
        fx._freeze_players = lambda: self.calls.append("freeze") or True
        fx._thaw_players = lambda: self.calls.append("thaw")
        fx._shoot_now = lambda names: self.calls.append("shoot") or {n: f"/shot-{n}.png" for n in names}
        self.play_ok = True
        fx._play = lambda args: self.calls.append(("play", args)) or self.play_ok
        fx.caelestia_set = lambda *a, **k: self.calls.append("set") or True

    def tearDown(self):
        self.tmp.cleanup()

    def played(self):
        return [c for c in self.calls if isinstance(c, tuple)][-1][1]

    def test_starts_from_a_screenshot_taken_after_the_slide_and_frozen(self):
        self.fx._caelestia_apply(self.new, [], {})
        self.assertEqual(self.calls[:3], ["slid", "freeze", "shoot"])
        self.assertEqual(json.loads(self.played()[6]), {"DP-3": "/shot-DP-3.png"})
        self.assertNotIn("_oldCrops", json.loads(self.played()[8]))   # the shot is exact screen pixels
        self.assertNotIn("thaw", self.calls)                           # stays paused until caelestia-set

    def test_nothing_playing_keeps_caelestia_picture(self):
        self.fx._freeze_players = lambda: False
        self.fx._caelestia_apply(self.new, [], {})
        self.assertNotIn("shoot", self.calls)
        self.assertEqual(json.loads(self.played()[6]), {"DP-3": self.old})

    def test_failed_shot_resumes_the_player(self):
        self.fx._shoot_now = lambda names: None
        self.fx._caelestia_apply(self.new, [], {})
        self.assertIn("thaw", self.calls)
        self.assertEqual(json.loads(self.played()[6]), {"DP-3": self.old})

    def test_failed_play_resumes_the_player(self):
        self.play_ok = False
        self.fx._caelestia_apply(self.new, [], {})
        self.assertIn("thaw", self.calls)

    def test_caelestia_set_resumes_before_anything_else(self):
        fx = load()
        order = []
        fx._thaw_players = lambda: order.append("thaw")
        fx.caelestia_ipc = lambda *a: order.append("ipc") or type("R", (), {"returncode": 0, "stdout": ""})()
        fx._clear_covers = lambda *a, **k: order.append("covers")
        fx.daemon_apply = lambda *a, **k: order.append("daemon") or True
        fx.caelestia_set(self.new, {})
        self.assertEqual(order[0], "thaw")

    def test_player_names_fit_proc_comm(self):
        # /proc/*/comm holds 15 characters: "linux-wallpaperengine" never matches, "linux-wallpaper" does
        self.assertTrue(all(len(n) <= 15 for n in self.fx.PLAYERS))
        self.assertIn("linux-wallpaper", self.fx.PLAYERS)
        self.assertIn("skwd-paper", self.fx.PLAYERS)

    def test_thaw_resumes_the_recorded_pids(self):
        child = subprocess.Popen(["sleep", "30"])
        try:
            os.kill(child.pid, 19)
            with open(self.fx.FROZEN, "w") as f:
                f.write(str(child.pid))
            load_thaw = load()
            load_thaw.FROZEN = self.fx.FROZEN
            load_thaw._thaw_players()
            time.sleep(0.05)
            with open(f"/proc/{child.pid}/stat") as f:
                self.assertNotEqual(f.read().split()[2], "T")
            self.assertFalse(os.path.exists(self.fx.FROZEN))
        finally:
            child.kill()
            child.wait()


class LayerAnimationGuards(unittest.TestCase):
    """Hyprland must not animate the wallpaper layers: its slide / popin moved the whole wallpaper during a change, and
    a closing player slid out over the transition. Both dots profiles."""

    NAMESPACES = ("quickshell:wallfx", "skwd-paper.*", "linux-wallpaperengine")
    ROOT = os.path.join(HERE, "..", "..")

    def rules(self, path):
        with open(path, encoding="utf-8") as f:
            text = f.read()
        for ns in self.NAMESPACES:
            self.assertRegex(text, r'layer_rule\(\{ match = \{ namespace = "' + ns.replace(".", r"\.").replace("*", r"\*")
                             + r'" \}[^\n]*no_anim = true', f"{path}: no no_anim rule for {ns}")

    def test_caelestia_profile(self):
        p = os.path.join(self.ROOT, "hypr", "hypr-user.lua")
        if not os.path.exists(p):
            self.skipTest("no external/caelestia checkout")
        self.rules(p)

    def test_caelestia_wrapper_skips_its_crossfade_during_a_transition(self):
        p = os.path.join(self.ROOT, "bin", "caelestia")
        if not os.path.exists(p):
            self.skipTest("this Caelestia checkout has no light/dark crossfade wrapper")
        with open(p, encoding="utf-8") as f:
            text = f.read()
        self.assertIn("skwd-wallfx.state", text)
        self.assertRegex(text, r"loading\|run\|held\|fadeout\) CAELESTIA_NO_FADE=1")


if __name__ == "__main__":
    unittest.main()
