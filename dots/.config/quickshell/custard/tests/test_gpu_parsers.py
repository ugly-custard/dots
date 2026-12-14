#!/usr/bin/env python3
"""ResourceUsage GPU parsers, extracted from the QML and run under node:
probe-line parsing, nvidia-smi CSV (MiB->KB, %->0..1), AMD/Intel sysfs
(millidegrees, bytes->KB), and the runtime-PM poll gate."""
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "services/ResourceUsage.qml"


def extract_function(text, name):
    start = text.index(f"function {name}(")
    brace = text.index("{", start)
    depth, i = 1, brace + 1
    while depth:
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
        i += 1
    return text[start:i] + ";"


SCRIPT = """
const assert = require('assert');
const eq = (a, b) => assert.deepStrictEqual(a, b);

eq(parseGpuProbe("gpu nvidia pm=/sys/bus/pci/devices/0000:01:00.0/power/runtime_status"),
   {vendor:"nvidia", busy:"", temp:"", vramUsed:"", vramTotal:"",
    nvidiaPmPath:"/sys/bus/pci/devices/0000:01:00.0/power/runtime_status"});
eq(parseGpuProbe("gpu nvidia pm=-").nvidiaPmPath, "");
eq(parseGpuProbe("gpu amd busy=/d/gpu_busy_percent temp=/d/hwmon/hwmon3/temp1_input vramu=/d/mem_info_vram_used vramt=/d/mem_info_vram_total"),
   {vendor:"amd", busy:"/d/gpu_busy_percent", temp:"/d/hwmon/hwmon3/temp1_input",
    vramUsed:"/d/mem_info_vram_used", vramTotal:"/d/mem_info_vram_total", nvidiaPmPath:""});
eq(parseGpuProbe("gpu none").vendor, "");
eq(parseGpuProbe("").vendor, "");

eq(parseNvidiaSmi("62, 34, 5120, 12288"),
   {gpuTemp:62, gpuUsage:0.34, vramUsed:5120*1024, vramTotal:12288*1024});
eq(parseNvidiaSmi(""), null);
eq(parseNvidiaSmi("62, 34"), null);
eq(parseNvidiaSmi("N/A, N/A, N/A, N/A"), null);
eq(parseNvidiaSmi("N/A, 0, 0, 4096"), {gpuUsage:0, vramUsed:0, vramTotal:4096*1024});
eq(parseNvidiaSmi("62, [Not Supported], N/A, 4096"), {gpuTemp:62});

// sysfs: busy %, temp millidegrees, VRAM bytes -> KB to match meminfo units
eq(parseAmdSysfs("45", "65000", "1073741824", "8589934592"),
   {gpuTemp:65, gpuUsage:0.45, vramUsed:1048576, vramTotal:8388608});
eq(parseAmdSysfs("", "65000", "", ""), {gpuTemp:65});
eq(parseAmdSysfs("0", "", "0", "0"), {gpuUsage:0});
eq(parseAmdSysfs("45", "", "", "1024"), {gpuUsage:0.45});
eq(parseAmdSysfs("", "", "0", "4096"), {vramUsed:0, vramTotal:4});
eq(parseAmdSysfs("", "", "", ""), null);          // files gone: no confident zeros
eq(parseAmdSysfs("garbage\\n", "garbage\\n", "", ""), null);

eq(nvidiaShouldPoll("suspended"), false);
eq(nvidiaShouldPoll("suspending"), false);
eq(nvidiaShouldPoll("active"), true);
eq(nvidiaShouldPoll(""), true);                  // no PM file (desktops): poll
console.log("ok");
"""


class GpuParserTests(unittest.TestCase):
    def test_gpu_parsers(self):
        if shutil.which("node") is None:
            raise unittest.SkipTest("node not installed")
        text = SRC.read_text()
        body = "\n".join(extract_function(text, n) for n in
                         ("parseGpuProbe", "gpuSample", "parseNvidiaSmi", "parseAmdSysfs", "nvidiaShouldPoll"))
        out = subprocess.run(["node", "-e", body + SCRIPT],
                             capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr + out.stdout)


if __name__ == "__main__":
    unittest.main()
