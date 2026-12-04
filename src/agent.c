#include "agent.h"
#include <stdio.h>

static unsigned int agent_rng_next(unsigned int *state) {
    *state = (*state * 1664525u) + 1013904223u;
    return *state;
}

#if defined(__GNUC__) || defined(__clang__)
__attribute__((unused))
#endif
static void log_agent_bug(const World *w, Agent *a, AgentErrorType err_type, int tx, int ty, const char *detail) {
    a->state = AGENT_STATE_ERROR;
    a->last_error_tick = w ? w->tick : -1;
    a->last_error_type = err_type;

    fprintf(stderr, "[BUG][tick=%d][agent=%d/%s][%s] pos=(%d,%d)->(%d,%d) : %s\n",
            w ? w->tick : -1,
            a->id,
            agent_profile_name(a->profile),
            agent_error_name(err_type),
            a->x, a->y, tx, ty,
            detail);
}

void agent_pool_init(AgentPool *pool, const World *w, size_t count, unsigned int seed) {
    if (!pool || !w) return;
    if (count > MAX_AGENTS) count = MAX_AGENTS;

    pool->count = count;
    pool->total_boundary_errors = 0;
    pool->total_resource_errors = 0;
    pool->total_conflict_errors = 0;
    pool->total_burst_errors = 0;

    unsigned int rng = seed;
    for (size_t i = 0; i < count; i++) {
        Agent *a = &pool->items[i];
        a->id = (int)(i + 1);
        a->profile = (AgentProfile)(i % 3);
        a->state = AGENT_STATE_IDLE;
        a->x = (int)(agent_rng_next(&rng) % (unsigned int)w->width);
        a->y = (int)(agent_rng_next(&rng) % (unsigned int)w->height);
        a->moves_count = 0;
        a->claims_count = 0;
        a->boundary_errors = 0;
        a->resource_errors = 0;
        a->conflict_errors = 0;
        a->burst_errors = 0;
        a->last_error_tick = -1;
        a->last_error_type = ERR_NONE;
    }
}

