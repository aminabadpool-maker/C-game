#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1 & 2. UPDATING TICKS (2000) & AGENT COUNT (100)"
echo "=========================================================="
python3 - <<'PY'
import re

for path in ("src/main.c", "stress_test.c"):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        src = f.read()

    # Scale agent count up to 100 where defined as constants/literals
    src = re.sub(r'(\bagent_count\s*=\s*)50\b', r'\g<1>100', src)
    src = re.sub(r'(\bAGENTS\s+)50\b', r'\g<1>100', src)

    # Scale tick count to 2000 for direct/stress runs
    src = re.sub(r'(\bticks\s*=\s*)(?:300|600|5000)\b', r'\g<1>2000', src)
    src = re.sub(r'(\bTICKS\s+)300\b', r'\g<1>2000', src)

    with open(path, "w", encoding="utf-8") as f:
        f.write(src)
    print(f"Updated {path}")
PY

make clean && make stress
./c_game_sim > sim_report.txt 2>&1 || true

echo ""
echo "--- Updated sim_report.txt ---"
cat sim_report.txt

echo ""
echo "=========================================================="
echo "3. CLEANING OLD HELPER SCRIPTS IN scripts/ & PUSHING"
echo "=========================================================="
if [ -d scripts ]; then
    rm -f scripts/run_heavy_suite.sh \
          scripts/apply_safe_guards.sh \
          scripts/run_2000_and_cleanup.sh \
          scripts/fix_guards_and_scale.sh
    rmdir scripts 2>/dev/null || true
fi

git add -A
git commit -m "Scale to 100 agents and 2000 ticks, update report, and clean old helper scripts" || true
git push -u origin main
echo "Done."
