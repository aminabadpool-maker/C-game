#include "agent_diag.h"
#include <stdio.h>

AgentJamStats agent_diag_compute_jam(const AgentPool *pool, const World *w) {
    AgentJamStats st;
    st.stuck_agents = 0;
    st.total_moves = 0LL;
    st.collision_to_move_pct = 0.0;

    if (!pool) {
        return st;
    }

    for (size_t i = 0; i < pool->count; i++) {
        const Agent *a = &pool->items[i];
        st.total_moves += (long long)a->moves_count;
        if (a->moves_count == 0) {
            st.stuck_agents += 1;
        }
    }

    if (w && st.total_moves > 0LL) {
        st.collision_to_move_pct = ((double)w->total_collisions / (double)st.total_moves) * 100.0;
    }

    return st;
}

int agent_diag_format_jam(const AgentPool *pool, const World *w, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return -1;
    }
    AgentJamStats st = agent_diag_compute_jam(pool, w);
    return snprintf(
        buf,
        cap,
        "JamStats -> StuckAgents: %d | Moves: %lld | Collision/Move: %.2f%%",
        st.stuck_agents,
        st.total_moves,
        st.collision_to_move_pct
    );
}
