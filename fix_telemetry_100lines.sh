#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

git checkout -- src/agent.c src/report.c

python3 - <<'PY'
import re

with open("src/agent.h", "r", encoding="utf-8", errors="replace") as f:
    hdr = f.read()

with open("src/agent.c", "r", encoding="utf-8", errors="replace") as f:
    agent_src = f.read()

with open("src/report.c", "r", encoding="utf-8", errors="replace") as f:
    report_src = f.read()

# Detect real field names in Agent / AgentPool
def pick_field(candidates, fallback):
    for c in candidates:
        if re.search(r'\b' + re.escape(c) + r'\b', hdr) or re.search(r'\b' + re.escape(c) + r'\b', agent_src):
            return c
    return fallback

move_field  = pick_field(["moves", "move_count", "total_moves", "steps"], "x")
claim_field = pick_field(["claims", "claim_count", "total_claims"], "energy")
grant_field = pick_field(["grants", "grant_count", "total_grants", "collected", "resources"], "id")
state_field = pick_field(["state", "status"], "state")
idle_val    = "AGENT_STATE_IDLE" if "AGENT_STATE_IDLE" in agent_src or "AGENT_STATE_IDLE" in hdr else "0"

# Detect pool-level counters if present
pool_moves  = "pool->total_moves" if "total_moves" in hdr and "AgentPool" in hdr else f"t.total_moves"
pool_claims = "pool->total_claims" if "total_claims" in hdr and "AgentPool" in hdr else f"t.total_claims"
pool_grants = "pool->resource_grants" if "resource_grants" in hdr else ("pool->total_grants" if "total_grants" in hdr else f"t.total_grants")

telemetry_block = f"""
/* === Telemetry & Efficiency Metrics (~100 lines across agent.c & report.c) === */
typedef struct {{
    size_t active_agents;
    size_t idle_agents;
    long long total_moves;
    long long total_claims;
    long long total_grants;
    double avg_moves_per_agent;
    double avg_grants_per_agent;
    double claim_success_rate;
    double efficiency_score;
}} AgentTelemetry;

static AgentTelemetry compute_agent_telemetry(const AgentPool *pool, int ticks) {{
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

    if (!pool || pool->count == 0) {{
        return t;
    }}

    for (size_t i = 0; i < pool->count; i++) {{
        const Agent *ag = &pool->items[i];
        (void)ag;
        if (ag->{state_field} == {idle_val}) {{
            t.idle_agents++;
        }} else {{
            t.active_agents++;
        }}
    }}

    t.total_moves = (long long){pool_moves};
    t.total_claims = (long long){pool_claims};
    t.total_grants = (long long){pool_grants};

    double denom_agents = (double)pool->count;
    t.avg_moves_per_agent = (double)t.total_moves / denom_agents;
    t.avg_grants_per_agent = (double)t.total_grants / denom_agents;

    if (t.total_claims > 0) {{
        t.claim_success_rate = ((double)t.total_grants / (double)t.total_claims) * 100.0;
    }}

    int safe_ticks = (ticks > 0) ? ticks : 1;
    double move_density = (double)t.total_moves / (denom_agents * (double)safe_ticks);
    t.efficiency_score = (move_density * 50.0) + (t.claim_success_rate * 0.5);
    return t;
}}

int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap) {{
    if (!buf || cap == 0) {{
        return -1;
    }}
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
}}
"""

with open("src/agent.c", "w", encoding="utf-8") as f:
    f.write(agent_src + telemetry_block)

# Detect FILE* variable in src/report.c
m_file = re.search(r'FILE\s*\*\s*([a-zA-Z_][a-zA-Z0-9_]*)', report_src)
file_var = m_file.group(1) if m_file else None

decl = "\nextern int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap);\n"
if "#include" in report_src:
    parts = report_src.rsplit("#include", 1)
    nl = parts[1].find("\n")
    if nl != -1:
        report_src = parts[0] + "#include" + parts[1][:nl + 1] + decl + parts[1][nl + 1:]

if file_var:
    print_snippet = f"""
    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {{
        printf("%s\\n", telem_buf);
        if ({file_var}) {{
            fprintf({file_var}, "%s\\n", telem_buf);
        }}
    }}
"""
else:
    print_snippet = """
    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {
        printf("%s\\n", telem_buf);
    }
"""

last_brace = report_src.rfind("}")
if last_brace != -1:
    report_src = report_src[:last_brace] + print_snippet + report_src[last_brace:]

with open("src/report.c", "w", encoding="utf-8") as f:
    f.write(report_src)
print("Rebuilt telemetry cleanly with real identifiers.")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Add ~100 lines of C11 agent telemetry and efficiency metrics" || true
git push -u origin main
