// Row major traversal. Walks the array in the order it is laid out in memory,
// so each cache line is fetched once and then used for every word in it.
// With L1_LINE_WORDS = 4 this should miss on one access in four.
#include "common.h"
#ifndef N
#define N 32
#endif

void main(void) {
    volatile u32 *a = ARRAY;
    u32 sum = 0, count = 0;

    for (u32 i = 0; i < N; i++)            // fill, identical in both benchmarks
        for (u32 j = 0; j < N; j++)
            a[i * N + j] = i * N + j;

    for (u32 i = 0; i < N; i++)            // measured traversal: row major
        for (u32 j = 0; j < N; j++) {
            sum += a[i * N + j];
            count++;
        }

    report(sum, count);
}
