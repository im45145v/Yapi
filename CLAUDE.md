# Yapi: notes for coding agents

Yapi is a calm, ADHD-friendly planner that lives in the macOS menu bar. It is
built with Swift, SwiftUI and SwiftData, for macOS 14 and later. Read this file
before changing anything, then `README.md` and `Yapi/docs/research.md`.

## What it is solving

People with ADHD lose track of time (time blindness), forget what leaves their
sight (things out of view stop existing), struggle to start (activation
energy), and are worn down by guilt when an app keeps score. Yapi answers each
one directly:

| Problem | Yapi's answer |
| --- | --- |
| Time blindness | One vertical day with a Now line, draining bars, "25m left" in the menu bar |
| Out of sight, out of mind | The menu bar shows the one current or next thing; Welcome back brings tasks back |
| Starting is hard | Capture in two seconds, tiny next step, 10 minute starts, solo body doubling |
| Shame and guilt | No streaks, no red, no "overdue", the pet never decays, coming back counts as progress |
| Privacy | Everything stays on this Mac; on-device AI only; patterns are opt-in |

When in doubt, ask: does this lower the cost of starting, make time visible,
or bring something back into view, without adding guilt or a decision?

## Rules from Ashish (the owner). Do not break these

- Local-first. On-device AI only (Apple Foundation Models). No API keys, no network calls for core features.
- The menu bar stays compact. The main window never opens by itself.
- Capture never sends email.
- Never delete his stored tasks. Migrations must be lightweight (new properties get defaults).
- Never merge PR #1 (yapi-v2 into main). Feature PRs go into `yapi-v2`.
- No microphone access unless he presses the mic. Never unlock the Mac.
- No launchd, no sudo, no `osascript`, no System Events.
- No streaks, no shame, no counters of what was missed. The pet never decays.
- UI copy: no em or en dashes, no exclamation marks, no emoji, none of the words listed at the top of `Copy.swift`. CI enforces this with `scripts/copy_lint.py`, which also fails on unused Copy entries and on words passed straight to Text, Button, Label, help or accessibility labels outside `Copy.swift`. Put every user-facing word in `Copy.swift`.
- Never force-push. Never skip or weaken a check to get green.

## Layout

- `Yapi/App`: YapiApp scenes, AppDelegate (Carbon hotkey, capture panel), AppState.
- `Yapi/Features/<Area>`: SwiftUI views per area (Capture, MenuBar, Main, Timeline, Return, Focus, Companion, Journal, Insights, Habits, Calendar, Methods, List, Settings).
- `Yapi/Core/<Area>`: models and logic. Pure logic files import Foundation only.
- `Yapi/DesignSystem/Copy.swift`: every user-facing string. Add strings here, never inline.
- `docs/V2-NOTES.md`: a dated section per change, with what still needs checking on a Mac.
- The Xcode project uses synchronized folders. New files under `Yapi/` join the target by themselves. Do not edit `project.pbxproj`.

## How to check your work

There may be no Mac where you run. Two things stand in for one:

1. `bash LogicChecks/run.sh` compiles the Foundation-only logic with plain
   `swiftc` and runs `LogicChecks/main.swift`. It must print `ALL PASSED`.
   - Put new pure logic in its own Foundation-only file and add it to the one
     swiftc line in `run.sh`, before the `TZ=` line.
   - Add checks above the final `print(failures == 0 ...` line with
     `check(condition, "message")`.
   - Top-level names in `main.swift` must be unique. Give each feature a short
     prefix (existing ones include `ret`, `dur`, `fc`, `tlm`, `pet`, `cue`, `cev`, `hk`).
   - Linux lacks some Foundation pieces (CoreFoundation type checks,
     NSDataDetector). Guard those with `#if canImport(Darwin)`.
2. GitHub Actions (`.github/workflows/checks.yml`) runs LogicChecks on Linux,
   then on macOS with the newest Xcode, builds the app unsigned, and runs the
   copy lint. Read a failed job with
   `gh api repos/im45145v/Yapi/actions/jobs/<job id>/logs | grep -E "error:|FAIL"`.

A green build proves it compiles, not that it feels right. Every PR body ends
with a "Check on a Mac" list of the clicks a person should try.

## Agents and skills in this repo

- `.claude/agents/adhd-ux-reviewer.md`: reviews a diff against the principles above. Use it before opening a PR that touches UI or copy.
- `.claude/agents/ci-fixer.md`: reads failed Checks logs and makes the smallest fix.
- `.claude/skills/yapi-feature/SKILL.md`: the step-by-step for adding a feature end to end.
- `.claude/agents/integration-reviewer.md`: read-only bug review of a batch of merges, for bugs between features.
- `.claude/agents/runtime-safety-reviewer.md`: read-only hunt for crashes CI cannot see (predicates, deleted models, threading).
- `.claude/skills/swiftdata-safety/SKILL.md`: rules for models, predicates, held references and wipes.
- `.claude/skills/merge-train/SKILL.md`: merging several PRs into yapi-v2 one at a time.
- `scripts/agent/`: `pr-status.sh` (checks per PR) and `update-branch.sh` (bring yapi-v2 into a PR branch and resolve the usual conflicts).
- `docs/MAC-CHECKS.md`: the clicks to try on a Mac, newest behaviour only.
