#include "report.h"
#include "agent_diag.h"
#include "bm_sim_events.h"
#include <stdio.h>

static void emit_line(FILE *fp, const char *line) {
    printf("%s\n", line);
    if (fp) {
        fprintf(fp, "%s\n", line);
    }
}

void report_print_and_save(const World *w, const AgentPool *pool, int total_ticks, unsigned int seed, const char *filepath) {
    if (!w || !pool) {
        return;
    }

    FILE *fp = NULL;
    if (filepath && filepath[0] != '\0') {
        fp = fopen(filepath, "w");
    }

    long long total_moves = 0LL;
    long long total_claims = 0LL;
    int active_count = 0;
    int idle_count = 0;
    int q_nw = 0, q_ne = 0, q_sw = 0, q_se = 0;
    int top_mover_id = -1, top_mover_moves = -1;
    int top_claimer_id = -1, top_claimer_claims = -1;
    int top_noisy_id = -1, top_noisy_issues = -1;

    int mid_x = (w->width > 0) ? (w->width / 2) : 1;
    int mid_y = (w->height > 0) ? (w->height / 2) : 1;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *a = &pool->items[i];
        total_moves += (long long)a->moves_count;
        total_claims += (long long)a->claims_count;

        if (a->moves_count > 0) {
            active_count += 1;
        } else {
            idle_count += 1;
        }

        if (a->x < mid_x && a->y < mid_y) q_nw += 1;
        else if (a->x >= mid_x && a->y < mid_y) q_ne += 1;
        else if (a->x < mid_x && a->y >= mid_y) q_sw += 1;
        else q_se += 1;

        if (a->moves_count > top_mover_moves) {
            top_mover_moves = a->moves_count;
            top_mover_id = a->id;
        }
        if (a->claims_count > top_claimer_claims) {
            top_claimer_claims = a->claims_count;
            top_claimer_id = a->id;
        }
        int issues = agent_total_errors(a);
        if (issues > top_noisy_issues) {
            top_noisy_issues = issues;
            top_noisy_id = a->id;
        }
    }

    int total_errors = pool->total_boundary_errors
                     + pool->total_resource_errors
                     + pool->total_conflict_errors
                     + pool->total_burst_errors;

    int min_q = q_nw;
    int max_q = q_nw;
    if (q_ne < min_q) min_q = q_ne;
    if (q_sw < min_q) min_q = q_sw;
    if (q_se < min_q) min_q = q_se;
    if (q_ne > max_q) max_q = q_ne;
    if (q_sw > max_q) max_q = q_sw;
    if (q_se > max_q) max_q = q_se;

    double sector_balance = 100.0;
    if (pool->count > 0) {
        double ideal_q = (double)pool->count / 4.0;
        double raw = 100.0 - ((((double)(max_q - min_q)) / ideal_q) * 50.0);
        if (raw < 0.0) raw = 0.0;
        if (raw > 100.0) raw = 100.0;
        sector_balance = raw;
    }

    double avg_moves = (pool->count > 0) ? ((double)total_moves / (double)pool->count) : 0.0;
    double avg_grants = (pool->count > 0) ? ((double)w->total_resource_grants / (double)pool->count) : 0.0;
    double grant_rate = (total_claims > 0LL) ? (((double)w->total_resource_grants / (double)total_claims) * 100.0) : 100.0;
    double spread_pct = (pool->count > 0) ? ((((double)(max_q - min_q)) / (double)pool->count) * 100.0) : 0.0;
    double score = 100.0 - ((double)total_errors / 1000.0);
    if (score < 0.0) score = 0.0;

    char line[512];
    snprintf(line, sizeof(line), "=== C-game %zu-Agent Stress Report ===", pool->count);
    emit_line(fp, line);

    snprintf(line, sizeof(line), "Seed: %u | World: %dx%d | Agents: %zu | Ticks: %d",
             seed, w->width, w->height, pool->count, total_ticks);
    emit_line(fp, line);

    snprintf(line, sizeof(line), "Total Moves: %lld | Total Claims: %lld | Resource Grants: %d",
             total_moves, total_claims, w->total_resource_grants);
    emit_line(fp, line);

    snprintf(line, sizeof(line), "Errors -> Boundary: %d | Resource Starved: %d | Cell Conflict: %d | Burst Overload: %d",
             pool->total_boundary_errors, pool->total_resource_errors,
             pool->total_conflict_errors, pool->total_burst_errors);
    emit_line(fp, line);

    snprintf(line, sizeof(line), "Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)",
             total_errors, top_noisy_id, top_noisy_issues);
    emit_line(fp, line);

    snprintf(line, sizeof(line), "Sectors -> NW:%d NE:%d SW:%d SE:%d | TopMover: #%d (%d) | TopClaimer: #%d (%d) | SectorBalance: %.1f%%",
             q_nw, q_ne, q_sw, q_se, top_mover_id, top_mover_moves,
             top_claimer_id, top_claimer_claims, sector_balance);
    emit_line(fp, line);

    if (agent_diag_format_jam(pool, w, line, sizeof(line)) > 0) {
        emit_line(fp, line);
    }

    if (bm_sim_events_summary(&w->event_pool, line, sizeof(line)) > 0) {
        emit_line(fp, line);
    }

    snprintf(line, sizeof(line), "Telemetry -> Active: %d | Idle: %d | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Spread: %.1f%% | Score: %.2f",
             active_count, idle_count, avg_moves, avg_grants, grant_rate, spread_pct, score);
    emit_line(fp, line);

    if (fp) {
        fclose(fp);
    }
}
