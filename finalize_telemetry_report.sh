#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

python3 - <<'PY'
with open("src/report.c", "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

# Keep header + extern declaration at top
decl = 'extern int agent_telemetry_exact_summary(const AgentPool *pool, int ticks, long long total_moves, long long total_claims, long long total_grants, char *buf, size_t cap);'

clean_report = f"""#include "report.h"
#include <stdio.h>

{decl}

static void write_report_stream(FILE *out, const World *w, const AgentPool *pool, int total_ticks, unsigned int seed) {{
    if (!out || !w || !pool) return;

    long long sum_moves = 0;
    long long sum_claims = 0;
    long long sum_grants = (long long)w->total_resource_grants;
    int top_err_agent_id = -1;
    int top_err_count = -1;

    for (size_t i = 0; i < pool->count; i++) {{
        const Agent *a = &pool->items[i];
        sum_moves += (long long)a->moves_count;
        sum_claims += (long long)a->claims_count;
        int errs = agent_total_errors(a);
        if (errs > top_err_count) {{
            top_err_count = errs;
            top_err_agent_id = a->id;
        }}
    }}

    int grand_total_errors = pool->total_boundary_errors +
                             pool->total_resource_errors +
                             pool->total_conflict_errors +
                             pool->total_burst_errors;

    fprintf(out, "=== C-game %zu-Agent Stress Report ===\\n", pool->count);
    fprintf(out, "Seed: %u | World: %dx%d | Agents: %zu | Ticks: %d\\n",
            seed, w->width, w->height, pool->count, total_ticks);
    fprintf(out, "Total Moves: %lld | Total Claims: %lld | Resource Grants: %lld\\n",
            sum_moves, sum_claims, sum_grants);
    fprintf(out, "Errors -> Boundary: %d | Resource Starved: %d | Cell Conflict: %d | Burst Overload: %d\\n",
            pool->total_boundary_errors,
            pool->total_resource_errors,
            pool->total_conflict_errors,
            pool->total_burst_errors);
    fprintf(out, "Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)\\n",
            grand_total_errors, top_err_agent_id, top_err_count);

    char telem_buf[256];
    if (agent_telemetry_exact_summary(pool, total_ticks, sum_moves, sum_claims, sum_grants, telem_buf, sizeof(telem_buf)) > 0) {{
        fprintf(out, "%s\\n", telem_buf);
    }}
}}

void report_print_and_save(const World *w, const AgentPool *pool, int total_ticks, unsigned int seed, const char *filepath) {{
    write_report_stream(stdout, w, pool, total_ticks, seed);

    if (filepath) {{
        FILE *fp = fopen(filepath, "w");
        if (fp) {{
            write_report_stream(fp, w, pool, total_ticks, seed);
            fclose(fp);
        }}
    }}
}}
"""

with open("src/report.c", "w", encoding="utf-8") as f:
    f.write(clean_report)
print("Cleanly updated src/report.c")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- Final sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Connect real move/claim/grant counters and dynamic agent count to report and telemetry" || true
git push -u origin main