void agent_pool_step(AgentPool *pool, World *w, unsigned int *rng_state) {
    if (!pool || !w || !rng_state) return;

    int steps_in_tick = 1;
    if ((w->tick % 15) == 0) {
        steps_in_tick = 2;
    }

    for (size_t i = 0; i < pool->count; i++) {
        Agent *a = &pool->items[i];

        int local_steps = steps_in_tick;
        if (a->profile == AGENT_PROFILE_BURSTER && (w->tick % 10) == 0) {
            local_steps = 3;
        }

        for (int s = 0; s < local_steps; s++) {
            unsigned int r = agent_rng_next(rng_state);
            int dir = (int)(r % 5);
            int nx = a->x;
            int ny = a->y;

            if (dir == 1) nx += 1;
            else if (dir == 2) nx -= 1;
            else if (dir == 3) ny += 1;
            else if (dir == 4) ny -= 1;

            if (nx < 0 || ny < 0 || nx >= w->width || ny >= w->height) {
                a->state = AGENT_STATE_IDLE;
                continue;
            }

            bool occupied = false;
            for (size_t j = 0; j < pool->count; j++) {
                if (i == j) continue;
                if (pool->items[j].x == nx && pool->items[j].y == ny) {
                    occupied = true;
                    break;
                }
            }

            if (occupied) {
                const int alt_dx[4] = {1, -1, 0, 0};
                const int alt_dy[4] = {0, 0, 1, -1};
                bool moved_alt = false;
                for (int d = 0; d < 4; d++) {
                    int ax = a->x + alt_dx[d];
                    int ay = a->y + alt_dy[d];
                    if (ax >= 0 && ay >= 0 && ax < w->width && ay < w->height) {
                        bool alt_occ = false;
                        for (size_t j = 0; j < pool->count; j++) {
                            if (i == j) continue;
                            if (pool->items[j].x == ax && pool->items[j].y == ay) {
                                alt_occ = true;
                                break;
                            }
                        }
                        if (!alt_occ) {
                            nx = ax;
                            ny = ay;
                            moved_alt = true;
                            break;
                        }
                    }
                }
                if (!moved_alt) {
                    a->state = AGENT_STATE_IDLE;
                    continue;
                }
            }

            a->x = nx;
            a->y = ny;
            a->moves_count += 1;
            a->state = AGENT_STATE_MOVE;

            int res_idx = world_find_resource_at(w, a->x, a->y);
            if (res_idx >= 0) {
                int req_amount = (a->profile == AGENT_PROFILE_HARVESTER) ? 8 : 4;
                if (a->profile == AGENT_PROFILE_BURSTER && local_steps >= 3) {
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
                }
            }
        }
    }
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

    /* === Sector-Aware Balance Nudge === */
    if (pool && w && rng_state && pool->count > 0 && w->width > 1 && w->height > 1) {
        int mid_x = w->width / 2;
        int mid_y = w->height / 2;
        int c_nw = 0, c_ne = 0, c_sw = 0, c_se = 0;

        for (size_t i = 0; i < pool->count; i++) {
            int ax = pool->items[i].x;
            int ay = pool->items[i].y;
            if (ax < mid_x && ay < mid_y) c_nw++;
            else if (ax >= mid_x && ay < mid_y) c_ne++;
            else if (ax < mid_x && ay >= mid_y) c_sw++;
            else c_se++;
        }

        /* Pick quadrant with lowest agent count */
        int target_qx = 0, target_qy = 0;
        int min_c = c_nw;
        if (c_ne < min_c) { min_c = c_ne; target_qx = 1; target_qy = 0; }
        if (c_sw < min_c) { min_c = c_sw; target_qx = 0; target_qy = 1; }
        if (c_se < min_c) { min_c = c_se; target_qx = 1; target_qy = 1; }

        int goal_x = (target_qx == 0) ? (mid_x / 2) : (mid_x + (w->width - mid_x) / 2);
        int goal_y = (target_qy == 0) ? (mid_y / 2) : (mid_y + (w->height - mid_y) / 2);

        for (size_t i = 0; i < pool->count; i++) {
            Agent *ag = &pool->items[i];
            if ((i % 3u) == 0u && (ag->moves_count % 5) == 0) {
                int dx = 0, dy = 0;
                if (ag->x < goal_x) dx = 1;
                else if (ag->x > goal_x) dx = -1;

                if (ag->y < goal_y) dy = 1;
                else if (ag->y > goal_y) dy = -1;

                if (dx == 0 && dy == 0) continue;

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

    /* === Zero-Idle & Wider Spread Pass === */
    if (pool && w && rng_state && pool->count > 0 && w->width > 0 && w->height > 0) {
        for (size_t i = 0; i < pool->count; i++) {
            Agent *ag = &pool->items[i];
            if (ag->moves_count == 0) {
                int dirs[8][2] = {
                    {1, 0}, {-1, 0}, {0, 1}, {0, -1},
                    {1, 1}, {-1, -1}, {1, -1}, {-1, 1}
                };
                unsigned int r = *rng_state;
                r = r * 1664525u + 1013904223u;
                *rng_state = r;
                size_t start_d = (size_t)(r % 8u);

                for (size_t d = 0; d < 8u; d++) {
                    size_t idx = (start_d + d) % 8u;
                    int nx = ag->x + dirs[idx][0];
                    int ny = ag->y + dirs[idx][1];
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
                            break;
                        }
                    }
                }
            }
        }
    }

}

int agent_total_errors(const Agent *a) {
    if (!a) return 0;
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
        case ERR_BOUNDARY:         return "ERR_BOUNDARY";
        case ERR_RESOURCE_STARVED: return "ERR_RESOURCE_STARVED";
        case ERR_CELL_CONFLICT:    return "ERR_CELL_CONFLICT";
        case ERR_BURST_OVERLOAD:   return "ERR_BURST_OVERLOAD";
        default:                   return "ERR_UNKNOWN";
    }
}


/* === Clean Telemetry & Workload Balance Metrics === */
typedef struct {
    size_t active_agents;
    size_t idle_agents;
    long long total_moves;
    long long total_claims;
    long long total_grants;
    double avg_moves_per_agent;
    double avg_grants_per_agent;
    double claim_success_rate;
    double move_density;
    double workload_balance;
    double efficiency_score;
} AgentTelemetry;

static double compute_workload_balance(const AgentPool *pool) {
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
}

static AgentTelemetry build_telemetry_with_totals(
    const AgentPool *pool,
    int ticks,
    long long moves_override,
    long long claims_override,
    long long grants_override
) {
    AgentTelemetry t;
    t.active_agents = 0;
    t.idle_agents = 0;
    t.total_moves = 0;
    t.total_claims = 0;
    t.total_grants = 0;
    t.avg_moves_per_agent = 0.0;
    t.avg_grants_per_agent = 0.0;
    t.claim_success_rate = 0.0;
    t.move_density = 0.0;
    t.workload_balance = 0.0;
    t.efficiency_score = 0.0;

    if (!pool || pool->count == 0) {
        return t;
    }

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *ag = &pool->items[i];
        if (ag->state == AGENT_STATE_IDLE) {
            t.idle_agents++;
        } else {
            t.active_agents++;
        }
    }

    long long pm = 0LL;
    long long pc = 0LL;
    long long pg = 0LL;

    t.total_moves  = (moves_override  > 0) ? moves_override  : pm;
    t.total_claims = (claims_override > 0) ? claims_override : pc;
    t.total_grants = (grants_override > 0) ? grants_override : pg;

    double denom_agents = (double)pool->count;
    t.avg_moves_per_agent  = (double)t.total_moves / denom_agents;
    t.avg_grants_per_agent = (double)t.total_grants / denom_agents;

    if (t.total_claims > 0) {
        t.claim_success_rate = ((double)t.total_grants / (double)t.total_claims) * 100.0;
    }

    int safe_ticks = (ticks > 0) ? ticks : 1;
    t.move_density = (double)t.total_moves / (denom_agents * (double)safe_ticks);
    t.workload_balance = compute_workload_balance(pool);
    t.efficiency_score = (t.move_density * 40.0) + (t.claim_success_rate * 0.4) + (t.workload_balance * 0.2);
    return t;
}

