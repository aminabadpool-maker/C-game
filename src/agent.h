#ifndef AGENT_H
#define AGENT_H

#include "world.h"
#include <stdbool.h>
#include <stddef.h>

#define MAX_AGENTS 100

typedef enum {
    AGENT_PROFILE_EXPLORER = 0,
    AGENT_PROFILE_HARVESTER,
    AGENT_PROFILE_BURSTER
} AgentProfile;

typedef enum {
    AGENT_STATE_IDLE = 0,
    AGENT_STATE_MOVE,
    AGENT_STATE_CLAIM,
    AGENT_STATE_ERROR
} AgentState;

typedef enum {
    ERR_NONE = 0,
    ERR_BOUNDARY,
    ERR_RESOURCE_STARVED,
    ERR_CELL_CONFLICT,
    ERR_BURST_OVERLOAD
} AgentErrorType;

typedef struct {
    int id;
    AgentProfile profile;
    AgentState state;
    int x;
    int y;
    int moves_count;
    int claims_count;
    int boundary_errors;
    int resource_errors;
    int conflict_errors;
    int burst_errors;
    int last_error_tick;
    AgentErrorType last_error_type;
} Agent;

typedef struct {
    Agent items[MAX_AGENTS];
    size_t count;
    int total_boundary_errors;
    int total_resource_errors;
    int total_conflict_errors;
    int total_burst_errors;
} AgentPool;

void agent_pool_init(AgentPool *pool, const World *w, size_t count, unsigned int seed);
void agent_pool_step(AgentPool *pool, World *w, unsigned int *rng_state);
int agent_total_errors(const Agent *a);
const char *agent_profile_name(AgentProfile p);
const char *agent_error_name(AgentErrorType e);

#endif
