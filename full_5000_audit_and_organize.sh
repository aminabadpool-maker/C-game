#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. ORGANIZING HELPER SCRIPTS INTO scripts/"
echo "=========================================================="
mkdir -p scripts
for helper in run_heavy_suite.sh apply_safe_guards.sh run_2000_and_cleanup.sh fix_guards_and_scale.sh; do
    if [ -f "$helper" ]; then
        mv "$helper" "scripts/$helper"
        echo "Moved $helper -> scripts/$helper"
    fi
done

echo ""
echo "=========================================================="
echo "2. SCALING STRESS TEST TO 5000 TICKS & RUNNING SIMULATOR"
echo "=========================================================="
python3 - <<'PY'
p = "stress_test.c"
with open(p, "r", encoding="utf-8", errors="replace") as f:
    txt = f.read()

for old_t in ("const int ticks = 2000;", "const int ticks = 600;"):
    if old_t in txt:
        txt = txt.replace(old_t, "const int ticks = 5000;", 1)

with open(p, "w", encoding="utf-8") as f:
    f.write(txt)
print("Updated stress_test.c to 5000 ticks")
PY

make clean && make stress
./c_game_sim > sim_report.txt 2>&1 || true

echo ""
echo "=========================================================="
echo "3. AUDITING sim_report.txt & stress_summary.txt"
echo "=========================================================="
if [ -f stress_summary.txt ]; then
    echo "--- stress_summary.txt (head & tail) ---"
    head -n 20 stress_summary.txt
    echo "..."
    tail -n 10 stress_summary.txt
fi

if [ -f sim_report.txt ]; then
    echo ""
    echo "--- sim_report.txt (first 40 lines) ---"
    head -n 40 sim_report.txt
    echo "Total lines in sim_report.txt: $(wc -l < sim_report.txt)"
fi

echo ""
echo "=========================================================="
echo "4. COMMITTING & PUSHING TO GITHUB"
echo "=========================================================="
git add -A
git commit -m "Scale stress test to 5000 ticks, audit reports, and organize helper scripts" || true
git push -u origin main
echo "Done."