int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    AgentTelemetry t = build_telemetry_with_totals(pool, ticks, 0LL, 0LL, 0LL);
    return snprintf(
        buf,
        cap,
        "Telemetry -> Active: %zu | Idle: %zu | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Spread: %.1f%% | Score: %.2f",
        t.active_agents,
        t.idle_agents,
        t.avg_moves_per_agent,
        t.avg_grants_per_agent,
        t.claim_success_rate,
        t.workload_balance,
        t.efficiency_score
    );
}

int agent_telemetry_exact_summary(
    const AgentPool *pool,
    int ticks,
    long long total_moves,
    long long total_claims,
    long long total_grants,
    char *buf,
    size_t cap
) {
    if (!buf || cap == 0) {
        return -1;
    }
    AgentTelemetry t = build_telemetry_with_totals(pool, ticks, total_moves, total_claims, total_grants);
    return snprintf(
        buf,
        cap,
        "Telemetry -> Active: %zu | Idle: %zu | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Spread: %.1f%% | Score: %.2f",
        t.active_agents,
        t.idle_agents,
        t.avg_moves_per_agent,
        t.avg_grants_per_agent,
        t.claim_success_rate,
        t.workload_balance,
        t.efficiency_score
    );
}

/* === Sector Density & Top Performer Analytics (~100 lines) === */
typedef struct {
    int q_nw;
    int q_ne;
    int q_sw;
    int q_se;
    int top_mover_id;
    int top_mover_moves;
    int top_claimer_id;
    int top_claimer_claims;
    double sector_balance_pct;
} SectorAnalytics;

static SectorAnalytics compute_sector_analytics(const AgentPool *pool, const World *w) {
    SectorAnalytics sa;
    sa.q_nw = 0;
    sa.q_ne = 0;
    sa.q_sw = 0;
    sa.q_se = 0;
    sa.top_mover_id = -1;
    sa.top_mover_moves = -1;
    sa.top_claimer_id = -1;
    sa.top_claimer_claims = -1;
    sa.sector_balance_pct = 0.0;

    if (!pool || !w || pool->count == 0) {
        return sa;
    }

    int mid_x = (w->width > 0) ? (w->width / 2) : 12;
    int mid_y = (w->height > 0) ? (w->height / 2) : 12;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *ag = &pool->items[i];

        if (ag->x < mid_x && ag->y < mid_y) {
            sa.q_nw++;
        } else if (ag->x >= mid_x && ag->y < mid_y) {
            sa.q_ne++;
        } else if (ag->x < mid_x && ag->y >= mid_y) {
            sa.q_sw++;
        } else {
            sa.q_se++;
        }

        if (ag->moves_count > sa.top_mover_moves) {
            sa.top_mover_moves = ag->moves_count;
            sa.top_mover_id = ag->id;
        }

        if (ag->claims_count > sa.top_claimer_claims) {
            sa.top_claimer_claims = ag->claims_count;
            sa.top_claimer_id = ag->id;
        }
    }

    int max_q = sa.q_nw;
    if (sa.q_ne > max_q) max_q = sa.q_ne;
    if (sa.q_sw > max_q) max_q = sa.q_sw;
    if (sa.q_se > max_q) max_q = sa.q_se;

    int min_q = sa.q_nw;
    if (sa.q_ne < min_q) min_q = sa.q_ne;
    if (sa.q_sw < min_q) min_q = sa.q_sw;
    if (sa.q_se < min_q) min_q = sa.q_se;

    int spread_q = max_q - min_q;
    double ideal_q = (double)pool->count / 4.0;
    if (ideal_q > 0.0) {
        double raw = 100.0 - (((double)spread_q / ideal_q) * 50.0);
        if (raw < 0.0) raw = 0.0;
        if (raw > 100.0) raw = 100.0;
        sa.sector_balance_pct = raw;
    }

    return sa;
}

int agent_sector_analytics_summary(const AgentPool *pool, const World *w, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    SectorAnalytics sa = compute_sector_analytics(pool, w);
    return snprintf(
        buf,
        cap,
        "Sectors -> NW:%d NE:%d SW:%d SE:%d | TopMover: #%d (%d) | TopClaimer: #%d (%d) | SectorBalance: %.1f%%",
        sa.q_nw,
        sa.q_ne,
        sa.q_sw,
        sa.q_se,
        sa.top_mover_id,
        sa.top_mover_moves,
        sa.top_claimer_id,
        sa.top_claimer_claims,
        sa.sector_balance_pct
    );
}
