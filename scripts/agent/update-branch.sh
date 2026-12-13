#!/bin/bash
# Bring origin/yapi-v2 into the branch checked out at $1 (a worktree path),
# resolve the usual LogicChecks and V2-NOTES conflicts, verify, commit and push.
# Never force-pushes. Exits non-zero on any conflict it cannot resolve.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$1"
git fetch -q origin
git pull -q --ff-only || true
git merge --no-edit origin/yapi-v2 >/dev/null 2>&1 || true
for f in $(git diff --name-only --diff-filter=U); do
  case "$f" in
    LogicChecks/run.sh) python3 "$HERE/resolve_runsh.py" "$f";;
    LogicChecks/main.swift|docs/V2-NOTES.md) python3 "$HERE/resolve_union.py" "$f";;
    *) echo "UNHANDLED CONFLICT $f"; exit 2;;
  esac
done
if grep -rln "^<<<<<<<\|^>>>>>>>" LogicChecks docs Yapi .github 2>/dev/null; then echo "MARKERS LEFT"; exit 3; fi
bash -n LogicChecks/run.sh
[ "$(grep -c 'ALL PASSED' LogicChecks/main.swift)" = 1 ] || { echo "PRINT DUP"; exit 4; }
tail -1 LogicChecks/main.swift | grep -q '^exit(' || { echo "EXIT NOT LAST"; exit 5; }
d=$(grep -o '\$R/[A-Za-z/]*\.swift' LogicChecks/run.sh | sort | uniq -d); [ -z "$d" ] || { echo "DUP FILES $d"; exit 6; }
dn=$(grep -oE "^(let|var|func) [A-Za-z_][A-Za-z0-9_]*" LogicChecks/main.swift | awk '{print $2}' | sort | uniq -d); [ -z "$dn" ] || { echo "DUP NAMES $dn"; exit 7; }
git add -A
git diff --cached --quiet || git commit -q --no-edit
git push -q 2>&1 | grep -v "^remote:" || true
git log --oneline -1
