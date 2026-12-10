#include "bm_sim_events.h"
#include "bm_diag.h"
#include <stdbool.h>
#include <stdio.h>

void bm_sim_events_reset(BmStaticPool *pool) {
    if (!pool) {
        return;
    }
    bm_pool_init(pool);
}

void bm_sim_record_event(BmStaticPool *pool, BmSimEventKind kind, int tick, int x, int y, uint32_t metric) {
    if (!pool || pool->count >= BM_POOL_CAP) {
        return;
    }

    uint32_t safe_tick = (tick > 0) ? (uint32_t)tick : 0u;
    uint32_t tick_stride = (safe_tick > 4096u) ? 4096u : ((safe_tick > 1024u) ? 2048u : 1024u);
    uint32_t metric_stride = (metric > 2048u) ? 2048u : ((metric > 512u) ? 1024u : 512u);

    bool keep_event = (metric == 1u)
                      || ((metric > 0u) && ((metric % metric_stride) == 0u))
                      || ((safe_tick > 0u) && ((safe_tick % tick_stride) == 0u));
    if (!keep_event) {
        return;
    }

    BmSlot slot;
    slot.id = ((uint32_t)kind * 1000000u) + (safe_tick % 1000000u);
    slot.x = (int32_t)x;
    slot.y = (int32_t)y;
    slot.ticks_active = metric;
    (void)bm_pool_push(pool, slot);
}

int bm_sim_events_summary(const BmStaticPool *pool, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    if (!pool) {
        return snprintf(buf, cap, "PoolEvents -> uninitialized");
    }
    char diag_line[160];
    bm_diag_format_line(pool, diag_line, sizeof(diag_line));
    return snprintf(buf, cap, "PoolEvents -> %s", diag_line);
}
