#!/usr/bin/env bash
# Prepare a single-parent source snapshot. No refs, workflows or releases are pushed here.
set -euo pipefail

upstream=$(git rev-parse --verify "${1:?upstream commit required}^{commit}")
downstream=$(git rev-parse --verify HEAD)
base=$(git log --first-parent --format='%(trailers:key=Upstream-Source-SHA,valueonly)' HEAD | awk 'NF && !seen++')
if [[ -z "$base" ]]; then
  base=$(git merge-base "$downstream" "$upstream")
fi
[[ "$base" =~ ^[0-9a-f]{40}$ ]] && git merge-base --is-ancestor "$base" "$upstream" ||
  { echo 'Recorded upstream baseline is no longer an ancestor; review required.' >&2; exit 1; }
if [[ "$base" == "$upstream" ]]; then
  printf '%s\n' "$downstream"
  exit
fi

# Construct a synthetic upstream parent that has exactly the old workflow tree.
# Merge against that parent without checking out or executing upstream code.
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
filtered=$(
  export GIT_INDEX_FILE="$temp/index"
  git -c core.sparseCheckout=false read-tree "$upstream"
  git -c core.sparseCheckout=false restore --source="$base" --staged -- .github/workflows/
  git write-tree
)
incoming=$(git commit-tree "$filtered" -p "$base" -m "Filter upstream workflow directory")
if ! git -c merge.renames=false merge-tree --write-tree --merge-base="$base" "$downstream" "$incoming" >"$temp/result"; then
  tail -n +2 "$temp/result" >&2
  echo 'Source conflict: no branch was updated.' >&2
  exit 1
fi
IFS= read -r merged <"$temp/result"
git diff --quiet "$downstream" "$merged" -- .github/workflows/ ||
  { echo 'Workflow directory changed unexpectedly.' >&2; exit 1; }
git commit-tree "$merged" -p "$downstream" -m "Sync upstream source ${upstream:0:12}" -m "Upstream-Source-SHA: $upstream"
