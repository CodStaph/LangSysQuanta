/* c-ref/scheduler-priority.c — the scheduler maintenance variant (S4-5):
 * the base round-robin scheduler + priority preemption (a high-priority
 * task preempts a low one at the tick boundary).
 *
 * Build: clang -O2 -o scheduler-priority.exe scheduler-priority.c
 */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define NTASK 3

typedef struct {
    const char *name;
    int prio;   /* the maintenance field: 0 = low, 1 = high */
    int remaining;
    int done;
} Task;

/* the scheduler: each tick, the highest-priority non-done task runs;
 * a high-priority arrival preempts (the low task's remaining is kept) */
static int run_tick(Task *tasks, int n, const char **out) {
    int best = -1;
    for (int i = 0; i < n; i++) {
        if (tasks[i].done) continue;
        if (best < 0 || tasks[i].prio > tasks[best].prio) best = i;
    }
    if (best < 0) return 0;
    tasks[best].remaining--;
    *out = tasks[best].name;
    if (tasks[best].remaining <= 0) tasks[best].done = 1;
    return 1;
}

int main(void) {
    Task tasks[NTASK] = {
        {"low", 0, 2, 0},
        {"high", 1, 1, 0},
        {"mid", 0, 1, 0},
    };
    const char *order[8];
    int n = 0;
    const char *who;
    while (run_tick(tasks, NTASK, &who)) {
        if (n < 8) order[n++] = who;
    }
    /* priority order: high first, then the low pair, then mid */
    if (n != 4) return 2;
    if (strcmp(order[0], "high") || strcmp(order[1], "low")
        || strcmp(order[2], "low") || strcmp(order[3], "mid"))
        return 3;
    return 0;
}
