#ifndef REPORT_H
#define REPORT_H

#include "agent.h"
#include "world.h"

void report_print_and_save(const World *w, const AgentPool *pool, int total_ticks, unsigned int seed, const char *filepath);

#endif
