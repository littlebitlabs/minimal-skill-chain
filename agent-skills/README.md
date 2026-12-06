# The chain for your agent — one adapter, every agent's format

The ten skills in `.claude/skills/` are the procedure; they are plain Markdown, so any coding agent
that can read files and run shell commands can follow them. The files here are the **adapter** that
tells yours where the procedure lives and which rules are not optional — every one is rendered from
[minimal-chain-SKILL.md](minimal-chain-SKILL.md) by `scripts/render-agent-skills.sh` (same pattern as
minimal-pitstop's `agent-skills/`). Copy your agent's file into your clone of this repository at the
path it loads; most of these are dotfiles — Finder and plain `ls` hide them (`Cmd+Shift+.` in Finder,
`ls -la` in a shell).

| Agent | Save as (in this repository's clone) | File here |
|---|---|---|
| Claude Code | nothing to copy — the real skills are already at `.claude/skills/`; invoke `minimal-orchestrator` | — |
| Cursor | `.cursor/rules/minimal-chain.mdc` | `cursor-minimal-chain.mdc` |
| GitHub Copilot | `.github/copilot-instructions.md` | `github-copilot-copilot-instructions.md` |
| Windsurf / Devin Desktop | `.windsurfrules` | `windsurf-windsurfrules` |
| Cline | `.clinerules` | `cline-clinerules` |
| RooCode | `.roo/rules/minimal-chain.md` | `roocode-minimal-chain.md` |
| Aider | `CONVENTIONS.md` + `.aider.conf.yml` | `aider-CONVENTIONS.md` + `aider-aider.conf.yml` |
| OpenCode | `AGENTS.md` | `opencode-AGENTS.md` |
| Codex | `AGENTS.md` (also reads a CLAUDE.md if present) | `codex-AGENTS.md` |
| Hermes | `SKILL.md` | `hermes-SKILL.md` (byte-identical to the canonical) |
| JetBrains Junie | `.junie/guidelines.md` | `jetbrains-junie-guidelines.md` |
| Google Antigravity | `skills/minimal-chain.md` (format still evolving) | `antigravity-minimal-chain.md` |
| Kiro (AWS) | `.kiro/steering/minimal-chain.md` | `kiro-minimal-chain.md` |

If your agent is not listed: any of the plain-markdown variants works as a paste-ready brief.

`SHA256SUMS` lists the sha256 of each rendered file; check one with
`grep ' <name>$' SHA256SUMS | shasum -a 256 -c -` (Linux: `sha256sum -c -`).

To change the adapter: edit `minimal-chain-SKILL.md`, run `scripts/render-agent-skills.sh`, commit
the lot. Never edit a rendered file by hand — the generated header says so for a reason.
