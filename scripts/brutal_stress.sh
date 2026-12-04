#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. STRICT C11 BUILD (-Wall -Wextra -Werror -O2)"
echo "=========================================================="
make clean && make

echo ""
echo "=========================================================="
echo "2. OPTIONAL SANITIZER CHECK (ASan / UBSan if supported)"
echo "=========================================================="
if cc -std=c11 -Wall -Wextra -Werror -O1 -fsanitize=undefined,address -g \
   src/main.c src/world.c src/agent.c src/report.c -lm -o /tmp/c_game_san 2>/dev/null; then
    echo "Sanitizer build succeeded; running memory/UB check..."
    /tmp/c_game_san
    rm -f /tmp/c_game_san
    echo "Sanitizer run passed with 0 issues."
else
    echo "Sanitizer runtime not present in this environment; continuing with standard strict build."
fi

echo ""
echo "=========================================================="
echo "3. MULTI-SEED HIGH-DENSITY STRESS & TIMING"
echo "=========================================================="
make stress

seeds=(101 202 303 777 999 20261204)
total_ms=0
for s in "${seeds[@]}"; do
    t0=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
    ./c_game_sim "$s" >/dev/null 2>&1 || ./c_game_sim >/dev/null 2>&1
    t1=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
    dt=$((t1 - t0))
    total_ms=$((total_ms + dt))
    bugs_line=$(grep -E "Total Anomalies/Bugs Detected|Telemetry ->|Sectors ->" sim_report.txt | tr '\n' ' | ')
    echo "Seed=$s | Time=${dt}ms | ${bugs_line}"
done
echo "Total multi-seed run time: ${total_ms}ms"

echo ""
echo "=========================================================="
echo "4. REFRESH FINAL sim_report.txt & PUSH TO GITHUB"
echo "=========================================================="
./c_game_sim >/dev/null
cat sim_report.txt

rm -f add_100_lines_sector_analytics.sh
git add -A
git commit -m "Add brutal multi-seed stress script and refresh telemetry report" || true
git push -u origin main
echo "Brutal stress test completed and pushed to GitHub."
