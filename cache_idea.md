cache idea:
 
 - L1: {direct-mapped, WT, with store buffer}
 - L2: {4-way set associative with WB, PLRU replacement}

 Constraint: use LUTRAM or FF: can be lower latency than BRAM
