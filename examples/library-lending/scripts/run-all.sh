#!/usr/bin/env bash
# Runs every step in order, checks each answer, and writes docs/transcript.md: every command the steps run,
# with its answer, secrets masked. Start from a clean slate with scripts/99-reset.sh --yes.
# Stops on the first step that fails (a step exits non-zero when any of its checks fail).
set -euo pipefail
cd "$(dirname "$0")/.."
export TRANSCRIPT=$PWD/docs/transcript.md

cat > "$TRANSCRIPT" <<EOT
# Transcript: every command, in the order the steps run it

Written by \`scripts/run-all.sh\` on $(date +%F). Each block is a command you can paste into a terminal, then
the answer (\`# ->\` the HTTP status and the start of the body). The server key, the database passwords and
the tokens are masked (\`\$SERVER_KEY\`, \`\$..._PASSWORD\`, \`\$..._TOKEN\`, \`\$TOKEN\`); the host ports are the
documented ones (3045, 3046 - this run really used 15045, 15046).

Checked on Minimal 0.69.2, Relay 0.2.4 and minimal-setup 0.3.0. How the instance was created:
\`commands.md\`.
EOT

for step in 02-model 03-serve 04-govern 05-logic 06-agents race-unguarded 09-go-live; do
  scripts/$step.sh
  echo
done
echo "transcript written to docs/transcript.md"
