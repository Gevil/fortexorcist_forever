#!/usr/bin/env python3
"""Self-test of scripts/ui_text_lint.py: it must catch the real offenders and
leave plain help text, comments, sound paths and the About credits alone."""
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ui_text_lint as L  # noqa: E402


def scan(src, name="Pages/X.lua"):
    d = tempfile.mkdtemp()
    p = os.path.join(d, "x.lua")
    open(p, "w", encoding="utf-8").write(src)
    return L.scan(p, rel=name)


def kinds(src, name="Pages/X.lua"):
    return [f[2] for f in scan(src, name)]


def main():
    bad = {
        'tip = "Flip the bar (Forte_Cooldown.lua :1446-1448)."': "source file reference",
        'tip = "See the NU2 row (:1760) for details."': "source line reference",
        'tip = "Described in PLAN.md section 1."': "PLAN / docs path",
        'tip = "Off by default, exactly like the original."': "'the original' / 'the source'",
        'tip = "Uses the source\'s own bell."': "'the original' / 'the source'",
        'label = "Latency strip (needs launch probe)"': "developer shorthand",
        'label = "On-screen banner (new)"': "(new) tag",
        'tip = "The colour law applies."': "'law'",
        'tip = [[A long\nparagraph citing the original\nlayout.]]': "'the original' / 'the source'",
    }
    failures = 0
    for src, want in bad.items():
        got = kinds(src)
        ok = want in got
        failures += not ok
        print(("PASS " if ok else "FAIL ") + f"catches {want!r}: {src[:60]!r} -> {got}")
    good = [
        'tip = "Hide timers longer than this many seconds."',
        '-- Forte_Cooldown.lua:1446 the original law, a comment is free\nlocal x = "fine"',
        'default = "Sound\\\\Spells\\\\ShaysBell.wav"',
        'label = "Width"',
        'tip = "Announcements go to your raid or party."',
        '--[[ PLAN.md and the original: block comment ]] local y = "plain text here"',
    ]
    for src in good:
        got = kinds(src)
        ok = not got
        failures += not ok
        print(("PASS " if ok else "FAIL ") + f"leaves alone: {src[:60]!r} -> {got}")
    credit = 'value = "original ForteXorcist by Xus (GPL-3.0)"'
    for name, expect in (("Pages/About.lua", False), ("Pages/Other.lua", True)):
        hit = bool(kinds(credit, name))
        ok = hit == expect
        failures += not ok
        print(("PASS " if ok else "FAIL ") + f"About credits allowance in {name}: flagged={hit}")
    print(f"test_ui_text_lint: {'FAIL' if failures else 'PASS'} ({failures} failure(s))")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
