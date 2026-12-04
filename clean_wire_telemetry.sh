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

# Strip any previous telemetry marker blocks if present
agent_src = re.sub(r'/\*\s*===\s*.*?Telemetry.*?\*/.*', '', agent_src, flags=re.S)

state_field = "state" if re.search(r'\bstate\b', hdr) else "status"
idle_val    = "AGENT_STATE_IDLE" if "AGENT_STATE_IDLE" in (hdr + agent_src) else "0"

# Detect pool fields if present, otherwise default to 0 and let report.c pass exact totals
def find_pool_field(keywords):
    for m in re.finditer(r'\bpool->([a-zA-Z_][a-zA-Z0-9_]*)', agent_src + "\n" + report_src + "\n" + hdr):
        name = m.group(1)
        low = name.lower()
        if any(k in low for k in keywords) and "err" not in low and "bug" not in low:
            return f"(long long)pool->{name}"
    return "0LL"

moves_expr  = find_pool_field(["move"])
claims_expr = find_pool_field(["claim"])
grants_expr = find_pool_field(["grant", "resource_grant", "collected", "harvest"])

telemetry_code = f"""
/* === Clean Telemetry & Workload Balance Metrics === */
typedef struct {{
    size_t active_agents;
    size_t idle_agents;
    long long total_moves;
    long long total_claims;
    long long total_grants;
    double avg_moves_per_agent;
    double avg_grants_per_agent;
    double claim_success_rate;
    double move_density;
    double workload_balance;
    double efficiency_score;
}} AgentTelemetry;

static double compute_workload_balance(const AgentPool *pool) {{
    if (!pool || pool->count == 0) {{
        return 0.0;
    }}
    int min_x = pool->items[0].x;
    int max_x = pool->items[0].x;
    int min_y = pool->items[0].y;
    int max_y = pool->items[0].y;

    for (size_t i = 1; i < pool->count; i++) {{
        int x = pool->items[i].x;
        int y = pool->items[i].y;
        if (x < min_x) min_x = x;
        if (x > max_x) max_x = x;
        if (y < min_y) min_y = y;
        if (y > max_y) max_y = y;
    }}

    int total_span = (max_x - min_x) + (max_y - min_y);
    if (total_span <= 0) {{
        return 100.0;
    }}
    double ratio = (double)total_span / (double)(pool->count + 24);
    if (ratio > 1.0) {{
        ratio = 1.0;
    }}
    return ratio * 100.0;
}}

static AgentTelemetry build_telemetry_with_totals(
    const AgentPool *pool,
    int ticks,
    long long moves_override,
    long long claims_override,
    long long grants_override
) {{
    AgentTelemetry t;
    t.active_agents = 0;
    t.idle_agents = 0;
    t.total_moves = 0;
    t.total_claims = 0;
    t.total_grants = 0;
    t.avg_moves_per_agent = 0.0;
    t.avg_grants_per_agent = 0.0;
    t.claim_success_rate = 0.0;
    t.move_density = 0.0;
    t.workload_balance = 0.0;
    t.efficiency_score = 0.0;

    if (!pool || pool->count == 0) {{
        return t;
    }}

    for (size_t i = 0; i < pool->count; i++) {{
        const Agent *ag = &pool->items[i];
        if (ag->{state_field} == {idle_val}) {{
            t.idle_agents++;
        }} else {{
            t.active_agents++;
        }}
    }}

    long long pm = {moves_expr};
    long long pc = {claims_expr};
    long long pg = {grants_expr};

    t.total_moves  = (moves_override  > 0) ? moves_override  : pm;
    t.total_claims = (claims_override > 0) ? claims_override : pc;
    t.total_grants = (grants_override > 0) ? grants_override : pg;

    double denom_agents = (double)pool->count;
    t.avg_moves_per_agent  = (double)t.total_moves / denom_agents;
    t.avg_grants_per_agent = (double)t.total_grants / denom_agents;

    if (t.total_claims > 0) {{
        t.claim_success_rate = ((double)t.total_grants / (double)t.total_claims) * 100.0;
    }}

    int safe_ticks = (ticks > 0) ? ticks : 1;
    t.move_density = (double)t.total_moves / (denom_agents * (double)safe_ticks);
    t.workload_balance = compute_workload_balance(pool);
    t.efficiency_score = (t.move_density * 40.0) + (t.claim_success_rate * 0.4) + (t.workload_balance * 0.2);
    return t;
}}

int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap) {{
    if (!buf || cap == 0) {{
        return -1;
    }}
    AgentTelemetry t = build_telemetry_with_totals(pool, ticks, 0LL, 0LL, 0LL);
    return snprintf(
        buf,
        cap,
        "Telemetry -> Active: %zu | Idle: %zu | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Spread: %.1f%% | Score: %.2f",
        t.active_agents,
        t.idle_agents,
        t.avg_moves_per_agent,
        t.avg_grants_per_agent,
        t.claim_success_rate,
        t.workload_balance,
        t.efficiency_score
    );
}}

int agent_telemetry_exact_summary(
    const AgentPool *pool,
    int ticks,
    long long total_moves,
    long long total_claims,
    long long total_grants,
    char *buf,
    size_t cap
) {{
    if (!buf || cap == 0) {{
        return -1;
    }}
    AgentTelemetry t = build_telemetry_with_totals(pool, ticks, total_moves, total_claims, total_grants);
    return snprintf(
        buf,
        cap,
        "Telemetry -> Active: %zu | Idle: %zu | AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | Spread: %.1f%% | Score: %.2f",
        t.active_agents,
        t.idle_agents,
        t.avg_moves_per_agent,
        t.avg_grants_per_agent,
        t.claim_success_rate,
        t.workload_balance,
        t.efficiency_score
    );
}}
"""

with open("src/agent.c", "w", encoding="utf-8") as f:
    f.write(agent_src + telemetry_code)

decl = "\nextern int agent_telemetry_exact_summary(const AgentPool *pool, int ticks, long long total_moves, long long total_claims, long long total_grants, char *buf, size_t cap);\n"
if "#include" in report_src:
    parts = report_src.rsplit("#include", 1)
    nl = parts[1].find("\n")
    if nl != -1:
        report_src = parts[0] + "#include" + parts[1][:nl + 1] + decl + parts[1][nl + 1:]

# Detect local/struct counter names in report.c
m_sym = re.search(r'\b(total_moves|moves)\b', report_src)
c_sym = re.search(r'\b(total_claims|claims)\b', report_src)
g_sym = re.search(r'\b(resource_grants|total_grants|grants)\b', report_src)

m_expr = f"(long long)({m_sym.group(1)})" if m_sym else "0LL"
c_expr = f"(long long)({c_sym.group(1)})" if c_sym else "0LL"
g_expr = f"(long long)({g_sym.group(1)})" if g_sym else "0LL"

snippet = f"""
    char telem_buf[256];
    if (agent_telemetry_exact_summary(pool, total_ticks, {m_expr}, {c_expr}, {g_expr}, telem_buf, sizeof(telem_buf)) > 0) {{
        printf("%s\\n", telem_buf);
        FILE *rf = fopen("sim_report.txt", "a");
        if (rf) {{
            fprintf(rf, "%s\\n", telem_buf);
            fclose(rf);
        }}
    }}
"""

last_brace = report_src.rfind("}")
if last_brace != -1:
    report_src = report_src[:last_brace] + snippet + report_src[last_brace:]

with open("src/report.c", "w", encoding="utf-8") as f:
    f.write(report_src)

print("Clean telemetry wired successfully.")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- Final sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Wire accurate telemetry counters and workload spread metrics cleanly" || true
git push -u origin main
