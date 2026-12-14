#!/usr/bin/env python3
"""key_monitor.py contract: emits evdev keycodes (never characters), drops
key repeats, dedups devices by real path. Driven by recorded input_event
bytes (stable kernel ABI) via --device/--once, no hardware needed."""
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/keyboard/key_monitor.py"
FMT = "llHHi"
EV_KEY = 0x01


def events(*triples):
    return b"".join(struct.pack(FMT, 0, 0, kind, code, value)
                    for kind, code, value in triples)


def run(payload, extra_links=0):
    paths = []
    try:
        with tempfile.NamedTemporaryFile(suffix=".dev", delete=False) as h:
            h.write(payload)
            paths.append(h.name)
        for _ in range(extra_links):
            link = paths[0] + f".link{len(paths)}"
            os.symlink(paths[0], link)
            paths.append(link)
        out = subprocess.run([sys.executable, str(SCRIPT), "--once",
                              *(a for p in paths for a in ("--device", p))],
                             capture_output=True, text=True, timeout=20)
        lines = [json.loads(l) for l in out.stdout.splitlines() if l.strip()]
        return out.returncode, lines
    finally:
        for p in paths:
            Path(p).unlink(missing_ok=True)


class KeyMonitorTests(unittest.TestCase):
    def test_down_and_up_codes_only(self):
        code, lines = run(events((EV_KEY, 30, 1), (EV_KEY, 30, 0)))
        self.assertEqual(code, 0)
        self.assertEqual(lines[0]["state"], "watching")
        self.assertEqual(lines[1:], [{"code": 30, "down": 1}, {"code": 30, "down": 0}])

    def test_repeats_and_non_key_events_dropped(self):
        code, lines = run(events((EV_KEY, 30, 2), (0x00, 0, 0), (EV_KEY, 30, 1)))
        self.assertEqual(lines[1:], [{"code": 30, "down": 1}])

    def test_same_device_via_two_links_read_once(self):
        # symlinks to one file dedup by realpath: events must not double
        code, lines = run(events((EV_KEY, 16, 1)), extra_links=1)
        self.assertEqual(lines[0]["devices"], 1)
        self.assertEqual(lines[1:], [{"code": 16, "down": 1}])

    def test_no_device_is_unavailable_not_an_error(self):
        out = subprocess.run([sys.executable, str(SCRIPT), "--device", "/nonexistent/event0"],
                             capture_output=True, text=True, timeout=20)
        self.assertEqual(out.returncode, 0)
        self.assertEqual(json.loads(out.stdout)["state"], "unavailable")


if __name__ == "__main__":
    unittest.main()
