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
