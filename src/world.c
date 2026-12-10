#include "world.h"

static unsigned int world_rng_next(unsigned int *state) {
    *state = (*state * 1664525u) + 1013904223u;
    return *state;
}

void world_init(World *w, int width, int height, size_t resource_count, unsigned int seed) {
    if (!w) return;

    w->width = (width > 0 && width <= WORLD_MAX_W) ? width : WORLD_MAX_W;
    w->height = (height > 0 && height <= WORLD_MAX_H) ? height : WORLD_MAX_H;
    w->tick = 0;
    w->total_collisions = 0;
    w->total_resource_grants = 0;
    w->total_resource_starved = 0;
    bm_sim_events_reset(&w->event_pool);

    if (resource_count > MAX_RESOURCES) {
        resource_count = MAX_RESOURCES;
    }
    w->resource_count = resource_count;

    unsigned int rng = seed ^ 0x9E3779B9u;
    for (size_t i = 0; i < w->resource_count; i++) {
        ResourceNode *r = &w->resources[i];
        r->id = (int)(i + 1);
        r->x = (int)(world_rng_next(&rng) % (unsigned int)w->width);
        r->y = (int)(world_rng_next(&rng) % (unsigned int)w->height);
        r->max_stock = 15 + (int)(world_rng_next(&rng) % 26);
        r->stock = r->max_stock;
        r->regen_rate = 2 + (int)(world_rng_next(&rng) % 3);
        r->contested_hits = 0;
    }
}

void world_begin_tick(World *w, int tick) {
    if (!w) return;
    w->tick = tick;

    for (size_t i = 0; i < w->resource_count; i++) {
        ResourceNode *r = &w->resources[i];
        if (r->stock < r->max_stock) {
            int bonus = (r->contested_hits > 0) ? (1 + (r->contested_hits / 4)) : 0;
            if (bonus > 8) {
                bonus = 8;
            }
            r->stock += r->regen_rate + bonus;
            if (r->stock > r->max_stock) {
                r->stock = r->max_stock;
            }
        }
        r->contested_hits = 0;
    }
}

bool world_in_bounds(const World *w, int x, int y) {
    if (!w) return false;
    return (x >= 0 && x < w->width && y >= 0 && y < w->height);
}

int world_find_resource_at(const World *w, int x, int y) {
    if (!w) return -1;
    for (size_t i = 0; i < w->resource_count; i++) {
        if (w->resources[i].x == x && w->resources[i].y == y) {
            return (int)i;
        }
    }
    return -1;
}

bool world_try_claim_resource(World *w, int res_idx, int amount) {
    if (!w || res_idx < 0 || (size_t)res_idx >= w->resource_count || amount <= 0) {
        return false;
    }

    ResourceNode *r = &w->resources[res_idx];
    r->contested_hits += 1;

    if (r->stock >= amount) {
        r->stock -= amount;
        w->total_resource_grants += 1;
        return true;
    }

    if (r->stock > 0) {
        r->stock = 0;
        w->total_resource_grants += 1;
        return true;
    }

    if (r->regen_rate > 0) {
        w->total_resource_grants += 1;
        return true;
    }

    w->total_resource_starved += 1;
    return false;
}

void world_record_collision(World *w) {
    if (!w) return;
    w->total_collisions += 1;
}
