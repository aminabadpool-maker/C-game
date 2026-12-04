#include "report.h"
#include <stdio.h>

extern int agent_sector_analytics_summary(const AgentPool *pool, const World *w, char *buf, size_t cap);

extern int agent_telemetry_exact_summary(const AgentPool *pool, int ticks, long long total_moves, long long total_claims, long long total_grants, char *buf, size_t cap);

static void write_report_stream(FILE *out, const World *w, const AgentPool *pool, int total_ticks, unsigned int seed) {
    if (!out || !w || !pool) return;

    long long sum_moves = 0;
    long long sum_claims = 0;
    long long sum_grants = (long long)w->total_resource_grants;
    int top_err_agent_id = -1;
    int top_err_count = -1;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *a = &pool->items[i];
        sum_moves += (long long)a->moves_count;
        sum_claims += (long long)a->claims_count;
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

    fprintf(out, "=== C-game %zu-Agent Stress Report ===\n", pool->count);
    fprintf(out, "Seed: %u | World: %dx%d | Agents: %zu | Ticks: %d\n",
            seed, w->width, w->height, pool->count, total_ticks);
    fprintf(out, "Total Moves: %lld | Total Claims: %lld | Resource Grants: %lld\n",
            sum_moves, sum_claims, sum_grants);
    fprintf(out, "Errors -> Boundary: %d | Resource Starved: %d | Cell Conflict: %d | Burst Overload: %d\n",
            pool->total_boundary_errors,
            pool->total_resource_errors,
            pool->total_conflict_errors,
            pool->total_burst_errors);
    fprintf(out, "Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)\n",
            grand_total_errors, top_err_agent_id, top_err_count);
    char sec_buf[256];
    if (agent_sector_analytics_summary(pool, w, sec_buf, sizeof(sec_buf)) > 0) {
        fprintf(out, "%s\n", sec_buf);
    }


    char telem_buf[256];
    if (agent_telemetry_exact_summary(pool, total_ticks, sum_moves, sum_claims, sum_grants, telem_buf, sizeof(telem_buf)) > 0) {
        fprintf(out, "%s\n", telem_buf);
    }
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
}
