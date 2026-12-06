// =============================================================================
// common.h - shared memory map and result protocol for the cache benchmarks
//
// Every benchmark ends by writing three words at RESULT_BASE:
//   +0  checksum   the accumulated sum
//   +4  count      how many elements it summed
//   +8  DONE_MAGIC written last, so the testbench can tell a finished run from
//                  a run that died partway
//
// The fills are a[i] = i, so the checksum has a closed form the testbench can
// recompute independently: sum = count*(count-1)/2, modulo 2^32. That is what
// makes it a golden value rather than the program marking its own homework.
// =============================================================================
#ifndef COMMON_H
#define COMMON_H

typedef unsigned int u32;

#define RESULT_BASE  0x00010000u
#define ARRAY_BASE   0x00020000u
#define DONE_MAGIC   0x600DC0DEu

#define RESULT ((volatile u32 *)RESULT_BASE)
#define ARRAY  ((volatile u32 *)ARRAY_BASE)

static inline void report(u32 checksum, u32 count) {
    RESULT[0] = checksum;
    RESULT[1] = count;
    RESULT[2] = DONE_MAGIC;   // last, so a partial run never looks complete
}

#endif
