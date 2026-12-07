#!/usr/bin/env bash
# Every step in order, stopping on the first failure, writing docs/transcript.md.
# Start from a clean slate with scripts/99-reset.sh --yes.
set -euo pipefail
cd "$(dirname "$0")/.."
export TRANSCRIPT=$PWD/docs/transcript.md

cat > "$TRANSCRIPT" <<EOT
# Transcript: every command, in the order the steps run it

Written by \`scripts/run-all.sh\` on $(date +%F). Each block is a command, then the answer (\`# ->\` the HTTP
status and the start of the body). The server key, passwords and tokens are masked (\`\$SERVER_KEY\`,
\`\$..._PASSWORD\`, \`\$..._TOKEN\`, \`\$TOKEN\`); the host ports are shown as 3045 and 3046 (this run used
15145 and 15146). Minimal 0.69.2, Relay 0.2.4. How the instance was created: \`commands.md\`.
EOT

for step in 02-model 03-serve 04-govern 05-logic 06-agents race-unguarded 09-go-live; do
  scripts/$step.sh
  echo
done
echo "transcript written to docs/transcript.md"
