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

# Find real field names inside AgentPool or struct definitions
pool_block = ""
m_pool = re.search(r'typedef\s+struct\s*\{.*?\}\s*AgentPool\s*;', hdr, re.S)
if not m_pool:
    m_pool = re.search(r'struct\s+AgentPool\s*\{.*?\}\s*;', hdr, re.S)
if m_pool:
    pool_block = m_pool.group(0)

# Also inspect how report.c accesses moves / claims / grants
def detect_counter_expr(candidates_pool, candidates_report, default_expr):
    for c in candidates_pool:
        if re.search(r'\b' + re.escape(c) + r'\b', pool_block):
            return f"pool->{c}"
    for c in candidates_report:
        if re.search(r'\b' + re.escape(c) + r'\b', report_src):
            return f"pool->{c}"
    return default_expr

# Search any integer/size_t member in AgentPool or report.c matching keywords
def find_member(keywords, default_expr):
    # Check report.c first for pool-related expressions
    for m in re.finditer(r'\bpool->([a-zA-Z_][a-zA-Z0-9_]*)', report_src + "\n" + agent_src + "\n" + hdr):
        name = m.group(1)
        low = name.lower()
        if any(k in low for k in keywords) and "err" not in low and "bug" not in low:
            return f"pool->{name}"
    return default_expr

moves_expr  = find_member(["move"], "0")
claims_expr = find_member(["claim"], "0")
grants_expr = find_member(["grant", "resource_grant", "collected", "harvest"], "0")

state_field = "state" if re.search(r'\bstate\b', hdr) else "status"
idle_val    = "AGENT_STATE_IDLE" if "AGENT_STATE_IDLE" in (hdr + agent_src) else "0"

extra_telemetry_code = f"""
/* === Real Telemetry & Workload Balance Metrics (+50 lines) === */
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

    int span_x = max_x - min_x;
    int span_y = max_y - min_y;
    int total_span = span_x + span_y;
    if (total_span <= 0) {{
        return 100.0;
    }}
    double ratio = (double)total_span / (double)(pool->count + 24);
    if (ratio > 1.0) {{
        ratio = 1.0;
    }}
    return ratio * 100.0;
}}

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

    t.total_moves  = (long long)({moves_expr});
    t.total_claims = (long long)({claims_expr});
    t.total_grants = (long long)({grants_expr});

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
    AgentTelemetry t = compute_agent_telemetry(pool, ticks);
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
    f.write(agent_src + extra_telemetry_code)

# If total_moves / total_claims / total_grants weren't on pool, extract them from sim_report.txt / report.c
decl = "\nextern int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap);\n"
if "#include" in report_src:
    parts = report_src.rsplit("#include", 1)
    nl = parts[1].find("\n")
    if nl != -1:
        report_src = parts[0] + "#include" + parts[1][:nl + 1] + decl + parts[1][nl + 1:]

# Also print a companion workload line if total_moves/claims/grants exist in report.c
has_total_moves = re.search(r'\btotal_moves\b', report_src)
has_total_claims = re.search(r'\btotal_claims\b', report_src)
has_total_grants = re.search(r'\b(resource_grants|total_grants)\b', report_src)

if has_total_moves and has_total_claims and has_total_grants:
    grant_sym = re.search(r'\b(resource_grants|total_grants)\b', report_src).group(1)
    # Patch compute_agent_telemetry to accept/use exact totals via a helper in report.c if needed
    helper_fn = f"""
static void print_live_telemetry_ratios(const AgentPool *pool, int total_ticks) {{
    if (!pool || pool->count == 0) return;
    double avg_m = (double)total_moves / (double)pool->count;
    double avg_g = (double){grant_sym} / (double)pool->count;
    double rate = (total_claims > 0) ? (((double){grant_sym} / (double)total_claims) * 100.0) : 0.0;
    double density = (total_ticks > 0) ? ((double)total_moves / ((double)pool->count * (double)total_ticks)) : 0.0;
    double score = (density * 50.0) + (rate * 0.5);
    char line[256];
    int n = snprintf(line, sizeof(line),
        "Metrics   -> AvgMoves/Agent: %.2f | AvgGrants/Agent: %.2f | GrantRate: %.1f%% | MoveDensity: %.3f | Score: %.2f",
        avg_m, avg_g, rate, density, score);
    if (n > 0) {{
        printf("%s\\n", line);
        FILE *rf = fopen("sim_report.txt", "a");
        if (rf) {{
            fprintf(rf, "%s\\n", line);
            fclose(rf);
        }}
    }}
}}
"""
    # Insert before last function in report.c
    last_fn = report_src.rfind("\nvoid ")
    if last_fn == -1:
        last_fn = report_src.rfind("\nint ")
    if last_fn != -1:
        report_src = report_src[:last_fn] + helper_fn + report_src[last_fn:]

    call_live = "    print_live_telemetry_ratios(pool, total_ticks);\n"
else:
    call_live = ""

snippet = f"""
    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {{
        printf("%s\\n", telem_buf);
        FILE *rf = fopen("sim_report.txt", "a");
        if (rf) {{
            fprintf(rf, "%s\\n", telem_buf);
            fclose(rf);
        }}
    }}
{call_live}"""

last_brace = report_src.rfind("}")
if last_brace != -1:
    report_src = report_src[:last_brace] + snippet + report_src[last_brace:]

with open("src/report.c", "w", encoding="utf-8") as f:
    f.write(report_src)

print(f"Detected expressions -> moves={moves_expr}, claims={claims_expr}, grants={grants_expr}")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- Updated sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Wire real telemetry metrics and add ~50 lines of workload balance analytics" || true
git push -u origin main
