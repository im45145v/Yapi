---
name: yapi-feature
description: Use when adding or changing a feature in Yapi (the ADHD-friendly macOS menu bar planner). Walks through branching, where code goes, LogicChecks, copy, notes, the PR into yapi-v2 and CI.
---

# Adding a feature to Yapi

1. **Branch.** `git fetch && git switch -c yapi-v2-<topic> origin/yapi-v2`.
   PRs go into `yapi-v2`. Never into `main`, and never touch PR #1.
2. **Check the idea against `CLAUDE.md`.** It must lower the cost of
   starting, make time visible, or bring something back into view, and add no
   guilt, no surprise window and no network.
3. **Split pure logic from UI.**
   - Logic: a new Foundation-only file under `Yapi/Core/<Area>/`. No SwiftUI,
     AppKit, SwiftData or Carbon imports, so it can run in LogicChecks.
   - UI: `Yapi/Features/<Area>/`. Strings go in `Yapi/DesignSystem/Copy.swift`.
   - Settings toggles use `@AppStorage("yapi.<area>.<name>")`. New behaviour
     that interrupts the user starts off.
   - SwiftData: only add properties with default values.
4. **LogicChecks.** Add the logic file to the swiftc line in
   `LogicChecks/run.sh` (before `TZ=`). Add checks in `LogicChecks/main.swift`
   above the final print, using a fresh two or three letter prefix for every
   top-level name. Cover edge cases: midnight, time zones (checks run with
   `TZ=Asia/Kolkata`), empty input, very long gaps.
5. **Copy lint.** `python3 scripts/copy_lint.py` must pass.
6. **Notes.** Append a dated section to `docs/V2-NOTES.md`: what changed, and
   a "Check on a Mac" list of clicks.
7. **Review.** Run the `adhd-ux-reviewer` agent on the diff and fix blockers.
8. **Commit and PR.** Commit with the co-author line your tool asks for, push,
   open a PR into `yapi-v2` with Before, After, How and Check on a Mac.
9. **CI.** Wait for LogicChecks (Linux), Xcode build (macOS) and Copy rules.
   On failure use the `ci-fixer` agent. Merge only when all are green and the
   owner allows merging.

Several open PRs all touch `run.sh`, `main.swift` and `V2-NOTES.md`. After
another PR merges, merge `origin/yapi-v2` into your branch (no rebase, no
force-push), keep both sides of those three files, and let CI run again.
