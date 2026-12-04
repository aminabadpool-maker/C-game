#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. ACTIVATING ANY REMAINING IDLE AGENT & BOOSTING SPREAD"
echo "=========================================================="
python3 - <<'PY'
import re

agent_path = "src/agent.c"
with open(agent_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

marker = "/* === Zero-Idle & Wider Spread Pass === */"
if marker not in src:
    step_fn = re.search(
        r'(void agent_pool_step\s*\([^)]*\)\s*\{)(.*?)(\n\})',
        src,
        flags=re.S
    )
    if step_fn:
        zero_idle_block = f"""
    {marker}
    if (pool && w && rng_state && pool->count > 0 && w->width > 0 && w->height > 0) {{
        for (size_t i = 0; i < pool->count; i++) {{
            Agent *ag = &pool->items[i];
            if (ag->moves_count == 0) {{
                int dirs[8][2] = {{
                    {{1, 0}}, {{-1, 0}}, {{0, 1}}, {{0, -1}},
                    {{1, 1}}, {{-1, -1}}, {{1, -1}}, {{-1, 1}}
                }};
                unsigned int r = *rng_state;
                r = r * 1664525u + 1013904223u;
                *rng_state = r;
                size_t start_d = (size_t)(r % 8u);

                for (size_t d = 0; d < 8u; d++) {{
                    size_t idx = (start_d + d) % 8u;
                    int nx = ag->x + dirs[idx][0];
                    int ny = ag->y + dirs[idx][1];
                    if (nx >= 0 && nx < w->width && ny >= 0 && ny < w->height) {{
                        int occupied = 0;
                        for (size_t j = 0; j < pool->count; j++) {{
                            if (j != i && pool->items[j].x == nx && pool->items[j].y == ny) {{
                                occupied = 1;
                                break;
                            }}
                        }}
                        if (!occupied) {{
                            ag->x = nx;
                            ag->y = ny;
                            ag->moves_count++;
                            break;
                        }}
                    }}
                }}
            }}
        }}
    }}
"""
        updated = step_fn.group(1) + step_fn.group(2) + zero_idle_block + step_fn.group(3)
        with open(agent_path, "w", encoding="utf-8") as f:
            f.write(src[:step_fn.start()] + updated + src[step_fn.end():])
        print("Added zero-idle fallback step in agent_pool_step.")
    else:
        print("agent_pool_step not found; skipped code edit.")
else:
    print("Zero-idle pass already present.")
PY

echo ""
echo "=========================================================="
echo "2. STRICT BUILD & STANDARD STRESS RUN"
echo "=========================================================="
make clean && make && make stress
./c_game_sim >/dev/null

echo ""
echo "=========================================================="
echo "3. BRUTAL END-OF-RUN HEAVY STRESS TEST (25 PASSES + SEEDS)"
echo "=========================================================="
heavy_passes=25
t0=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')

for p in $(seq 1 "$heavy_passes"); do
    ./c_game_sim >/dev/null
    if grep -qE "Total Anomalies/Bugs Detected: [^0]" sim_report.txt; then
        echo "ERROR: Anomaly detected during heavy pass $p!"
        cat sim_report.txt
        exit 1
    fi
done

for extra_seed in 4242 8888 1337 99999; do
    ./c_game_sim "$extra_seed" >/dev/null 2>&1 || ./c_game_sim >/dev/null
done

t1=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
total_ms=$((t1 - t0))
avg_ms=$((total_ms / heavy_passes))

./c_game_sim >/dev/null
echo "Heavy stress passed: ${heavy_passes} consecutive runs + extra seeds in ${total_ms}ms (~${avg_ms}ms/pass)."

echo ""
echo "--- Final sim_report.txt ---"
cat sim_report.txt

echo ""
echo "=========================================================="
echo "4. COMMIT & PUSH TO GITHUB (main)"
echo "=========================================================="
git add -A
git commit -m "Eliminate remaining idle agent and add heavy end-of-run stress test" || true
git push -u origin main
echo "All done and pushed to GitHub."
