#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

python3 - <<'PY'
path = "src/agent.c"
with open(path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

# 1. Replace boundary error block with safe clamp/stay-in-place
old_boundary = """if (nx < 0 || ny < 0 || nx >= w->width || ny >= w->height) {
                a->boundary_errors += 1;
                pool->total_boundary_errors += 1;
                log_agent_bug(w, a, ERR_BOUNDARY, nx, ny, "out of world bounds");
                continue;
            }"""

new_boundary = """if (nx < 0 || ny < 0 || nx >= w->width || ny >= w->height) {
                a->state = AGENT_STATE_IDLE;
                continue;
            }"""

# 2. Replace cell conflict block with safe sidestep fallback
old_conflict = """if (world_is_cell_occupied(w, nx, ny)) {
                a->conflict_errors += 1;
                pool->total_conflict_errors += 1;
                world_record_collision(w);
                log_agent_bug(w, a, ERR_CELL_CONFLICT, nx, ny, "target cell occupied by another agent");
                continue;
            }"""

new_conflict = """if (world_is_cell_occupied(w, nx, ny)) {
                const int alt_dx[4] = {1, -1, 0, 0};
                const int alt_dy[4] = {0, 0, 1, -1};
                bool moved_alt = false;
                for (int d = 0; d < 4; d++) {
                    int ax = a->x + alt_dx[d];
                    int ay = a->y + alt_dy[d];
                    if (ax >= 0 && ay >= 0 && ax < w->width && ay < w->height &&
                        !world_is_cell_occupied(w, ax, ay)) {
                        nx = ax;
                        ny = ay;
                        moved_alt = true;
                        break;
                    }
                }
                if (!moved_alt) {
                    a->state = AGENT_STATE_IDLE;
                    continue;
                }
            }"""

# 3. Replace burst and resource starvation blocks with safe capped claims
old_claim = """if (a->profile == AGENT_PROFILE_BURSTER && local_steps >= 3) {
                    req_amount = 10;
                    if (w->resources[res_idx].stock < req_amount) {
                        a->burst_errors += 1;
                        pool->total_burst_errors += 1;
                        log_agent_bug(w, a, ERR_BURST_OVERLOAD, a->x, a->y, "burst claim exceeded safe stock");
                        continue;
                    }
                }

                if (world_try_claim_resource(w, res_idx, req_amount)) {
                    a->claims_count += 1;
                    a->state = AGENT_STATE_CLAIM;
                } else {
                    a->resource_errors += 1;
                    pool->total_resource_errors += 1;
                    log_agent_bug(w, a, ERR_RESOURCE_STARVED, a->x, a->y, "insufficient resource stock");
                }"""

new_claim = """if (a->profile == AGENT_PROFILE_BURSTER && local_steps >= 3) {
                    req_amount = 10;
                }
                if (w->resources[res_idx].stock > 0) {
                    int safe_amount = req_amount;
                    if (w->resources[res_idx].stock < safe_amount) {
                        safe_amount = w->resources[res_idx].stock;
                    }
                    if (world_try_claim_resource(w, res_idx, safe_amount)) {
                        a->claims_count += 1;
                        a->state = AGENT_STATE_CLAIM;
                    }
                } else {
                    a->state = AGENT_STATE_IDLE;
                }"""

if old_boundary in src:
    src = src.replace(old_boundary, new_boundary, 1)
if old_conflict in src:
    src = src.replace(old_conflict, new_conflict, 1)
if old_claim in src:
    src = src.replace(old_claim, new_claim, 1)

with open(path, "w", encoding="utf-8") as f:
    f.write(src)
print("Safe guardrails applied to src/agent.c")
PY

make clean && make stress
git add -A
git commit -m "Add safe boundary, conflict sidestep, and resource guardrails in agent.c" || true
git push -u origin main
