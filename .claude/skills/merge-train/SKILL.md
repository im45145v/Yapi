---
name: merge-train
description: How to merge several open Yapi PRs into yapi-v2 one at a time when they all touch LogicChecks, V2-NOTES and shared views. Use when more than one PR is waiting to merge.
---

# Merging a batch of PRs into yapi-v2

Almost every PR adds checks to `LogicChecks/main.swift`, a file to
`LogicChecks/run.sh` and a section to `docs/V2-NOTES.md`, so after each merge
the others conflict. Merge serially.

1. Check out each PR branch in its own worktree:
   `git worktree add ../wt-<name> <branch>`.
2. See where they stand: `scripts/agent/pr-status.sh 15 17 18`.
3. Merge only a PR whose checks are all green on a head that already contains
   the current `origin/yapi-v2` (`git merge-base --is-ancestor origin/yapi-v2 HEAD`).
   Use the REST API with the full sha:
   `gh api -X PUT repos/im45145v/Yapi/pulls/N/merge -f merge_method=merge -f sha=<40-char sha>`.
4. For every other open PR run `scripts/agent/update-branch.sh ../wt-<name>`.
   It merges `origin/yapi-v2` in (a merge commit, never a rebase or force
   push), resolves `run.sh`, `main.swift` and `V2-NOTES.md`, checks for left
   markers, a single `ALL PASSED`, `exit` last, no duplicate files or
   top-level names, then commits and pushes.
5. If it prints `UNHANDLED CONFLICT <file>`, resolve that file by hand (keep
   both features; read both sides), `git add` it and run the script again.
   For two new `extension Copy { ... }` blocks at the end of `Copy.swift` that
   share one closing brace, `python3 scripts/agent/close_extension.py <file>`
   does it. Then run `python3 scripts/copy_lint.py`.
6. Wait for CI on the updated heads (7 to 9 minutes), then go back to step 3.

Never merge PR #1 (yapi-v2 into main). Never force-push. Never skip a check
to get green.
