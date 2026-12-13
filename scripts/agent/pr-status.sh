#!/bin/bash
# Usage: scripts/agent/pr-status.sh 12 13 ...  Prints head sha, mergeable state and check results.
for n in "$@"; do
  sha=$(gh api repos/im45145v/Yapi/pulls/$n --jq .head.sha)
  echo "#$n ${sha:0:7} $(gh api repos/im45145v/Yapi/pulls/$n --jq .mergeable_state) $(gh api repos/im45145v/Yapi/commits/$sha/check-runs --jq '[.check_runs[] | "\(.name|split(" ")[0]):\(.conclusion // .status)"] | join(" ")')"
done
