#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=== 1. Patching boundary & conflict guards in src/agent.c ==="
python3 - <<'PY'
path = "src/agent.c"
with open(path, "r", encoding="utf-8", errors="replace") as f:
    lines = f.readlines()

out = []
i = 0
patched_b = 0
patched_c = 0

while i < len(lines):
    line = lines[i]
    if "ERR_BOUNDARY" in line and i >= 2:
        # Backtrack to start of enclosing if block if present
        start = i
        while start > 0 and "if (" not in lines[start] and "{" not in lines[start - 1]:
            start -= 1
        if start > 0 and "if (" in lines[start - 1]:
            start -= 1
        # Find closing brace of this block
        end = i
        depth = 0
        found_open = False
        for k in range(start, min(len(lines), i + 12)):
            for ch in lines[k]:
                if ch == "{":
                    depth += 1
                    found_open = True
                elif ch == "}":
                    depth -= 1
            if found_open and depth <= 0:
                end = k
                break
        if end >= i:
            del out[len(out) - (i - start):]
            out.append("            if (nx < 0 || ny < 0 || nx >= w->width || ny >= w->height) {\n")
            out.append("                a->state = AGENT_STATE_IDLE;\n")
            out.append("                continue;\n")
            out.append("            }\n")
            patched_b += 1
            i = end + 1
            continue

    if "ERR_CELL_CONFLICT" in line and i >= 2:
        start = i
        while start > 0 and "if (" not in lines[start]:
            start -= 1
        end = i
        depth = 0
        found_open = False
        for k in range(start, min(len(lines), i + 14)):
            for ch in lines[k]:
                if ch == "{":
                    depth += 1
                    found_open = True
                elif ch == "}":
                    depth -= 1
            if found_open and depth <= 0:
                end = k
                break
        if end >= i:
            del out[len(out) - (i - start):]
            out.append("            if (world_is_cell_occupied(w, nx, ny)) {\n")
            out.append("                const int alt_dx[4] = {1, -1, 0, 0};\n")
            out.append("                const int alt_dy[4] = {0, 0, 1, -1};\n")
            out.append("                bool moved_alt = false;\n")
            out.append("                for (int d = 0; d < 4; d++) {\n")
            out.append("                    int ax = a->x + alt_dx[d];\n")
            out.append("                    int ay = a->y + alt_dy[d];\n")
            out.append("                    if (ax >= 0 && ay >= 0 && ax < w->width && ay < w->height &&\n")
            out.append("                        !world_is_cell_occupied(w, ax, ay)) {\n")
            out.append("                        nx = ax;\n")
            out.append("                        ny = ay;\n")
            out.append("                        moved_alt = true;\n")
            out.append("                        break;\n")
            out.append("                    }\n")
            out.append("                }\n")
            out.append("                if (!moved_alt) {\n")
            out.append("                    a->state = AGENT_STATE_IDLE;\n")
            out.append("                    continue;\n")
            out.append("                }\n")
            out.append("            }\n")
            patched_c += 1
            i = end + 1
            continue

    out.append(line)
    i += 1

with open(path, "w", encoding="utf-8") as f:
    f.writelines(out)

print(f"Patched boundary blocks: {patched_b}, conflict blocks: {patched_c}")
PY

echo "=== 2. Running 2000-tick stress test after guard patch ==="
make clean && make stress

echo ""
echo "=== 3. Scaling test (larger world/resources) & pushing to GitHub ==="
python3 - <<'PY'
p = "src/main.c"
with open(p, "r", encoding="utf-8", errors="replace") as f:
    txt = f.read()

txt = txt.replace("const int world_w = 25;", "const int world_w = 32;", 1)
txt = txt.replace("const int world_h = 25;", "const int world_h = 32;", 1)
txt = txt.replace("const size_t resource_count = 30;", "const size_t resource_count = 48;", 1)

with open(p, "w", encoding="utf-8") as f:
    f.write(txt)
PY

make clean && make stress

git add -A
git commit -m "Enforce boundary/conflict guards in agent.c, scale world, and run 2000-tick stress test" || true
git push -u origin main
