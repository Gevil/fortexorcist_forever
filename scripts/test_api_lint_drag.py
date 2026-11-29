#!/usr/bin/env python3
"""Guard for api_lint's drag-argument rules:  python3 scripts/test_api_lint_drag.py

RegisterForDrag(true) / RegisterForDrag(not ...) raised "Usage: self:RegisterForDrag([buttons])" on
the live client (Forte_Warlock plate, CurseForge 2026-11). The shipped sources must stay clean and
the rule must keep catching the bad shapes."""
import os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LINT = os.path.join(HERE, "api_lint.py")


def lint(*paths):
    p = subprocess.run([sys.executable, LINT, *paths], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def lint_source(src):
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "Probe.lua")
        with open(path, "w") as fh:
            fh.write(src)
        return lint(path)


class DragArguments(unittest.TestCase):
    def test_shipped_sources_are_clean(self):
        rc, out = lint(os.path.join(ROOT, "addon"))
        self.assertEqual(rc, 0, out)

    def test_boolean_literals_and_not_expressions_fail(self):
        for call in ("f:RegisterForDrag(true)", "f:RegisterForDrag(false)",
                     "f:RegisterForDrag(not self.cfg.locked and on)",
                     "f:RegisterForDrag( not on )"):
            rc, out = lint_source(call + "\n")
            self.assertEqual(rc, 1, call + "\n" + out)
            self.assertIn("RegisterForDrag(<boolean>)", out)

    def test_valid_shapes_pass(self):
        for call in ('f:RegisterForDrag("LeftButton")', "f:RegisterForDrag()",
                     'f:RegisterForDrag("LeftButton", "RightButton")',
                     "-- f:RegisterForDrag(true) in a comment"):
            rc, out = lint_source(call + "\n")
            self.assertEqual(rc, 0, call + "\n" + out)


if __name__ == "__main__":
    unittest.main()
