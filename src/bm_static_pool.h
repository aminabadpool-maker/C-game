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
