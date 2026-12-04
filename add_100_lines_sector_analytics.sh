#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

python3 - <<'PY'
agent_path = "src/agent.c"
with open(agent_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

marker = "/* === Sector Density & Top Performer Analytics (~100 lines) === */"
if marker not in src:
    addition = """
/* === Sector Density & Top Performer Analytics (~100 lines) === */
typedef struct {
    int q_nw;
    int q_ne;
    int q_sw;
    int q_se;
    int top_mover_id;
    int top_mover_moves;
    int top_claimer_id;
    int top_claimer_claims;
    double sector_balance_pct;
} SectorAnalytics;

static SectorAnalytics compute_sector_analytics(const AgentPool *pool, const World *w) {
    SectorAnalytics sa;
    sa.q_nw = 0;
    sa.q_ne = 0;
    sa.q_sw = 0;
    sa.q_se = 0;
    sa.top_mover_id = -1;
    sa.top_mover_moves = -1;
    sa.top_claimer_id = -1;
    sa.top_claimer_claims = -1;
    sa.sector_balance_pct = 0.0;

    if (!pool || !w || pool->count == 0) {
        return sa;
    }

    int mid_x = (w->width > 0) ? (w->width / 2) : 12;
    int mid_y = (w->height > 0) ? (w->height / 2) : 12;

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *ag = &pool->items[i];

        if (ag->x < mid_x && ag->y < mid_y) {
            sa.q_nw++;
        } else if (ag->x >= mid_x && ag->y < mid_y) {
            sa.q_ne++;
        } else if (ag->x < mid_x && ag->y >= mid_y) {
            sa.q_sw++;
        } else {
            sa.q_se++;
        }

        if (ag->moves_count > sa.top_mover_moves) {
            sa.top_mover_moves = ag->moves_count;
            sa.top_mover_id = ag->id;
        }

        if (ag->claims_count > sa.top_claimer_claims) {
            sa.top_claimer_claims = ag->claims_count;
            sa.top_claimer_id = ag->id;
        }
    }

    int max_q = sa.q_nw;
    if (sa.q_ne > max_q) max_q = sa.q_ne;
    if (sa.q_sw > max_q) max_q = sa.q_sw;
    if (sa.q_se > max_q) max_q = sa.q_se;

    int min_q = sa.q_nw;
    if (sa.q_ne < min_q) min_q = sa.q_ne;
    if (sa.q_sw < min_q) min_q = sa.q_sw;
    if (sa.q_se < min_q) min_q = sa.q_se;

    int spread_q = max_q - min_q;
    double ideal_q = (double)pool->count / 4.0;
    if (ideal_q > 0.0) {
        double raw = 100.0 - (((double)spread_q / ideal_q) * 50.0);
        if (raw < 0.0) raw = 0.0;
        if (raw > 100.0) raw = 100.0;
        sa.sector_balance_pct = raw;
    }

    return sa;
}

int agent_sector_analytics_summary(const AgentPool *pool, const World *w, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    SectorAnalytics sa = compute_sector_analytics(pool, w);
    return snprintf(
        buf,
        cap,
        "Sectors -> NW:%d NE:%d SW:%d SE:%d | TopMover: #%d (%d) | TopClaimer: #%d (%d) | SectorBalance: %.1f%%",
        sa.q_nw,
        sa.q_ne,
        sa.q_sw,
        sa.q_se,
        sa.top_mover_id,
        sa.top_mover_moves,
        sa.top_claimer_id,
        sa.top_claimer_claims,
        sa.sector_balance_pct
    );
}
"""
    with open(agent_path, "w", encoding="utf-8") as f:
        f.write(src + addition)
    print("Added ~100 lines of sector & top-performer analytics to src/agent.c")

report_path = "src/report.c"
with open(report_path, "r", encoding="utf-8", errors="replace") as f:
    rsrc = f.read()

decl = "extern int agent_sector_analytics_summary(const AgentPool *pool, const World *w, char *buf, size_t cap);"
if decl not in rsrc:
    rsrc = rsrc.replace("#include <stdio.h>", "#include <stdio.h>\n\n" + decl, 1)

sec_call = """    char sec_buf[256];
    if (agent_sector_analytics_summary(pool, w, sec_buf, sizeof(sec_buf)) > 0) {
        fprintf(out, "%s\\n", sec_buf);
    }
"""
target = "    fprintf(out, \"Total Anomalies/Bugs Detected: %d | Top Noisy Agent: #%d (%d issues)\\n\",\n            grand_total_errors, top_err_agent_id, top_err_count);"
if target in rsrc and sec_call not in rsrc:
    rsrc = rsrc.replace(target, target + "\n" + sec_call, 1)

with open(report_path, "w", encoding="utf-8") as f:
    f.write(rsrc)
    print("Wired sector analytics output into src/report.c")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- Updated sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Add ~100 lines of sector distribution and top performer analytics" || true
git push -u origin main
rm -f add_100_lines_sector_analytics.sh
