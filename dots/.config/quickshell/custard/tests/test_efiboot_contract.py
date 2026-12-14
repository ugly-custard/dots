#!/usr/bin/env python3
"""EfiBoot.parseEntries: BootOrder ordering, current-entry flag, and dropping
transient/inactive entries. Extracted from the QML and run under node."""
import json
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVICE = ROOT / "services/EfiBoot.qml"

FIXTURE = """BootCurrent: 0001
Timeout: 1 seconds
BootOrder: 0001,0000,0003,0004,0002,0005,0006,0007
Boot0000* Windows Boot Manager\tHD(1,GPT,e3b229ce)/\\EFI\\Microsoft\\Boot\\bootmgfw.efi
Boot0001* arch\tHD(1,GPT,e3b229ce)/\\EFI\\arch\\grubx64.efi
Boot0002* UEFI OS\tHD(1,GPT,19408110)/\\EFI\\BOOT\\BOOTX64.EFI0000424f
Boot0003* UEFI: Lexar USB Flash Drive, Partition 1\tPciRoot(0x0)/Pci(0x2,0x1)/USB(0,0)/HD(1,MBR,0xae02edad)
Boot0005* UEFI:CD/DVD Drive\tBBS(129,,0x0)
Boot0006  disabled entry\tHD(1,GPT,aa)/x.efi
Boot0007* glued-path entryHD(1,GPT,bb)/y.efi
"""


def extract_function(path, name):
    text = path.read_text()
    start = text.index(f"function {name}(")
    brace = text.index("{", start)
    depth, i = 1, brace + 1
    while depth:
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
        i += 1
    return text[start:i]


class ParserTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if shutil.which("node") is None:
            raise unittest.SkipTest("node not installed")
        script = extract_function(SERVICE, "parseEntries") + \
            f"\nconsole.log(JSON.stringify(parseEntries({json.dumps(FIXTURE)})))\n"
        out = subprocess.run(["node", "-e", script], capture_output=True, text=True)
        assert out.returncode == 0, out.stderr
        cls.entries = json.loads(out.stdout)

    def test_real_os_entries_in_boot_order(self):
        self.assertEqual([e["num"] for e in self.entries], ["0001", "0000", "0002", "0007"])
        self.assertEqual(self.entries[1]["label"], "Windows Boot Manager")

    def test_current_flagged(self):
        flags = {e["num"]: e["current"] for e in self.entries}
        self.assertTrue(flags["0001"])
        self.assertFalse(flags["0000"])

    def test_transient_and_inactive_dropped(self):
        nums = [e["num"] for e in self.entries]
        for dropped in ("0003", "0005", "0006"):  # UEFI:USB, UEFI:CD/DVD, no asterisk
            self.assertNotIn(dropped, nums)

    def test_uefi_os_kept_glued_path_stripped(self):
        labels = {e["num"]: e["label"] for e in self.entries}
        self.assertEqual(labels["0002"], "UEFI OS")
        self.assertEqual(labels["0007"], "glued-path entry")


if __name__ == "__main__":
    unittest.main()
