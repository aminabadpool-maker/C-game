#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

python3 - <<'PY'
# 1. Set total_ticks = 2000 in src/main.c
main_path = "src/main.c"
with open(main_path, "r", encoding="utf-8", errors="replace") as f:
    main_src = f.read()

assert "int total_ticks = 300;" in main_src, "total_ticks = 300 not found in src/main.c"
main_src = main_src.replace("int total_ticks = 300;", "int total_ticks = 2000;", 1)
with open(main_path, "w", encoding="utf-8") as f:
    f.write(main_src)
print("Updated total_ticks to 2000 in src/main.c")

# 2. Ensure MAX_AGENTS is 100 in src/agent.h
agent_hdr = "src/agent.h"
with open(agent_hdr, "r", encoding="utf-8", errors="replace") as f:
    hdr_src = f.read()

import re
if re.search(r'#define\s+MAX_AGENTS\s+\d+', hdr_src):
    hdr_src = re.sub(r'(#define\s+MAX_AGENTS\s+)\d+', r'\g<1>100', hdr_src, count=1)
    with open(agent_hdr, "w", encoding="utf-8") as f:
        f.write(hdr_src)
    print("Set MAX_AGENTS to 100 in src/agent.h")
else:
    print("MAX_AGENTS macro not found as #define; keeping existing definition")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- New sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Set default simulation to 2000 ticks and 100 agents and update sim_report.txt" || true
git push -u origin main
