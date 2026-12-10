#ifndef C_GAME_BM_SIM_EVENTS_H
#define C_GAME_BM_SIM_EVENTS_H

#include <stddef.h>
#include <stdint.h>
#include "bm_static_pool.h"

typedef enum {
    BM_EVT_BOUNDARY = 1,
    BM_EVT_RESOURCE = 2,
    BM_EVT_CONFLICT = 3,
    BM_EVT_BURST    = 4
} BmSimEventKind;

void bm_sim_events_reset(BmStaticPool *pool);
void bm_sim_record_event(BmStaticPool *pool, BmSimEventKind kind, int tick, int x, int y, uint32_t metric);
int bm_sim_events_summary(const BmStaticPool *pool, char *buf, size_t cap);

#endif
