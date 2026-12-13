"""wallfx's Noctalia target: Noctalia draws every picture (noctalia msg wallpaper-set), skwd-daemon only plays videos
and scenes on top of their still, awww is never started, and what plays is recorded before Noctalia is switched.
Everything outside wallfx is stubbed."""
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
WALLFX = os.path.join(HERE, "..", "wallfx", "wallfx")


def load():
    loader = importlib.machinery.SourceFileLoader("wallfx_noct", WALLFX)
    spec = importlib.util.spec_from_loader("wallfx_noct", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    mod._freeze_players = lambda: False
    mod.FROZEN = os.path.join(tempfile.mkdtemp(), "wallfx-frozen")
    return mod


class NoctaliaTarget(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.pic = os.path.join(self.tmp.name, "pic.png")
        open(self.pic, "wb").close()
        self.fx = fx = load()
        self.calls = []
        fx.STATE = os.path.join(self.tmp.name, "state")
        fx.NOCTALIA_PLAYING = os.path.join(self.tmp.name, "state-dir", "playing.json")
        fx._monitors = lambda: [{"name": "DP-3"}, {"name": "DP-1"}]

        def nset(img, outputs):
            # what was recorded as playing at the moment Noctalia is switched
            self.calls.append(("set", img, list(outputs or []), fx.noctalia_playing()))
            return True
        fx.noctalia_set = nset
        fx._stop_players = lambda outputs: self.calls.append(("stop", list(outputs or [])))
        fx._clear_covers = lambda outputs, kind="static": self.calls.append(("covers", kind, list(outputs)))
        fx.daemon_apply = lambda img, outputs, extra=None: self.calls.append(("daemon", img, outputs)) or True
        fx.daemon_apply_we = lambda we, screens, extra=None: self.calls.append(("daemon-we", we, screens)) or True
        fx._play = lambda args: self.calls.append(("play",)) or True
        fx._ensure_awww = lambda: self.calls.append(("awww",)) or True
        fx.caelestia_ipc = lambda *a: self.calls.append(("caelestia",)) or None
        fx._noctalia_switch_on = lambda: False          # yoake's switch: off unless a test turns it on
        os.environ["WALLFX_TARGET"] = "noctalia"

    def tearDown(self):
        os.environ.pop("WALLFX_TARGET", None)
        self.tmp.cleanup()

    def kinds(self):
        return [c[0] for c in self.calls]

    def test_target_from_env(self):
        self.assertEqual(self.fx.target(), "noctalia")
        for t in ("caelestia", "skwd"):
            os.environ["WALLFX_TARGET"] = t
            self.assertEqual(self.fx.target(), t)

    def test_caelestia_beats_noctalia(self):
        os.environ.pop("WALLFX_TARGET")
        self.fx._caelestia_running = lambda: True
        self.fx._noctalia_running = lambda: True
        self.assertEqual(self.fx.target(), "caelestia")
        self.fx._caelestia_running = lambda: False
        self.assertEqual(self.fx.target(), "noctalia")
        self.fx._noctalia_running = lambda: False
        self.assertEqual(self.fx.target(), "skwd")

    def test_picture_goes_to_noctalia(self):
        self.assertEqual(self.fx.apply(self.pic, [], {}), 0)
        self.assertEqual(self.kinds(), ["stop", "set"])
        self.assertEqual(self.calls[1][1:3], (self.pic, []))
        for k in ("daemon", "daemon-we", "play", "awww", "caelestia"):
            self.assertNotIn(k, self.kinds())
        with open(self.fx.STATE) as f:
            self.assertEqual(f.read(), "skip")           # the picker never waits for an outline

    def test_picture_on_one_screen_clears_only_that_screen(self):
        self.fx._noctalia_mark(["DP-3", "DP-1"], {"type": "video", "path": "/v.mp4", "still": "/f.png"})
        self.fx.apply(self.pic, ["DP-1"], {})
        self.assertEqual(self.calls[0], ("stop", ["DP-1"]))
        self.assertEqual(self.fx.noctalia_playing(), {"DP-3": {"type": "video", "path": "/v.mp4", "still": "/f.png"}})

    def test_picture_on_one_screen_of_a_scene_stops_it_everywhere(self):
        self.fx._noctalia_mark(["DP-3", "DP-1"], {"type": "we", "we_id": "7", "still": "/s.png"})
        self.fx._noctalia_mark(["HDMI-A-1"], {"type": "video", "path": "/v.mp4", "still": "/f.png"})
        self.fx.apply(self.pic, ["DP-1"], {})
        self.assertEqual(self.kinds(), ["stop", "covers", "set"])
        self.assertEqual(list(self.fx.noctalia_playing()), ["HDMI-A-1"])     # other players are left alone

    def test_picture_on_every_screen_of_a_scene_stops_it(self):
        self.fx._noctalia_mark(["DP-3", "DP-1"], {"type": "we", "we_id": "7", "still": "/s.png"})
        self.fx.apply(self.pic, [], {})
        self.assertEqual(self.kinds(), ["stop", "covers", "set"])
        self.assertEqual(self.fx.noctalia_playing(), {})

    def test_video_still_first_then_daemon(self):
        vid = os.path.join(self.tmp.name, "v.mp4")
        still = os.path.join(self.tmp.name, "v.png")
        self.fx.frame = lambda v: still
        self.assertEqual(self.fx.apply(vid, [], {}), 0)
        self.assertEqual(self.kinds(), ["covers", "set", "daemon"])
        _, img, outs, playing = self.calls[1]
        self.assertEqual(img, still)
        want = {"type": "video", "path": vid, "still": still}
        self.assertEqual(playing, {"DP-3": want, "DP-1": want})   # recorded before Noctalia changed
        self.assertEqual(self.calls[2][1], vid)

    def test_scene_on_its_screens(self):
        self.fx._scene_still = lambda we, fb: "/render.png"
        self.assertEqual(self.fx.apply("", [], {"_we": 123, "screens": ["DP-3"]}), 0)
        self.assertEqual(self.kinds(), ["covers", "set", "daemon-we"])
        self.assertEqual(self.calls[1][1:3], ("/render.png", ["DP-3"]))
        self.assertEqual(self.calls[1][3], {"DP-3": {"type": "we", "we_id": "123", "still": "/render.png"}})
        self.assertEqual(self.calls[2][1:], ("123", ["DP-3"]))

    def test_scene_given_a_still_uses_it(self):
        self.assertEqual(self.fx.apply(self.pic, [], {"_we": "9"}), 0)
        self.assertEqual(self.calls[1][1], self.pic)
        self.assertEqual(self.calls[2][2], ["DP-3", "DP-1"])        # every screen



class NoctaliaOutline(NoctaliaTarget):
    """extra["_outline"] (or yoake's switch): the outline plays over the old picture, and the fx instance switches
    Noctalia under it (`wallfx noctalia-switch`)."""
    def setUp(self):
        super().setUp()
        fx = self.fx
        self.old = os.path.join(self.tmp.name, "old.png")
        open(self.old, "wb").close()
        fx.choose = lambda img, wait=True: ("perfil", "/field.png", "/line.png")
        fx.colors = lambda img: ("#ff8800", "#ffffff")
        fx._noctalia_get = lambda out: self.old
        fx._noctalia_hold = lambda: 1750
        self.played = []

        def play(args):
            self.calls.append(("play",))
            self.played.append((args, fx.noctalia_playing()))
            return True
        fx._play = play

    # every test of the plain path above runs here too, with the switch off: nothing changes for it

    def fx_extra(self):
        return json.loads(self.played[0][0][8])

    def test_outline_plays_and_leaves_the_switch_to_the_fx_instance(self):
        self.fx._noctalia_mark(["DP-3"], {"type": "video", "path": "/v.mp4", "still": "/f.png"})
        self.assertEqual(self.fx.apply(self.pic, [], {"_outline": True}), 0)
        self.assertEqual(self.kinds(), ["play"])                  # Noctalia untouched until the outline covers
        args, playing = self.played[0]
        self.assertEqual(args[0], os.path.realpath(self.pic))
        self.assertEqual(json.loads(args[6]), {"DP-3": self.old, "DP-1": self.old})
        self.assertEqual(args[7], "")
        self.assertEqual(self.fx_extra(), {"_target": "noctalia", "_hold": 1750})
        self.assertEqual(playing, {})                             # recorded before Noctalia is switched
        with open(self.fx.STATE) as f:
            self.assertEqual(f.read(), "preparing")               # the fx instance takes it from here

    def test_switch_decides_without_outline_key(self):
        self.fx._noctalia_switch_on = lambda: True
        self.fx.apply(self.pic, ["DP-1"], {})
        self.assertEqual(self.kinds(), ["play"])
        self.assertEqual(self.played[0][0][7], "DP-1")

    def test_explicit_false_beats_the_switch(self):
        self.fx._noctalia_switch_on = lambda: True
        self.fx.apply(self.pic, [], {"_outline": False})
        self.assertEqual(self.kinds(), ["stop", "set"])

    def test_no_maps_is_the_plain_change(self):
        self.fx.choose = lambda img, wait=True: None
        self.assertEqual(self.fx.apply(self.pic, [], {"_outline": True}), 0)
        self.assertEqual(self.kinds(), ["stop", "set"])

    def test_play_failing_still_switches(self):
        self.fx._noctalia_mark(["DP-3", "DP-1"], {"type": "we", "we_id": "7", "still": "/s.png"})
        self.fx._play = lambda args: False
        self.assertEqual(self.fx.apply(self.pic, [], {"_outline": True}), 0)
        self.assertEqual(self.kinds(), ["stop", "covers", "set"])
        with open(self.fx.STATE) as f:
            self.assertEqual(f.read(), "skip")

    def test_given_olds_and_already(self):
        self.fx.apply(self.pic, [], {"_outline": True, "_olds": {"DP-3": self.old, "DP-1": "/gone.png"},
                                     "_already": True})
        self.assertEqual(json.loads(self.played[0][0][6]),
                         {"DP-3": self.old, "DP-1": os.path.realpath(self.pic)})
        self.assertEqual(self.fx_extra()["_hold"], self.fx.NOCTALIA_SETTLE)

    def test_video_outline_plays_on_its_still(self):
        vid = os.path.join(self.tmp.name, "v.mp4")
        open(vid, "wb").close()
        still = os.path.join(self.tmp.name, "v.png")
        open(still, "wb").close()
        self.fx.frame = lambda v: still
        self.fx.apply(vid, [], {"_outline": True})
        args, playing = self.played[0]
        self.assertEqual(args[0], still)
        self.assertEqual(self.fx_extra()["_video"], os.path.realpath(vid))
        self.assertEqual(playing["DP-1"]["type"], "video")

    def test_switch_command(self):
        self.assertTrue(self.fx.noctalia_switch(self.pic, ["DP-1"], {"_target": "noctalia", "_scenes": True}))
        self.assertEqual(self.kinds(), ["stop", "covers", "set"])
        self.calls.clear()
        self.fx.noctalia_switch("/v.png", [], {"_video": "/v.mp4"})
        self.assertEqual(self.kinds(), ["covers", "set", "daemon"])
        self.calls.clear()
        self.fx.noctalia_switch("/s.png", [], {"_we": "7", "screens": ["DP-3"]})
        self.assertEqual(self.calls[1][1:3], ("/s.png", ["DP-3"]))
        self.assertEqual(self.kinds(), ["covers", "set", "daemon-we"])


if __name__ == "__main__":
    unittest.main()
