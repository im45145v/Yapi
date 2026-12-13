#!/usr/bin/env python3
"""Checks every user-facing string in Yapi/DesignSystem/Copy.swift against
the tone rules written at the top of that file.

Fails on: em or en dashes, exclamation marks, emoji, and the words the file
says never to use. Also fails on a Copy entry that no Swift file uses, so dead
text can't promise features that don't exist. Prints file:line for each problem. Run from the repo root:
    python3 scripts/copy_lint.py [path/to/Copy.swift]
"""
import os
import re
import sys

PATH = sys.argv[1] if len(sys.argv) > 1 else "Yapi/DesignSystem/Copy.swift"

BANNED_WORDS = [
    "lazy", "wasted", "failed", "behind", "overdue", "should",
    "streak", "streaks", "procrastinated", "unproductive",
]
WORD_RE = re.compile(r"\b(" + "|".join(BANNED_WORDS) + r")\b", re.IGNORECASE)
DASH_RE = re.compile("[—–]")
# Pictographs, dingbats, misc symbols and the variation selector used for emoji.
EMOJI_RE = re.compile("[\U0001F000-\U0001FAFF☀-➿️⭐⭕]")
# A Swift string literal on one line, allowing escaped quotes.
LITERAL_RE = re.compile(r'"((?:[^"\\]|\\.)*)"')


def problems_in(text):
    found = []
    if DASH_RE.search(text):
        found.append("dash (use a full stop or comma)")
    if "!" in text:
        found.append("exclamation mark")
    if EMOJI_RE.search(text):
        found.append("emoji")
    for m in WORD_RE.finditer(text):
        found.append(f'word "{m.group(1)}"')
    return found


DEF_RE = re.compile(r"^\s*(?:static\s+(?:let|var|func))\s+(\w+)")


def unused_entries(path):
    """Copy entries whose name appears nowhere else in the app or LogicChecks."""
    with open(path, encoding="utf-8") as fh:
        lines = fh.readlines()
    defs = {}
    for number, line in enumerate(lines, start=1):
        m = DEF_RE.match(line)
        if m:
            defs.setdefault(m.group(1), number)
    corpus = []
    for root in ("Yapi", "LogicChecks"):
        for dirpath, _, files in os.walk(root):
            for name in files:
                if name.endswith(".swift"):
                    with open(os.path.join(dirpath, name), encoding="utf-8") as fh:
                        corpus.append(fh.read())
    text = "\n".join(corpus)
    out = []
    for name, number in sorted(defs.items(), key=lambda kv: kv[1]):
        # The definition itself is one hit; any second hit is a use.
        if len(re.findall(r"\b" + re.escape(name) + r"\b", text)) < 2:
            out.append((number, name))
    return out


def main():
    failures = 0
    if os.path.isdir("Yapi"):
        for number, name in unused_entries(PATH):
            failures += 1
            print(f"{PATH}:{number}: unused Copy entry: {name}")
    with open(PATH, encoding="utf-8") as fh:
        for number, line in enumerate(fh, start=1):
            code = line.split("//", 1)[0] if not line.lstrip().startswith("//") else ""
            for literal in LITERAL_RE.findall(code):
                for problem in problems_in(literal):
                    failures += 1
                    print(f"{PATH}:{number}: {problem}: \"{literal}\"")
    if failures:
        print(f"Copy rules: {failures} problem(s).")
        return 1
    print("Copy rules: all strings pass.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
