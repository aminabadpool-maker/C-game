#include "report.h"
#include <stdio.h>

extern int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap);

static void write_report_stream(FILE *out, const World *w, const AgentPool *pool, int total_ticks, unsigned int seed) {
    if (!out || !w || !pool) return;

    int total_moves = 0;
    int total_claims = 0;
    int top_err_agent_id = -1;
    int top_err_count = -1;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *a = &pool->items[i];
        total_moves += a->moves_count;
        total_claims += a->claims_count;
        int errs = agent_total_errors(a);
        if (errs > top_err_count) {
            top_err_count = errs;
            top_err_agent_id = a->id;
        }
    }

    int grand_total_errors = pool->total_boundary_errors +
                             pool->total_resource_errors +
                             pool->total_conflict_errors +
                             pool->total_burst_errors;

    fprintf(out, "=== C-game 50-Agent Stress Report ===\n");
    fprintf(out, "Seed: %u | World: %dx%d | Agents: %zu | Ticks: %d\n",
            seed, w->width, w->height, pool->count, total_ticks);
    fprintf(out, "Total Moves: %d | Total Claims: %d | Resource Grants: %d\n",
            total_moves, total_claims, w->total_resource_grants);
    fprintf(out, "Errors -> Boundary: %d | Resource Starved: %d | Cell Conflict: %d | Burst Overload: %d\n",
            pool->total_boundary_errors,
            pool->total_resource_errors,
            pool->total_conflict_errors,
            pool->total_burst_errors);
    fprintf(out, "Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)\n",
            grand_total_errors, top_err_agent_id, top_err_count);
}

void report_print_and_save(const World *w, const AgentPool *pool, int total_ticks, unsigned int seed, const char *filepath) {
    write_report_stream(stdout, w, pool, total_ticks, seed);

    if (filepath) {
        FILE *fp = fopen(filepath, "w");
        if (fp) {
            write_report_stream(fp, w, pool, total_ticks, seed);
            fclose(fp);
        }
    }

    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {
        printf("%s\n", telem_buf);
        FILE *rf = fopen("sim_report.txt", "a");
        if (rf) {
            fprintf(rf, "%s\n", telem_buf);
            fclose(rf);
        }
    }
}
