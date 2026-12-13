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


if __name__ == "__main__":
    unittest.main()
