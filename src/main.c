#include "agent.h"
#include "report.h"
#include "world.h"
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    const int world_w = 25;
    const int world_h = 25;
    const size_t resource_count = 30;
    int total_ticks = 2000;
    unsigned int seed = 20261204u;

    if (argc >= 2) {
        seed = (unsigned int)strtoul(argv[1], NULL, 10);
    }
    if (argc >= 3) {
        int parsed_ticks = atoi(argv[2]);
        if (parsed_ticks > 0) {
            total_ticks = parsed_ticks;
        }
    }

    World world;
    AgentPool pool;
    unsigned int rng = seed;

    world_init(&world, world_w, world_h, resource_count, seed);
    agent_pool_init(&pool, &world, MAX_AGENTS, seed);

    for (int tick = 1; tick <= total_ticks; tick++) {
        world_begin_tick(&world, tick);
        agent_pool_step(&pool, &world, &rng);
    }

    report_print_and_save(&world, &pool, total_ticks, seed, "sim_report.txt");
    return 0;
}
