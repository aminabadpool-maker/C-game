#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
cd "$HOME/C-game"

# Remove accidental file named "0" if present
if [ -f "0" ]; then
    git rm -f "0" >/dev/null 2>&1 || rm -f "0"
    echo "Removed stray file '0'."
fi

cat <<'H_EOF' > src/bm_diag.h
#ifndef BM_DIAG_H
#define BM_DIAG_H

#include <stddef.h>
#include <stdint.h>
#include "bm_static_pool.h"

typedef struct {
    size_t capacity;
    size_t used;
    size_t free_slots;
    uint64_t total_ops;
    uint64_t rejects;
    double utilization_pct;
    double reject_rate_pct;
    int healthy;
} BmPoolDiag;

BmPoolDiag bm_diag_inspect(const BmStaticPool *pool);
int bm_diag_format_line(const BmStaticPool *pool, char *buf, size_t cap);

#endif /* BM_DIAG_H */
H_EOF

cat <<'C_EOF' > src/bm_diag.c
#include "bm_diag.h"
#include <stdio.h>

static double clamp_pct(double val) {
    if (val < 0.0) {
        return 0.0;
    }
    if (val > 100.0) {
        return 100.0;
    }
    return val;
}

BmPoolDiag bm_diag_inspect(const BmStaticPool *pool) {
    BmPoolDiag diag;
    diag.capacity = BM_POOL_CAP;
    diag.used = 0u;
    diag.free_slots = BM_POOL_CAP;
    diag.total_ops = 0u;
    diag.rejects = 0u;
    diag.utilization_pct = 0.0;
    diag.reject_rate_pct = 0.0;
    diag.healthy = 1;

    if (!pool) {
        diag.healthy = 0;
        return diag;
    }

    if (pool->count <= BM_POOL_CAP) {
        diag.used = pool->count;
        diag.free_slots = BM_POOL_CAP - pool->count;
    } else {
        diag.used = BM_POOL_CAP;
        diag.free_slots = 0u;
        diag.healthy = 0;
    }

    diag.total_ops = pool->pushes + pool->pops;
    diag.rejects = pool->bounds_rejects;

    if (BM_POOL_CAP > 0u) {
        double raw_util = ((double)diag.used / (double)BM_POOL_CAP) * 100.0;
        diag.utilization_pct = clamp_pct(raw_util);
    }

    uint64_t attempts = diag.total_ops + diag.rejects;
    if (attempts > 0u) {
        double raw_rej = ((double)diag.rejects / (double)attempts) * 100.0;
        diag.reject_rate_pct = clamp_pct(raw_rej);
    }

    if (diag.rejects > 0u) {
        diag.healthy = 0;
    }

    return diag;
}

int bm_diag_format_line(const BmStaticPool *pool, char *buf, size_t cap) {
    if (!buf || cap == 0u) {
        return -1;
    }

    BmPoolDiag d = bm_diag_inspect(pool);
    return snprintf(
        buf,
        cap,
        "BM-Pool -> Used:%zu/%zu Free:%zu Ops:%llu Rejects:%llu Util:%.1f%% Healthy:%s",
        d.used,
        d.capacity,
        d.free_slots,
        (unsigned long long)d.total_ops,
        (unsigned long long)d.rejects,
        d.utilization_pct,
        d.healthy ? "OK" : "WARN"
    );
}
C_EOF

lines_added=$(wc -l < src/bm_diag.h && wc -l < src/bm_diag.c | awk '{s+=$1} END{print s}')
total_diag_lines=$(( $(wc -l < src/bm_diag.h) + $(wc -l < src/bm_diag.c) ))
echo "Total lines in src/bm_diag.{h,c}: ${total_diag_lines}"

tmp_obj="${TMPDIR:-$HOME/.tmp}/bm_diag.o"
cc -std=c11 -Wall -Wextra -Werror -O2 -Isrc -c src/bm_diag.c -o "$tmp_obj"
rm -f "$tmp_obj"
echo "Compiled src/bm_diag.c cleanly with -std=c11 -Wall -Wextra -Werror -O2."

make clean && make
./c_game_sim >/dev/null
cat sim_report.txt

git add -A
git commit -m "Add ~100 lines of bare-metal static pool diagnostics (bm_diag)" || true
git push -u origin main
echo "Pushed ~100 new C11 lines to GitHub main."
