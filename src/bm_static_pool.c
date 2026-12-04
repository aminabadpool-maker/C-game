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
