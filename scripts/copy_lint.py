#!/usr/bin/env python3
"""Checks every user-facing string in Yapi/DesignSystem/Copy.swift against
the tone rules written at the top of that file.

Fails on: em or en dashes, exclamation marks, emoji, and the words the file
says never to use. Prints file:line for each problem. Run from the repo root:
    python3 scripts/copy_lint.py [path/to/Copy.swift]
"""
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


def main():
    failures = 0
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
