#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

echo "=========================================================="
echo "1. AUDIT ACTIVE / IDLE & TELEMETRY COUNTERS IN src/"
echo "=========================================================="
grep -rn -E "Idle|Active|moves_count|claims_count|agent_telemetry" src/ || true

echo ""
echo "=========================================================="
echo "2. ADD C11 BARE-METAL STATIC POOL MODULE (src/bm_static_pool.*)"
echo "=========================================================="
cat <<'H_EOF' > src/bm_static_pool.h
#ifndef BM_STATIC_POOL_H
#define BM_STATIC_POOL_H

#include <stddef.h>
#include <stdint.h>

#define BM_POOL_CAP 256u

typedef struct {
    uint32_t id;
    int32_t x;
    int32_t y;
    uint32_t ticks_active;
} BmSlot;

typedef struct {
    BmSlot slots[BM_POOL_CAP];
    size_t count;
    uint64_t pushes;
    uint64_t pops;
    uint64_t bounds_rejects;
} BmStaticPool;

void bm_pool_init(BmStaticPool *p);
int bm_pool_push(BmStaticPool *p, BmSlot item);
int bm_pool_pop(BmStaticPool *p, BmSlot *out_item);

#endif /* BM_STATIC_POOL_H */
H_EOF

cat <<'C_EOF' > src/bm_static_pool.c
#include "bm_static_pool.h"

void bm_pool_init(BmStaticPool *p) {
    if (!p) {
        return;
    }
    p->count = 0u;
    p->pushes = 0u;
    p->pops = 0u;
    p->bounds_rejects = 0u;
}

int bm_pool_push(BmStaticPool *p, BmSlot item) {
    if (!p || p->count >= BM_POOL_CAP) {
        if (p) {
            p->bounds_rejects++;
        }
        return -1;
    }
    p->slots[p->count++] = item;
    p->pushes++;
    return 0;
}

int bm_pool_pop(BmStaticPool *p, BmSlot *out_item) {
    if (!p || !out_item || p->count == 0u) {
        if (p) {
            p->bounds_rejects++;
        }
        return -1;
    }
    *out_item = p->slots[--p->count];
    p->pops++;
    return 0;
}
C_EOF

cc -std=c11 -Wall -Wextra -Werror -O2 -c src/bm_static_pool.c -o /tmp/bm_static_pool.o
rm -f /tmp/bm_static_pool.o
echo "BmStaticPool compiled cleanly with -std=c11 -Wall -Wextra -Werror -O2."

echo ""
echo "=========================================================="
echo "3. 50-RUN x 2000-TICK STRESS TEST (100 AGENTS)"
echo "=========================================================="
make clean && make

runs=50
t0=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')

for i in $(seq 1 "$runs"); do
    ./c_game_sim >/dev/null || exit 1
    if grep -qE "Total Anomalies/Bugs Detected: [^0]" sim_report.txt; then
        echo "Anomaly detected on run $i!"
        cat sim_report.txt
        exit 1
    fi
done

t1=$(date +%s%3N 2>/dev/null || python3 -c 'import time; print(int(time.time()*1000))')
total_ms=$((t1 - t0))
avg_ms=$((total_ms / runs))
echo "Completed ${runs} runs x 2000 ticks in ${total_ms} ms (avg ${avg_ms} ms/run)."

./c_game_sim >/dev/null
echo ""
echo "--- Final sim_report.txt ---"
cat sim_report.txt

echo ""
echo "=========================================================="
echo "4. COMMIT & PUSH TO GITHUB (main)"
echo "=========================================================="
git add -A
git commit -m "Audit Active/Idle counters, add C11 BmStaticPool module, and run 50x2000-tick stress test" || true
git push -u origin main
echo "All done and pushed to GitHub."
