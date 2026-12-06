#!/usr/bin/env bash
# Renders agent-skills/minimal-chain-SKILL.md (the canonical adapter) into every agent's native
# format, same envelopes as minimal-pitstop's agent-skills/. Run from anywhere; writes into
# agent-skills/ and refreshes SHA256SUMS. Edit the canonical file, never the rendered ones.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=agent-skills/minimal-chain-SKILL.md
VERSION=$(cat VERSION)
GEN="<!-- generated from minimal-chain-SKILL.md v$VERSION by scripts/render-agent-skills.sh — do not edit by hand -->"

NAME=$(sed -n 's/^name: //p' "$SRC" | head -1)
DESC=$(sed -n 's/^description: //p' "$SRC" | head -1)
# body = everything after the closing --- of the frontmatter
BODY=$(awk 'f>1; /^---$/{f++}' "$SRC")

plain() {  # gen-comment, # name, > description, body
  { echo "$GEN"; echo; echo "# $NAME"; echo; echo "> $DESC"; echo; echo "$BODY"; } > "agent-skills/$1"
}

cd agent-skills

# Hermes: byte-identical to the canonical skill (frontmatter included)
cp minimal-chain-SKILL.md hermes-SKILL.md

# Cursor: .mdc frontmatter, then the generated comment, then the body
{ printf -- '---\ndescription: %s\nglobs: ["backend-plan.yaml", ".claude/skills/**"]\nalwaysApply: false\n---\n%s\n\n%s\n' \
  "$DESC" "$GEN" "$BODY"; } > cursor-minimal-chain.mdc

# RooCode: description frontmatter, generated comment, body
{ printf -- '---\ndescription: %s\n---\n%s\n\n%s\n' "$DESC" "$GEN" "$BODY"; } > roocode-minimal-chain.md

# Windsurf: hash-style comment, one plain "name — description" line, body
{ printf '# %s\n\n%s — %s\n\n%s\n' \
  "generated from minimal-chain-SKILL.md v$VERSION by scripts/render-agent-skills.sh — do not edit by hand" \
  "$NAME" "$DESC" "$BODY"; } > windsurf-windsurfrules

cd ..
# The plain-markdown family: generated comment + title + blockquoted description + body
for out in codex-AGENTS.md opencode-AGENTS.md aider-CONVENTIONS.md antigravity-minimal-chain.md \
           cline-clinerules github-copilot-copilot-instructions.md jetbrains-junie-guidelines.md \
           kiro-minimal-chain.md; do
  plain "$out"
done

# Aider also reads a conf that points at CONVENTIONS.md
{ echo "# generated from minimal-chain-SKILL.md v$VERSION by scripts/render-agent-skills.sh — do not edit by hand"
  echo "read: CONVENTIONS.md"; } > agent-skills/aider-aider.conf.yml

cd agent-skills
shasum -a 256 minimal-chain-SKILL.md hermes-SKILL.md cursor-minimal-chain.mdc roocode-minimal-chain.md \
  windsurf-windsurfrules codex-AGENTS.md opencode-AGENTS.md aider-CONVENTIONS.md aider-aider.conf.yml \
  antigravity-minimal-chain.md cline-clinerules github-copilot-copilot-instructions.md \
  jetbrains-junie-guidelines.md kiro-minimal-chain.md > SHA256SUMS
echo "rendered $(grep -c . SHA256SUMS) files into agent-skills/ (v$VERSION)"
