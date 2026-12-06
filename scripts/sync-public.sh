#!/usr/bin/env bash
# Publishes the current HEAD of this (private) repository into a clone of the PUBLIC repository
# as one snapshot commit. The public repository carries its own history, so nothing from this
# repo's history — and none of the files below — ever goes public.
#
#   usage: scripts/sync-public.sh <path-to-public-clone> [commit message]
#
# The public clone keeps its .git; every tracked file of this repo's HEAD replaces the rest,
# minus the private files. Review `git show` in the clone, then push it yourself.
set -euo pipefail
cd "$(dirname "$0")/.."

PRIVATE_FILES=(PLAN.md MEMORY.md)   # development logs: never public

DEST=${1:?usage: scripts/sync-public.sh <path-to-public-clone> [commit message]}
[ -d "$DEST/.git" ] || { echo "not a git clone: $DEST" >&2; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "working tree dirty — commit first" >&2; exit 1; }

VERSION=$(cat VERSION)
MSG=${2:-"release: v$VERSION"}

# Export the tracked tree of HEAD (never the working folder: .state/, clones etc. stay behind).
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git archive HEAD | tar -x -C "$TMP"
for f in "${PRIVATE_FILES[@]}"; do rm -f "$TMP/$f"; done

# Replace the public tree with the export; deletions carry over.
find "$DEST" -mindepth 1 -maxdepth 1 -not -name .git -exec rm -rf {} +
cp -R "$TMP"/. "$DEST"/
git -C "$DEST" add -A
if git -C "$DEST" diff --cached --quiet; then
  echo "public clone already matches v$VERSION — nothing to commit"
else
  git -C "$DEST" commit -m "$MSG"
  echo "committed in $DEST — review 'git show --stat' there, then push"
fi
