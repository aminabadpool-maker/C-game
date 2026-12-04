#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

cat <<'C_MAIN' > src/main.c
#include "agent.h"
#include "report.h"
#include "world.h"
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    const int world_w = 25;
    const int world_h = 25;
    const size_t resource_count = 30;
    int total_ticks = 300;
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
C_MAIN

cat <<'C_STRESS' > stress_test.c
#include <assert.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef struct {
    unsigned int seed;
    int ticks;
    int moves, claims, grants;
    int boundary_err, starved_err, conflict_err, burst_err;
    int total_bugs, top_agent, top_issues;
    double elapsed_ms;
} RunMetrics;

static void parse_report(const char *path, RunMetrics *m) {
    FILE *fp = fopen(path, "r");
    assert(fp != NULL);
    char line[512];
    while (fgets(line, sizeof(line), fp) != NULL) {
        if (strstr(line, "Total Moves:") != NULL) {
            sscanf(line, "Total Moves: %d | Total Claims: %d | Resource Grants: %d",
                   &m->moves, &m->claims, &m->grants);
        } else if (strstr(line, "Errors ->") != NULL) {
            sscanf(line,
                   "Errors -> Boundary: %d | Resource Starved: %d | Cell Conflict: %d | Burst Overload: %d",
                   &m->boundary_err, &m->starved_err, &m->conflict_err, &m->burst_err);
        } else if (strstr(line, "Total Anomalies/Bugs Detected:") != NULL) {
            sscanf(line,
                   "Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)",
                   &m->total_bugs, &m->top_agent, &m->top_issues);
        }
    }
    fclose(fp);
}

static bool run_once(unsigned int seed, int ticks, RunMetrics *out) {
    memset(out, 0, sizeof(*out));
    out->seed = seed;
    out->ticks = ticks;

    char cmd[256];
    snprintf(cmd, sizeof(cmd), "./c_game_sim %u %d >/dev/null 2>&1", seed, ticks);

    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    int rc = system(cmd);
    clock_gettime(CLOCK_MONOTONIC, &t1);
    if (rc != 0) return false;

    out->elapsed_ms = (double)(t1.tv_sec - t0.tv_sec) * 1000.0 +
                      (double)(t1.tv_nsec - t0.tv_nsec) / 1e6;
    parse_report("sim_report.txt", out);
    assert(out->moves >= 0 && out->claims == out->grants);
    return true;
}

int main(void) {
    const unsigned int seeds[] = {
        20261204u, 1337u, 424242u, 99991u, 777777u,
        314159u, 271828u, 104729u, 8675309u, 5551234u,
        112233u, 987654u, 246810u, 135791u, 808080u
    };
    const size_t n = sizeof(seeds) / sizeof(seeds[0]);
    const int ticks = 600;

    FILE *csv = fopen("stress_summary.txt", "w");
    assert(csv != NULL);
    fprintf(csv, "run,seed,ticks,moves,claims,grants,boundary,starved,conflict,burst,bugs,top_agent,top_issues,ms\n");

    long long sum_bugs = 0;
    int min_bugs = 0, max_bugs = 0;
    double sum_ms = 0.0;

    printf("=== Heavy Multi-Seed Stress Suite (%zu seeds x %d ticks) ===\n", n, ticks);
    for (size_t i = 0; i < n; i++) {
        RunMetrics m;
        assert(run_once(seeds[i], ticks, &m));
        sum_bugs += m.total_bugs;
        if (i == 0 || m.total_bugs < min_bugs) min_bugs = m.total_bugs;
        if (m.total_bugs > max_bugs) max_bugs = m.total_bugs;
        sum_ms += m.elapsed_ms;

        printf("[%zu/%zu] seed=%u | bugs=%d (c=%d b=%d s=%d) | top=#%d:%d | %.2f ms\n",
               i + 1, n, m.seed, m.total_bugs, m.conflict_err, m.boundary_err,
               m.starved_err, m.top_agent, m.top_issues, m.elapsed_ms);

        fprintf(csv, "%zu,%u,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.3f\n",
                i + 1, m.seed, m.ticks, m.moves, m.claims, m.grants,
                m.boundary_err, m.starved_err, m.conflict_err, m.burst_err,
                m.total_bugs, m.top_agent, m.top_issues, m.elapsed_ms);
    }

    printf("=== Summary: Min=%d | Avg=%.1f | Max=%d | Total Time=%.2f ms ===\n",
           min_bugs, (double)sum_bugs / (double)n, max_bugs, sum_ms);
    fclose(csv);
    return 0;
}
C_STRESS

make clean && make stress
git add -A
git commit -m "Pass seeds and ticks to simulator and run 15-seed stress suite" || true
git push -u origin main
