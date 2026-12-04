#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=== 1. Inspecting sim_report.txt & stress_summary.txt ==="
if [ -f sim_report.txt ]; then
    echo "--- sim_report.txt ---"
    cat sim_report.txt
fi
if [ -f stress_summary.txt ]; then
    echo "--- stress_summary.txt ---"
    cat stress_summary.txt
fi

echo ""
echo "=== 2. Running 2000-Tick Endurance Stress Test ==="
python3 - <<'PY'
p = "stress_test.c"
with open(p, "r", encoding="utf-8", errors="replace") as f:
    txt = f.read()

if "const int ticks = 600;" in txt:
    txt = txt.replace("const int ticks = 600;", "const int ticks = 2000;", 1)
    with open(p, "w", encoding="utf-8") as f:
        f.write(txt)
PY

make clean && make stress

echo ""
echo "=== 3. Cleaning .bak files and pushing to GitHub ==="
rm -f src/agent.c.bak src/world.c.bak
git add -A
git commit -m "Run 2000-tick endurance stress test, inspect reports, and clean .bak files" || true
git push -u origin main
