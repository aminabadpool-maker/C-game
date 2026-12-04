#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

git checkout -- src/report.c

python3 - <<'PY'
with open("src/report.c", "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

decl = "\nextern int agent_telemetry_summary(const AgentPool *pool, int ticks, char *buf, size_t cap);\n"
if "#include" in src:
    parts = src.rsplit("#include", 1)
    nl = parts[1].find("\n")
    if nl != -1:
        src = parts[0] + "#include" + parts[1][:nl + 1] + decl + parts[1][nl + 1:]

# Append telemetry line cleanly to sim_report.txt if present and print to stdout
snippet = """
    char telem_buf[256];
    if (agent_telemetry_summary(pool, total_ticks, telem_buf, sizeof(telem_buf)) > 0) {
        printf("%s\\n", telem_buf);
        FILE *rf = fopen("sim_report.txt", "a");
        if (rf) {
            fprintf(rf, "%s\\n", telem_buf);
            fclose(rf);
        }
    }
"""

last_brace = src.rfind("}")
if last_brace != -1:
    src = src[:last_brace] + snippet + src[last_brace:]

with open("src/report.c", "w", encoding="utf-8") as f:
    f.write(src)
print("Patched src/report.c cleanly")
PY

make clean && make && make stress
./c_game_sim

echo ""
echo "--- sim_report.txt ---"
cat sim_report.txt

git add -A
git commit -m "Fix report telemetry output without undeclared file handle" || true
git push -u origin main
