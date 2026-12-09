#!/usr/bin/env bash
# Publishes the current HEAD of this (private) repository into a clone of the PUBLIC repository
# as one snapshot commit. The public repository carries its own history, so nothing from this
# repo's history ever goes public — and the RULES for what stays private live in ONE place:
# the export-ignore lines of .gitattributes. `git archive` drops those paths itself; this
# script only verifies and refuses to run without the rules (fail closed). It also runs
# scripts/check-release.py first and refuses to sync while that check fails.
#
#   usage: scripts/sync-public.sh <path-to-public-clone> [commit message]
#
# The public clone keeps its .git; every exported file of this repo's HEAD replaces the rest.
# Review `git show` in the clone, then push it yourself.
set -euo pipefail
cd "$(dirname "$0")/.."

DEST=${1:?usage: scripts/sync-public.sh <path-to-public-clone> [commit message]}
[ -d "$DEST/.git" ] || { echo "not a git clone: $DEST" >&2; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "working tree dirty — commit first" >&2; exit 1; }

# Fail closed: the rules must exist in HEAD and name the development logs at least.
RULES=$(git show HEAD:.gitattributes 2>/dev/null | awk '$2 == "export-ignore" {print $1}') || true
printf '%s\n' "$RULES" | grep -qx 'PLAN.md'   || { echo "ABORT: .gitattributes in HEAD does not export-ignore PLAN.md — the sync rules are missing" >&2; exit 1; }
printf '%s\n' "$RULES" | grep -qx 'MEMORY.md' || { echo "ABORT: .gitattributes in HEAD does not export-ignore MEMORY.md — the sync rules are missing" >&2; exit 1; }

# The release check: no reference to an older version, nothing generated out of date. Fail closed here too.
python3 scripts/check-release.py || { echo "ABORT: the release check failed — fix it, commit, then sync" >&2; exit 1; }

VERSION=$(cat VERSION)
MSG=${2:-"release: v$VERSION"}

# Export the tracked tree of HEAD (never the working folder: .state/, clones etc. stay behind).
# git archive drops every export-ignore path on its own; the loop below double-checks it did.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
git archive HEAD | tar -x -C "$TMP"
while IFS= read -r rule; do
  [ -n "$rule" ] || continue
  if [ -e "$TMP/$rule" ] || compgen -G "$TMP/$rule" > /dev/null; then
    echo "ABORT: '$rule' is export-ignored but present in the export — not syncing" >&2; exit 1
  fi
done <<< "$RULES"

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
