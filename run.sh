#!/usr/bin/env bash
# Compile and run one point of the results matrix, printing its RESULT block.
#
#   ./run.sh HEX=bench_row_32.hex TAG=row32 SUM=0x0007FE00 COUNT=1024 \
#            MEM_LATENCY=8 L1_LINES=64 L1_LINE_WORDS=4
set -euo pipefail
declare -A P=( [HEX]=bench_row_32.hex [TAG]=run [SUM]=32\'h0007FE00 [COUNT]=1024
               [MEM_LATENCY]=1 [L1_LINES]=64 [L1_LINE_WORDS]=4 [SB_DEPTH]=4
               [CACHE_STATS]=1 [LOAD_BYTES]=4096 )
for kv in "$@"; do P[${kv%%=*}]=${kv#*=}; done
SUM=${P[SUM]}; [[ $SUM == 0x* ]] && SUM="32'h${SUM#0x}"

iverilog -g2012 -s cache_tb -o .run.vvp \
  -Pcache_tb.HEX_PATH=\"${P[HEX]}\" \
  -Pcache_tb.TAG=\"${P[TAG]}\" \
  -Pcache_tb.GOLDEN_SUM="$SUM" \
  -Pcache_tb.GOLDEN_COUNT=${P[COUNT]} \
  -Pcache_tb.LOAD_BYTES=${P[LOAD_BYTES]} \
  -Pcache_tb.MEM_LATENCY=${P[MEM_LATENCY]} \
  -Pcache_tb.L1_LINES=${P[L1_LINES]} \
  -Pcache_tb.L1_LINE_WORDS=${P[L1_LINE_WORDS]} \
  -Pcache_tb.SB_DEPTH=${P[SB_DEPTH]} \
  -Pcache_tb.CACHE_STATS=${P[CACHE_STATS]} \
  cache_tb.sv axi_bram_sim.sv picorv32.sv picorv32_cache.sv 2>&1 | grep -v "sorry:" || true
vvp .run.vvp 2>&1 | sed -n '/RESULT_BEGIN/,/RESULT_END/p'
