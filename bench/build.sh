#!/usr/bin/env bash
# Build a benchmark into the byte-per-word .hex the testbench loads, and print
# the golden checksum and count to pass to the testbench as parameters.
#
#   ./build.sh bench_row.c  N=32
#   ./build.sh bench_ws.c   WS_WORDS=256 PASSES=4
set -euo pipefail

SRC=$1; shift
BASE=$(basename "$SRC" .c)
DEFS=(); TAG=""
for kv in "$@"; do DEFS+=("-D${kv%%=*}=${kv#*=}"); TAG="${TAG}_${kv#*=}"; done
OUT="${BASE}${TAG}"

riscv64-linux-gnu-gcc -march=rv32i -mabi=ilp32 -O2 -ffreestanding -nostdlib \
    -nostartfiles -fno-builtin -no-pie -static -Wl,--build-id=none -Wl,--no-warn-rwx-segments \
    -T link.ld "${DEFS[@]}" start.S "$SRC" -o "$OUT.elf"
riscv64-linux-gnu-objcopy -O binary "$OUT.elf" "$OUT.bin"
od -An -tx1 -v -w4 "$OUT.bin" | sed 's/^ //; s/$/ /' > "$OUT.hex"

python3 -I - "$SRC" "$OUT" "$@" <<'PY'
import sys
src, out = sys.argv[1], sys.argv[2]
d = dict(kv.split('=') for kv in sys.argv[3:])
M32 = 1 << 32
if 'ws' in src:
    m, p = int(d.get('WS_WORDS', 1024)), int(d.get('PASSES', 4))
    count, csum = p * m, (p * (m * (m - 1) // 2)) % M32
else:
    n = int(d.get('N', 32)); m = n * n
    count, csum = m, (m * (m - 1) // 2) % M32
import os
sz = os.path.getsize(out + '.bin')
print(f"{out}.hex  image={sz}B  GOLDEN_SUM=32'h{csum:08X}  GOLDEN_COUNT={count}")
PY
