# Area comparison

| Configuration | Data array in | Design cells | Cache cells | Core cells | Flip-flops (FDRE+FDSE) | Logic LUTs (LUT1–6) | MUXF7+MUXF8 | LUTRAM primitives |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| No cache (estimate) | — | ~2,060 | 0 | ~1,740 | not measured | not measured | not measured | not measured |
| Registers, two write ports | Flip-flops | 24,408 | 22,170 | 1,915 | 8,972 | 13,534 | 1,526 | 15 |
| Registers, one write port (2D array) | Flip-flops | 15,711 | 13,594 | 1,794 | 8,875 | 4,912 | 1,548 | 15 |
| LUTRAM | LUTRAM | 2,449 | 387 | 1,740 | 682 | 1,357 | 2 | 47 |

