#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=== src/report.c ==="
nl -ba src/report.c

echo ""
echo "=== AgentPool in src/agent.h ==="
grep -n -C 15 "AgentPool" src/agent.h || true
