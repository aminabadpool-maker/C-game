#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

python3 - <<'PY'
# 1. Add telemetry helper functions (~65 lines) to src/agent.c
agent_path = "src/agent.c"
with open(agent_path, "r", encoding="utf-8", errors="replace") as f:
    agent_src = f.read()

marker = "/* === Telemetry & Efficiency Metrics (~100 lines total across modules) === */"
if marker not in agent_src:
    telemetry_agent = """
/* === Telemetry & Efficiency Metrics (~100 lines total across modules) === */
typedef struct {
    size_t active_agents;
    size_t idle_agents;
    long long total_moves;
    long long total_claims;
    long long total_grants;
    double avg_moves_per_agent;
    double avg_grants_per_agent;
    double claim_success_rate;
    double efficiency_score;
} AgentTelemetry;

static AgentTelemetry compute_agent_telemetry(const AgentPool *pool, int ticks) {
    AgentTelemetry t;
    t.active_agents = 0;
    t.idle_agents = 0;
    t.total_moves = 0;
    t.total_claims = 0;
    t.total_grants = 0;
    t.avg_moves_per_agent = 0.0;
    t.avg_grants_per_agent = 0.0;
    t.claim_success_rate = 0.0;
    t.efficiency_score = 0.0;

    if (!pool || pool->count == 0) {
        return t;
    }

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *ag = &pool->items[i];
        t.total_moves += (long long)ag->moves;
        t.total_claims += (long long)ag->claims;
        t.total_grants += (long long)ag->grants;
        if (ag->state == AGENT_STATE_IDLE) {
            t.idle_agents++;
        } else {
            t.active_agents++;
        }
    }

    double denom_agents = (double)pool->count;
    t.avg_moves_per_agent = (double)t.total_moves / denom_agents;
    t.avg_grants_per_agent = (double)t.total_grants / denom_agents;

    if (t.total_claims > 0) {
        t.claim_success_rate = ((double)t.total_grants / (double)t.total_claims) * 100.0;
    }

    int safe_ticks = (ticks > 0) ? ticks : 1;
    double move_density = (double)t.total_moves / (denom_agents * (double)safe_ticks);
    t.efficiency_score = (move_density * 50.0) + (t.claim_success_rate * 0.5);
    return t;
}

int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    AgentTelemetry t = compute_agent_telemetry(pool, ticks);
    return snprintf(
        buf,
        cap,
        "Telemetry -> Active: %zu | Idle: %zu | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Score: %.2f",
        t.active_agents,
        t.idle_agents,
        t.avg_moves_per_agent,
        t.avg_grants_per_agent,
        t.claim_success_rate,
        t.efficiency_score
    );
}
"""
    agent_src = agent_src + telemetry_agent
    with open(agent_path, "w", encoding="utf-8") as f:
        f.write(agent_src)
    print("Added telemetry functions to src/agent.c")

# 2. Declare & print telemetry summary (~35 lines) in src/report.c
report_path = "src/report.c"
with open(report_path, "r", encoding="utf-8", errors="replace") as f:
    report_src = f.read()

if "agent_telemetry_summary" not in report_src:
    decl = "\nextern int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap);\n"
    if "#include" in report_src:
        parts = report_src.rsplit("#include", 1)
        end_inc = parts[1].find("\n")
        if end_inc != -1:
            report_src = parts[0] + "#include" + parts[1][:end_inc + 1] + decl + parts[1][end_inc + 1:]

    print_snippet = """
    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {
        printf("%s\\n", telem_buf);
        if (fp) {
            fprintf(fp, "%s\\n", telem_buf);
        }
    }
"""
    if "if (fp)" in report_src:
        idx = report_src.rfind("if (fp)")
        # Insert before last closing brace of function
        last_brace = report_src.rfind("}")
        if last_brace != -1 and idx < last_brace:
            report_src = report_src[:last_brace] + print_snippet + report_src[last_brace:]
    else:
        last_brace = report_src.rfind("}")
        if last_brace != -1:
            report_src = report_src[:last_brace] + print_snippet + report_src[last_brace:]

    with open(report_path, "w", encoding="utf-8") as f:
        f.write(report_src)
    print("Integrated telemetry output into src/report.c")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- sim_report.txt with Telemetry ---"
cat sim_report.txt

git add -A
git commit -m "Add ~100 lines of C11 agent telemetry and efficiency metrics" || true
git push -u origin main
echo "Done."
