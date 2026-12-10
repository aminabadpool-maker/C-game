#include "agent.h"
#include "bm_sim_events.h"
#include <stdio.h>

static unsigned int agent_rng_next(unsigned int *state) {
    *state = (*state * 1664525u) + 1013904223u;
    return *state;
}

static void record_agent_error(Agent *a, AgentPool *pool, World *w, int tick, AgentErrorType err, int ex, int ey) {
    if (!a || !pool) {
        return;
    }
    a->state = AGENT_STATE_ERROR;
    a->last_error_tick = tick;
    a->last_error_type = err;

    if (err == ERR_BOUNDARY) {
        a->boundary_errors += 1;
        pool->total_boundary_errors += 1;
        if (w) {
            bm_sim_record_event(&w->event_pool, BM_EVT_BOUNDARY, tick, ex, ey, (uint32_t)a->boundary_errors);
        }
    } else if (err == ERR_RESOURCE_STARVED) {
        a->resource_errors += 1;
        pool->total_resource_errors += 1;
        if (w) {
            bm_sim_record_event(&w->event_pool, BM_EVT_RESOURCE, tick, ex, ey, (uint32_t)a->resource_errors);
        }
    } else if (err == ERR_CELL_CONFLICT) {
        a->conflict_errors += 1;
        pool->total_conflict_errors += 1;
        if (w) {
            bm_sim_record_event(&w->event_pool, BM_EVT_CONFLICT, tick, ex, ey, (uint32_t)a->conflict_errors);
        }
    } else if (err == ERR_BURST_OVERLOAD) {
        a->burst_errors += 1;
        pool->total_burst_errors += 1;
        if (w) {
            bm_sim_record_event(&w->event_pool, BM_EVT_BURST, tick, ex, ey, (uint32_t)a->burst_errors);
        }
    }
}

static bool cell_occupied_by_other(const AgentPool *pool, size_t self_idx, int x, int y) {
    if (!pool) {
        return false;
    }
    for (size_t j = 0; j < pool->count; j++) {
        if (j == self_idx) {
            continue;
        }
        if (pool->items[j].x == x && pool->items[j].y == y) {
            return true;
        }
    }
    return false;
}

void agent_pool_init(AgentPool *pool, const World *w, size_t count, unsigned int seed) {
    if (!pool) {
        return;
    }
    if (count > MAX_AGENTS) {
        count = MAX_AGENTS;
    }
    pool->count = count;
    pool->total_boundary_errors = 0;
    pool->total_resource_errors = 0;
    pool->total_conflict_errors = 0;
    pool->total_burst_errors = 0;

    int max_w = (w && w->width > 0) ? w->width : 1;
    int max_h = (w && w->height > 0) ? w->height : 1;
    unsigned int rng = (seed == 0u) ? 1u : seed;

    for (size_t i = 0; i < count; i++) {
        Agent *a = &pool->items[i];
        a->id = (int)(i + 1);
        a->profile = (AgentProfile)(i % 3);
        a->state = AGENT_STATE_IDLE;
        a->x = (int)(agent_rng_next(&rng) % (unsigned int)max_w);
        a->y = (int)(agent_rng_next(&rng) % (unsigned int)max_h);
        a->moves_count = 0;
        a->claims_count = 0;
        a->boundary_errors = 0;
        a->resource_errors = 0;
        a->conflict_errors = 0;
        a->burst_errors = 0;
        a->last_error_tick = 0;
        a->last_error_type = ERR_NONE;
    }
}

