// Column major traversal. Identical fill and identical answer to bench_row,
// but consecutive accesses are N words apart, so each one lands on a different
// cache line. Once the array is larger than the cache every access misses.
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

    for (u32 j = 0; j < N; j++)            // measured traversal: column major
        for (u32 i = 0; i < N; i++) {
            sum += a[i * N + j];
            count++;
        }

    report(sum, count);
}
