"""wallfx keeps skwd-daemon's apply_count (the picker's "applied N times" and its "Most used" sort): a change picked
by hand (`wallfx apply`) counts once whatever it took, and the daemon's own counting of a wall.apply is taken back.
skwd and the apply itself are stubbed; the database is a throwaway one with the daemon's columns."""
import importlib.machinery
import importlib.util
import os
import sqlite3
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
WALLFX = os.path.join(HERE, "..", "wallfx", "wallfx")


def load():
    loader = importlib.machinery.SourceFileLoader("wallfx_count", WALLFX)
    spec = importlib.util.spec_from_loader("wallfx_count", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


class ApplyCount(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.fx = fx = load()
        fx.SKWD_DB = os.path.join(self.tmp.name, "daemon.sqlite")
        con = sqlite3.connect(fx.SKWD_DB)
        con.execute("CREATE TABLE meta (key TEXT PRIMARY KEY, type TEXT, video_file TEXT, apply_count INTEGER DEFAULT 0)")
        con.executemany("INSERT INTO meta VALUES (?, ?, ?, ?)", [
            ("pic.webp", "static", None, 0),
            ("clip.mp4", "video", "/videos/clip.mp4", 0),
            ("2821083301", "video", "/workshop/2821083301/Blur.mp4", 2),
            ("3509516240", "we", None, 5),
        ])
        con.commit()
        con.close()
        # the daemon's own counting: under the name without its extension, or a scene's id
        self.daemon_calls = []

        def run(cmd, **kw):
            import json
            p = json.loads(cmd[-1])
            self.daemon_calls.append(p)
            key = p.get("we_id") or os.path.splitext(os.path.basename(p.get("path", "")))[0]
            if os.path.isfile(fx.SKWD_DB):
                c = sqlite3.connect(fx.SKWD_DB)
                c.execute("UPDATE meta SET apply_count = COALESCE(apply_count, 0) + 1 WHERE key = ?", (key,))
                c.commit()
                c.close()

            class R:
                returncode = 0
            return R()
        fx.subprocess.run = run

    def tearDown(self):
        self.tmp.cleanup()

    def count(self, key):
        con = sqlite3.connect(self.fx.SKWD_DB)
        try:
            return con.execute("SELECT apply_count FROM meta WHERE key = ?", (key,)).fetchone()[0]
        finally:
            con.close()

    def pick(self, img, extra, applied=lambda fx, img, extra: 0):
        self.fx.apply = lambda i, o, e: applied(self.fx, i, e)
        self.fx._reexec_in_venv = lambda: None
        self.fx.os.fork = lambda: 1                      # no background warm-up
        import json
        args = ["apply", "--extra", json.dumps(extra), img]
        return self.fx.main(args)

    def test_picture_counts_without_the_daemon(self):
        # Noctalia draws a picture: the daemon never hears of it
        self.pick("/walls/pic.webp", {})
        self.pick("/walls/pic.webp", {})
        self.assertEqual(self.count("pic.webp"), 2)

    def test_picture_through_the_daemon_counts_once(self):
        self.pick("/walls/pic.webp", {}, lambda fx, img, e: 0 if fx.daemon_apply(img, []) else 1)
        self.assertEqual(self.count("pic.webp"), 1)

    def test_scene_counts_once_not_twice(self):
        self.pick("/still.jpg", {"_we": "3509516240"},
                  lambda fx, img, e: 0 if fx.daemon_apply_we(e["_we"], ["DP-3"]) else 1)
        self.assertEqual(self.count("3509516240"), 6)

    def test_videos_found_by_name_or_file(self):
        self.pick("/videos/clip.mp4", {}, lambda fx, img, e: 0 if fx.daemon_apply(img, []) else 1)
        self.pick("/still.jpg", {"_video": "/workshop/2821083301/Blur.mp4"},
                  lambda fx, img, e: 0 if fx.daemon_apply(img, [], e) else 1)
        self.assertEqual(self.count("clip.mp4"), 1)
        self.assertEqual(self.count("2821083301"), 3)

    def test_put_back_does_not_count(self):
        # wallsync puts a scene back after the daemon restarted: wall.apply without `wallfx apply`
        self.assertTrue(self.fx.daemon_apply_we("3509516240", ["DP-3"]))
        self.assertEqual(self.count("3509516240"), 5)
        self.assertEqual(len(self.daemon_calls), 1)

    def test_failed_apply_does_not_count(self):
        self.pick("/walls/pic.webp", {}, lambda fx, img, e: 1)
        self.assertEqual(self.count("pic.webp"), 0)

    def test_no_database_is_harmless(self):
        os.remove(self.fx.SKWD_DB)
        self.assertEqual(self.pick("/walls/pic.webp", {}), 0)
        self.assertTrue(self.fx.daemon_apply_we("1", ["DP-3"]))


if __name__ == "__main__":
    unittest.main()
