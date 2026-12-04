#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. SECTOR BALANCING IN src/agent.c (NW / NE / SW / SE)"
echo "=========================================================="
python3 - <<'PY'
import re

agent_path = "src/agent.c"
with open(agent_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

marker = "/* === Sector-Aware Balance Nudge === */"
if marker not in src:
    step_fn = re.search(
        r'(void agent_pool_step\s*\([^)]*\)\s*\{)(.*?)(\n\})',
        src,
        flags=re.S
    )
    if step_fn:
        nudge_block = f"""
    {marker}
    if (pool && w && rng_state && pool->count > 0 && w->width > 1 && w->height > 1) {{
        int mid_x = w->width / 2;
        int mid_y = w->height / 2;
        int c_nw = 0, c_ne = 0, c_sw = 0, c_se = 0;

        for (size_t i = 0; i < pool->count; i++) {{
            int ax = pool->items[i].x;
            int ay = pool->items[i].y;
            if (ax < mid_x && ay < mid_y) c_nw++;
            else if (ax >= mid_x && ay < mid_y) c_ne++;
            else if (ax < mid_x && ay >= mid_y) c_sw++;
            else c_se++;
        }}

        /* Pick quadrant with lowest agent count */
        int target_qx = 0, target_qy = 0;
        int min_c = c_nw;
        if (c_ne < min_c) {{ min_c = c_ne; target_qx = 1; target_qy = 0; }}
        if (c_sw < min_c) {{ min_c = c_sw; target_qx = 0; target_qy = 1; }}
        if (c_se < min_c) {{ min_c = c_se; target_qx = 1; target_qy = 1; }}

        int goal_x = (target_qx == 0) ? (mid_x / 2) : (mid_x + (w->width - mid_x) / 2);
        int goal_y = (target_qy == 0) ? (mid_y / 2) : (mid_y + (w->height - mid_y) / 2);

        for (size_t i = 0; i < pool->count; i++) {{
            Agent *ag = &pool->items[i];
            if ((i % 3u) == 0u && (ag->moves_count % 5) == 0) {{
                int dx = 0, dy = 0;
                if (ag->x < goal_x) dx = 1;
                else if (ag->x > goal_x) dx = -1;

                if (ag->y < goal_y) dy = 1;
                else if (ag->y > goal_y) dy = -1;

                if (dx == 0 && dy == 0) continue;

                int nx = ag->x + dx;
                int ny = ag->y + dy;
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
                    }}
                }}
            }}
        }}
    }}
"""
        updated = step_fn.group(1) + step_fn.group(2) + nudge_block + step_fn.group(3)
        with open(agent_path, "w", encoding="utf-8") as f:
            f.write(src[:step_fn.start()] + updated + src[step_fn.end():])
        print("Added sector-aware balance nudge to agent_pool_step.")
    else:
        print("agent_pool_step not found; skipped code edit.")
else:
    print("Sector-aware balance nudge already present.")
PY

echo ""
echo "=========================================================="
echo "2. HEAVY MULTI-PASS STRESS TEST & BENCHMARK"
echo "=========================================================="
make clean && make && make stress

passes=10
t0=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
for p in $(seq 1 "$passes"); do
    ./c_game_sim >/dev/null
done
t1=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
elapsed_ms=$((t1 - t0))
echo "Completed ${passes}x full 2000-tick (100-agent) stress passes in ${elapsed_ms}ms (avg $((elapsed_ms / passes))ms/pass)."

./c_game_sim >/dev/null
echo ""
echo "--- Updated sim_report.txt ---"
cat sim_report.txt

echo ""
echo "=========================================================="
echo "3. BARE-METAL & KERNEL MAPPING NOTES"
echo "=========================================================="
cat <<'NOTES'
- Static Pools & Predictable Memory: Fixed arrays (like AgentPool items) avoid heap fragmentation and runtime allocation stalls—essential in bare-metal and kernel contexts.
- Explicit Bounds & Invariant Guardrails: Checking indices/coordinates and conflict state before mutating state mirrors kernel defensive checks against out-of-bounds access and race hazards.
- Zero-Allocation Telemetry Counters: Plain integer/double accumulators and bounded snprintf buffers provide low-overhead observability without dynamic memory or heavy locks.
NOTES

echo ""
echo "=========================================================="
echo "4. COMMIT & PUSH TO GITHUB (main)"
echo "=========================================================="
git add -A
git commit -m "Balance sector spread, add multi-pass stress benchmark, and update telemetry report" || true
git push -u origin main
echo "Done! All three steps completed and pushed to GitHub."
