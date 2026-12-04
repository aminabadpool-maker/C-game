#include "agent.h"
#include "report.h"
#include "world.h"
#include <stdio.h>

int main(void) {
    const int WORLD_W = 25;
    const int world_h = 25;
    const size_t RESOURCE_COUNT = 30;
    const int TOTAL_TICKS = 300;
    const unsigned int SEED = 20261204u;

    World world;
    AgentPool pool;
    unsigned int rng = SEED;

    world_init(&world, WORLD_W, world_h, RESOURCE_COUNT, SEED);
    agent_pool_init(&pool, &world, MAX_AGENTS, SEED);

    for (int tick = 1; tick <= TOTAL_TICKS; tick++) {
        world_begin_tick(&world, tick);
        agent_pool_step(&pool, &world, &rng);
    }

    report_print_and_save(&world, &pool, TOTAL_TICKS, SEED, "sim_report.txt");
    return 0;
}
