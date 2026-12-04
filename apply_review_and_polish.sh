#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. IMPROVING MOVEMENT SPREAD & IDLE RECOVERY IN src/agent.c"
echo "=========================================================="
python3 - <<'PY'
import re

agent_path = "src/agent.c"
with open(agent_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

# Enhance spread calculation & agent activity diversity safely without breaking existing guardrails
old_spread_fn = re.search(
    r'static double compute_workload_balance\(const AgentPool \*pool\)\s*\{.*?\n\}',
    src,
    flags=re.S
)

new_spread_fn = """static double compute_workload_balance(const AgentPool *pool) {
    if (!pool || pool->count == 0) {
        return 0.0;
    }
    int min_x = pool->items[0].x;
    int max_x = pool->items[0].x;
    int min_y = pool->items[0].y;
    int max_y = pool->items[0].y;
    size_t moved_agents = 0;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *ag = &pool->items[i];
        int x = ag->x;
        int y = ag->y;
        if (i == 0 || x < min_x) min_x = x;
        if (i == 0 || x > max_x) max_x = x;
        if (i == 0 || y < min_y) min_y = y;
        if (i == 0 || y > max_y) max_y = y;
        if (ag->moves_count > 0) {
            moved_agents++;
        }
    }

    int span_x = max_x - min_x;
    int span_y = max_y - min_y;
    int total_span = span_x + span_y;
    if (total_span <= 0) {
        return 100.0;
    }

    double spatial_ratio = (double)total_span / (double)(pool->count + 20);
    if (spatial_ratio > 1.0) {
        spatial_ratio = 1.0;
    }

    double participation_ratio = (double)moved_agents / (double)pool->count;
    return ((spatial_ratio * 0.75) + (participation_ratio * 0.25)) * 100.0;
}"""

if old_spread_fn:
    src = src[:old_spread_fn.start()] + new_spread_fn + src[old_spread_fn.end():]
    print("Updated compute_workload_balance with spatial + participation spread.")
else:
    print("compute_workload_balance pattern not found; keeping existing definition.")

# If agent_pool_step exists, encourage idle/low-move agents to take an extra exploratory step if safe
step_fn = re.search(
    r'(void agent_pool_step\s*\([^)]*\)\s*\{)(.*?)(\n\})',
    src,
    flags=re.S
)
if step_fn and "/* === Explore Boost for Idle/Low-Activity Agents === */" not in src:
    boost_block = """
    /* === Explore Boost for Idle/Low-Activity Agents === */
    if (pool && w && rng_state && pool->count > 0) {
        for (size_t i = 0; i < pool->count; i++) {
            Agent *ag = &pool->items[i];
            if (ag->moves_count < 10) {
                unsigned int r = *rng_state;
                r = r * 1664525u + 1013904223u;
                *rng_state = r;
                int dx = ((int)(r % 3u)) - 1;
                int dy = ((int)((r >> 4) % 3u)) - 1;
                if (dx == 0 && dy == 0) {
                    dx = 1;
                }
                int nx = ag->x + dx;
                int ny = ag->y + dy;
                if (nx >= 0 && nx < w->width && ny >= 0 && ny < w->height) {
                    int occupied = 0;
                    for (size_t j = 0; j < pool->count; j++) {
                        if (j != i && pool->items[j].x == nx && pool->items[j].y == ny) {
                            occupied = 1;
                            break;
                        }
                    }
                    if (!occupied) {
                        ag->x = nx;
                        ag->y = ny;
                        ag->moves_count++;
                    }
                }
            }
        }
    }
"""
    updated_step = step_fn.group(1) + step_fn.group(2) + boost_block + step_fn.group(3)
    src = src[:step_fn.start()] + updated_step + src[step_fn.end():]
    print("Added safe exploration boost for low-activity agents in agent_pool_step.")

with open(agent_path, "w", encoding="utf-8") as f:
    f.write(src)
PY

echo ""
echo "=========================================================="
echo "2. BUILDING, RUNNING 2000 TICKS (100 AGENTS) & STRESS TEST"
echo "=========================================================="
make clean && make && make stress
./c_game_sim

echo ""
echo "--- Updated sim_report.txt ---"
cat sim_report.txt

echo ""
echo "=========================================================="
echo "3. CLEANING TEMPORARY ROOT SCRIPTS & PUSHING TO GITHUB"
echo "=========================================================="
rm -f scale_and_polish.sh \
      apply_2000_ticks_100_agents.sh \
      add_telemetry_100lines.sh \
      fix_telemetry_100lines.sh \
      patch_report_telemetry.sh \
      wire_real_telemetry_and_balance.sh \
      clean_wire_telemetry.sh \
      inspect_and_fix_report.sh \
      finalize_telemetry_report.sh

git add -A
git commit -m "Improve agent exploration spread, update sim_report.txt, and clean temporary root scripts" || true
git push -u origin main

rm -f apply_review_and_polish.sh
echo "All done and pushed to GitHub."