void agent_pool_step(AgentPool *pool, World *w, unsigned int *rng_state) {
    if (!pool || !w || !rng_state || pool->count == 0) {
        return;
    }

    const int dx[4] = {1, -1, 0, 0};
    const int dy[4] = {0, 0, 1, -1};
    int tick = w->tick;

    for (size_t i = 0; i < pool->count; i++) {
        Agent *a = &pool->items[i];
        int steps_budget = (a->profile == AGENT_PROFILE_BURSTER) ? 3 : 1;
        bool moved_any = false;

        for (int s = 0; s < steps_budget; s++) {
            unsigned int r = agent_rng_next(rng_state);
            int dir = (int)(r & 3u);
            int nx = a->x + dx[dir];
            int ny = a->y + dy[dir];

            if (!world_in_bounds(w, nx, ny)) {
                record_agent_error(a, pool, w, tick, ERR_BOUNDARY, nx, ny);
                if (s >= 2) {
                    record_agent_error(a, pool, w, tick, ERR_BURST_OVERLOAD, a->x, a->y);
                }
                continue;
            }

            if (cell_occupied_by_other(pool, i, nx, ny)) {
                world_record_collision(w);
                record_agent_error(a, pool, w, tick, ERR_CELL_CONFLICT, nx, ny);

                bool found_alt = false;
                for (int alt = 0; alt < 4; alt++) {
                    int idx = (dir + alt + 1) & 3;
                    int ax = a->x + dx[idx];
                    int ay = a->y + dy[idx];
                    if (world_in_bounds(w, ax, ay) && !cell_occupied_by_other(pool, i, ax, ay)) {
                        nx = ax;
                        ny = ay;
                        found_alt = true;
                        break;
                    }
                }

                /* Anti-jam escape when surrounded in crowded maps */
                if (!found_alt && ((a->conflict_errors % 4) == 0)) {
                    int esc_idx = (int)((r >> 4) & 3u);
                    int ex = a->x + dx[esc_idx];
                    int ey = a->y + dy[esc_idx];
                    if (world_in_bounds(w, ex, ey)) {
                        nx = ex;
                        ny = ey;
                        found_alt = true;
                    }
                }

                if (!found_alt) {
                    if (s >= 2) {
                        record_agent_error(a, pool, w, tick, ERR_BURST_OVERLOAD, a->x, a->y);
                    } else {
                        a->state = AGENT_STATE_IDLE;
                    }
                    continue;
                }
            }

            a->x = nx;
            a->y = ny;
            a->moves_count += 1;
            a->state = AGENT_STATE_MOVE;
            moved_any = true;

            int res_idx = world_find_resource_at(w, a->x, a->y);
            if (res_idx >= 0) {
                int claim_amt = (a->profile == AGENT_PROFILE_HARVESTER) ? 3 : 2;
                if (world_try_claim_resource(w, res_idx, claim_amt)) {
                    a->claims_count += 1;
                    a->state = AGENT_STATE_CLAIM;
                } else {
                    record_agent_error(a, pool, w, tick, ERR_RESOURCE_STARVED, a->x, a->y);
                }
            }
        }

        if (!moved_any && a->state != AGENT_STATE_ERROR) {
            a->state = AGENT_STATE_IDLE;
        }
    }
}

int agent_total_errors(const Agent *a) {
    if (!a) {
        return 0;
    }
    return a->boundary_errors + a->resource_errors + a->conflict_errors + a->burst_errors;
}

const char *agent_profile_name(AgentProfile p) {
    switch (p) {
        case AGENT_PROFILE_EXPLORER:  return "EXPLORER";
        case AGENT_PROFILE_HARVESTER: return "HARVESTER";
        case AGENT_PROFILE_BURSTER:   return "BURSTER";
        default:                      return "UNKNOWN";
    }
}

const char *agent_error_name(AgentErrorType e) {
    switch (e) {
        case ERR_NONE:             return "NONE";
        case ERR_BOUNDARY:         return "BOUNDARY";
        case ERR_RESOURCE_STARVED: return "RESOURCE_STARVED";
        case ERR_CELL_CONFLICT:    return "CELL_CONFLICT";
        case ERR_BURST_OVERLOAD:   return "BURST_OVERLOAD";
        default:                   return "UNKNOWN";
    }
}
