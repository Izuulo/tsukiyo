"""bin/wooting-sync: Fn in the keyboard's analog reports (bytes from an 80HE+), and the order of the modes."""
import importlib.machinery, importlib.util, os, sys, unittest

sys.dont_write_bytecode = True
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bin", "wooting-sync")
loader = importlib.machinery.SourceFileLoader("wooting_sync", path)
ws = importlib.util.module_from_spec(importlib.util.spec_from_loader("wooting_sync", loader))
loader.exec_module(ws)


def report(*keys):
    return bytes.fromhex("".join(keys)).ljust(64, b"\0")


class FnTouched(unittest.TestCase):
    def test_registered(self):
        for key in ("ac09918f", "ac0951c3", "ac09519f"):
            self.assertTrue(ws.fn_touched(report(key)), key)

    def test_touched_before_it_registers(self):
        for key in ("ac099023", "ac091026", "ac09d037"):
            self.assertTrue(ws.fn_touched(report(key)), key)

    def test_other_keys(self):
        self.assertFalse(ws.fn_touched(report()))
        self.assertFalse(ws.fn_touched(report("b04f4104")))   # right arrow
        self.assertFalse(ws.fn_touched(report("64090180")))   # F is 0x009: the same low byte as Fn's 0x409

    def test_fn_after_another_key(self):
        self.assertTrue(ws.fn_touched(report("b04f4104", "ac09918f")))


class Modes(unittest.TestCase):
    def test_cycle(self):
        self.assertEqual([ws.next_mode(m, True) for m in ("on", "fn", "off")], ["fn", "off", "on"])

    def test_cycle_skips_fn_without_analog_reports(self):
        self.assertEqual([ws.next_mode(m, False) for m in ("on", "fn", "off")], ["off", "off", "on"])


if __name__ == "__main__":
    unittest.main()
