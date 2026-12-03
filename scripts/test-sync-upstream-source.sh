#!/usr/bin/env bash
set -euo pipefail
script=$(cd "$(dirname "$0")" && pwd)/sync-upstream-source.sh
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
cd "$temp"
git init -q
git config user.name Test
git config user.email test@example.invalid
mkdir -p .github/workflows
echo original > .github/workflows/shared.yml
echo base > common
git add .; git commit -qm base; base=$(git rev-parse HEAD)
git switch -qc upstream
echo upstream > .github/workflows/shared.yml
echo extra > .github/workflows/new.yml
echo new-source > source
git add .; git commit -qm upstream; incoming=$(git rev-parse HEAD)
git switch -qc downstream "$base"
echo local > .github/workflows/shared.yml
echo fork > local
git add .; git commit -qm downstream; old=$(git rev-parse HEAD)
next=$(bash "$script" "$incoming")
test "$(git show "$next:.github/workflows/shared.yml")" = local
test "$(git show "$next:source")" = new-source
test "$(git show "$next:local")" = fork
if git cat-file -e "$next:.github/workflows/new.yml" 2>/dev/null; then exit 1; fi
test "$(git rev-parse "$next^")" = "$old"
git reset --hard "$next" >/dev/null
test "$(bash "$script" "$incoming")" = "$next"
git switch -q upstream
echo upstream > common
git add common; git commit -qm conflict; clash=$(git rev-parse HEAD)
git switch -q downstream
echo local > common
git add common; git commit -qm conflict; old=$(git rev-parse HEAD)
if bash "$script" "$clash" >stdout 2>stderr; then exit 1; fi
grep -q 'Source conflict' stderr
test "$(git rev-parse HEAD)" = "$old"
echo 'Source-only sync tests passed.'
