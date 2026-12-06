#!/usr/bin/env python3
"""Player-facing text lint (UI/UX review 2026-12-06, finding A2).

About 300 option tips and tooltips once carried developer notes: source file
and line references, "the original" / "the source", PLAN.md / docs paths,
"(new)" tags. A player reads those strings, so they must read like help text.
This lint tokenises every Lua file that builds a settings page and fails on a
banned pattern INSIDE A STRING LITERAL (comments are free: provenance belongs
there).

Scanned: addon/*/Pages/*.lua, addon/Forte_Options/UI/*.lua,
addon/Forte_Options/Core/*.lua.  Exit 0 = clean, 1 = findings.
Allowed on purpose: the credits row on the About page ("original ForteXorcist
by Xus"), and sound file PATHS ("Sound\\Spells\\ShaysBell.wav").
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SCAN_GLOBS = [
    "addon/*/Pages/*.lua",
    "addon/Forte_Options/UI/*.lua",
    "addon/Forte_Options/Core/*.lua",
]

# (name, regex). Case-insensitive unless the regex says otherwise.
BANNED = [
    ("source file reference", re.compile(r"\b[\w/]+\.lua\b")),
    ("source line reference", re.compile(r"(?:^|[\s(,]):\d{3,}")),
    ("PLAN / docs path", re.compile(r"PLAN\.md|\bdocs/|\u00a7")),
    ("'the original' / 'the source'",
     re.compile(r"\bthe original\b|\boriginal['\u2019]s\b|\bthe source\b|\bsource['\u2019]s\b")),
    ("developer shorthand",
     re.compile(r"\blaunch[- ]day\b|\blaunch probe\b|\bsurvey\b|\bGap-\d|\btwin\b|\bFWL\.|\bNU2\b")),
    ("(new) tag", re.compile(r"\(new[ ,)]|\(NEW\)|\bnew here\b|\(opt-in\)")),
    ("internal sound nickname", re.compile(r"(?:ShaysBell|SimonGame)(?!\w*\.(?:wav|ogg|mp3))", re.I)),
    ("original author name", re.compile(r"\bXus\b")),
    ("'law'", re.compile(r"\b\w*[ -]?law\b")),
]

# A literal that is a sound/texture path or a Lua identifier is not prose.
PATHLIKE = re.compile(r"\.(wav|ogg|mp3|blp|tga)$|^[\w.\\/]+$", re.I)

# Fields whose strings are DATA that no page ever displays (read only by tests
# and developer tooling). Verified 2026-12-06: `note` and `src` (RaidMsg.lua
# provenance) are read by nothing in addon/ outside tests/.
DATA_ONLY_KEYS = {"note", "src"}

# Per-file allowances: (file suffix, substring that makes the literal fine).
ALLOW = [
    ("Pages/About.lua", "original ForteXorcist by Xus"),
    ("UI/Window.lua", "ForteXorcist v%s by Xus"),   # the window title credit
]


def literals(src):
    """Yield (line_number, text, key) for every string literal outside comments.
    `key` is the field being assigned (`note = "..." .. "..."`) or None."""
    i, n, line, key = 0, len(src), 1, None
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1
            i += 1
        elif src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i)
                j = n if j < 0 else j + len(close)
                line += src.count("\n", i, j)
                i = j
            else:
                j = src.find("\n", i)
                i = n if j < 0 else j
        elif c in "\"'":
            q, j, buf, start = c, i + 1, [], line
            while j < n and src[j] != q:
                if src[j] == "\\" and j + 1 < n:
                    nxt = src[j + 1]
                    buf.append({"n": "\n", "t": "\t"}.get(nxt, nxt))
                    j += 2
                    continue
                if src[j] == "\n":
                    break  # unterminated: stop (the syntax check owns that)
                buf.append(src[j])
                j += 1
            yield start, "".join(buf), key
            i = j + 1
        elif c == "[" and re.match(r"\[=*\[", src[i:]):
            m = re.match(r"\[(=*)\[", src[i:])
            close = "]" + m.group(1) + "]"
            j = src.find(close, i + len(m.group(0)))
            j = n if j < 0 else j
            text = src[i + len(m.group(0)):j]
            yield line, text, key
            line += src.count("\n", i, j + len(close))
            i = j + len(close)
        else:
            m = re.match(r"[A-Za-z_]\w*", src[i:]) if (c.isalpha() or c == "_") else None
            if m:
                ident = m.group(0)
                i += len(ident)
                if re.match(r"\s*=(?!=)", src[i:i + 4]):
                    key = ident
                continue
            if c in ",};)":
                key = None
            i += 1


def scan(path, rel=None):
    rel = rel or os.path.relpath(path, ROOT)
    src = open(path, encoding="utf-8", errors="replace").read()
    findings = []
    for ln, text, key in literals(src):
        if len(text) < 4 or PATHLIKE.search(text) or key in DATA_ONLY_KEYS:
            continue
        if any(rel.endswith(suffix) and sub in text for suffix, sub in ALLOW):
            continue
        for name, rx in BANNED:
            flags = 0 if name == "source file reference" else re.I
            m = re.search(rx.pattern, text, flags)
            if m:
                findings.append((rel, ln, name, text.strip()[:110]))
                break
    return findings


def main(argv):
    files = []
    if len(argv) > 1:
        files = argv[1:]
    else:
        for g in SCAN_GLOBS:
            files += sorted(glob.glob(os.path.join(ROOT, g)))
    findings = []
    for f in files:
        findings += scan(f)
    for rel, ln, name, text in findings:
        print(f"{rel}:{ln}: {name}: {text}")
    print(f"ui-text-lint: {len(findings)} finding(s) in {len(files)} file(s)")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
