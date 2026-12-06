// Working set sweep. Walks WS_WORDS words sequentially, PASSES times.
// Build it at several WS_WORDS to find the knee: while the working set fits in
// the cache the later passes are almost all hits, and once it does not fit
// every pass refetches from memory.
#include "common.h"
#ifndef WS_WORDS
#define WS_WORDS 1024
#endif
#ifndef PASSES
#define PASSES 4
#endif

void main(void) {
    volatile u32 *a = ARRAY;
    u32 sum = 0, count = 0;

    for (u32 i = 0; i < WS_WORDS; i++)
        a[i] = i;

    for (u32 p = 0; p < PASSES; p++)
        for (u32 i = 0; i < WS_WORDS; i++) {
            sum += a[i];
            count++;
        }

    report(sum, count);
}
