#ifndef C_GAME_AGENT_DIAG_H
#define C_GAME_AGENT_DIAG_H

#include <stddef.h>
#include "agent.h"
#include "world.h"

typedef struct {
    int stuck_agents;
    long long total_moves;
    double collision_to_move_pct;
} AgentJamStats;

AgentJamStats agent_diag_compute_jam(const AgentPool *pool, const World *w);
int agent_diag_format_jam(const AgentPool *pool, const World *w, char *buf, size_t cap);

#endif
