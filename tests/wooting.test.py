"""bin/wooting-sync: Fn in the keyboard's analog reports (bytes from an 80HE+), and the order of the modes."""
import importlib.machinery, importlib.util, os, sys, unittest

sys.dont_write_bytecode = True
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bin", "wooting-sync")
loader = importlib.machinery.SourceFileLoader("wooting_sync", path)
ws = importlib.util.module_from_spec(importlib.util.spec_from_loader("wooting_sync", loader))
loader.exec_module(ws)


def report(*keys):
    return bytes.fromhex("".join(keys)).ljust(64, b"\0")


class FnDown(unittest.TestCase):
    def test_registered(self):
        for key in ("ac09918f", "ac0951c3", "ac09519f"):
            self.assertTrue(ws.fn_down(report(key)), key)

    def test_touched_but_not_registered(self):
        self.assertFalse(ws.fn_down(report("ac099023")))

    def test_other_keys(self):
        self.assertFalse(ws.fn_down(report()))
        self.assertFalse(ws.fn_down(report("b04f4104")))   # right arrow
        self.assertFalse(ws.fn_down(report("64090180")))   # F is 0x009: the same low byte as Fn's 0x409

    def test_fn_after_another_key(self):
        self.assertTrue(ws.fn_down(report("b04f4104", "ac09918f")))


class LayerColours(unittest.TestCase):
    # GetRgbLayer's answer for the Fn layer's top three rows: F11 and F12 white, Print Screen to Pause green, ...
    TOP = bytes.fromhex("0a1e0a1c000000000000000000000000ffff03ffff03e00fe00fe00f00000000"
                        "0a1f0a1d00e0ff03e0ff03e0ff03e0ff03000000000000000000001f1f00000000"
                        "0a170a150000000000000000000000000000001f1f00000000")

    def test_rows(self):
        rows = ws.colour_rows(self.TOP)
        self.assertEqual([len(r) for r in rows], [21, 21, 21])
        self.assertEqual({c: v for c, v in enumerate(rows[0]) if v}, {12: 0xFFFF, 13: 0xFFFF, 14: 0x07E0, 15: 0x07E0, 16: 0x07E0})
        self.assertEqual({c: v for c, v in enumerate(rows[1]) if v}, {1: 0xFFE0, 2: 0xFFE0, 3: 0xFFE0, 4: 0xFFE0, 15: 0x1F, 16: 0x1F})
        self.assertEqual({c: v for c, v in enumerate(rows[2]) if v}, {15: 0x1F, 16: 0x1F})

    def test_a_layer_without_colours(self):
        self.assertEqual(ws.colour_rows(b""), [])


class Modes(unittest.TestCase):
    def test_cycle(self):
        self.assertEqual([ws.next_mode(m, True) for m in ("on", "fn", "off")], ["fn", "off", "on"])

    def test_cycle_skips_fn_without_analog_reports(self):
        self.assertEqual([ws.next_mode(m, False) for m in ("on", "fn", "off")], ["off", "off", "on"])


if __name__ == "__main__":
    unittest.main()
