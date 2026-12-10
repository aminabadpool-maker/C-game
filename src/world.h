#ifndef WORLD_H
#define WORLD_H

#include <stdbool.h>
#include "bm_sim_events.h"
#include <stddef.h>

#define WORLD_MAX_W 100
#define WORLD_MAX_H 100
#define MAX_RESOURCES 120

typedef struct {
    int id;
    int x;
    int y;
    int stock;
    int max_stock;
    int regen_rate;
    int contested_hits;
} ResourceNode;

typedef struct {
    int width;
    int height;
    int tick;
    ResourceNode resources[MAX_RESOURCES];
    size_t resource_count;
    int total_collisions;
    int total_resource_grants;
    int total_resource_starved;
    BmStaticPool event_pool;
} World;

void world_init(World *w, int width, int height, size_t resource_count, unsigned int seed);
void world_begin_tick(World *w, int tick);
bool world_in_bounds(const World *w, int x, int y);
int world_find_resource_at(const World *w, int x, int y);
bool world_try_claim_resource(World *w, int res_idx, int amount);
void world_record_collision(World *w);

#endif
