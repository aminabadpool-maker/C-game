#include "agent.h"
#include <stdio.h>

static unsigned int agent_rng_next(unsigned int *state) {
    *state = (*state * 1664525u) + 1013904223u;
    return *state;
}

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

            if (!world_in_bounds(w, nx, ny)) {
                a->boundary_errors += 1;
                pool->total_boundary_errors += 1;
                log_agent_bug(w, a, ERR_BOUNDARY, nx, ny, "out of world bounds");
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
                a->conflict_errors += 1;
                pool->total_conflict_errors += 1;
                world_record_collision(w);
                log_agent_bug(w, a, ERR_CELL_CONFLICT, nx, ny, "target cell occupied by another agent");
                continue;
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
