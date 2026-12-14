#!/usr/bin/env python3
"""layout_ops.js: move (not swap) semantics and nearest-slot lookup.
Runs the real file under node, minus its .pragma line."""
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "modules/common/functions/layout_ops.js"

SCRIPT = """
const assert = require('assert');
const eq = (a, b) => assert.deepStrictEqual(a, b);
// move: item ends at `to`, everything passed shifts one slot the other way
eq(move([0,1,2,3,4,5], 5, 2), [0,1,5,2,3,4]);   // swap would give [0,1,5,3,4,2]
eq(move([0,1,2,3,4,5], 2, 5), [0,1,3,4,5,2]);
eq(move([0,1,2], 1, 1), [0,1,2]);
eq(move([0,1,2], 0, 9), [0,1,2]);               // out of range: unchanged
eq(move([0,1,2], -1, 1), [0,1,2]);
eq(move(null, 0, 1), null);
// move does not mutate the input; moveInPlace does
const src = [0,1,2,3];
move(src, 0, 3); eq(src, [0,1,2,3]);
moveInPlace(src, 0, 3); eq(src, [1,2,3,0]);
// remove
eq(remove([0,1,2], 1), [0,2]);
eq(remove([0,1,2], 7), [0,1,2]);
const live = [0,1,2];
removeInPlace(live, 0); eq(live, [1,2]);
removeInPlace(live, 9); eq(live, [1,2]);
// indexAt: 2-D nearest, holes skipped, ties to the lower index
eq(indexAt([{x:0,y:0},{x:10,y:0}], {x:4,y:3}, null), 0);
eq(indexAt([null,{x:10,y:0}], {x:0,y:0}, null), 1);
eq(indexAt([{x:0,y:0},{x:10,y:0}], {x:5,y:0}, null), 0);
// indexAt axis mode: a column (all centres share x) must compare y only
const column = [{x:50,y:0},{x:50,y:100},{x:50,y:200}];
eq(indexAt(column, {x:999,y:190}, "y"), 2);
eq(indexAt(column, {x:999,y:190}, "x"), 0);     // degenerate, caller's footgun
eq(indexAt([], {x:0,y:0}, null), -1);
eq(indexAt(null, {x:0,y:0}, null), -1);
console.log("ok");
"""


class LayoutOpsTests(unittest.TestCase):
    def test_layout_ops(self):
        if shutil.which("node") is None:
            raise unittest.SkipTest("node not installed")
        src = SRC.read_text().splitlines()
        body = "\n".join(l for l in src if not l.startswith(".pragma"))
        out = subprocess.run(["node", "-e", body + SCRIPT],
                             capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr + out.stdout)


if __name__ == "__main__":
    unittest.main()
