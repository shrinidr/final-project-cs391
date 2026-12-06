# Cache testbench and benchmarks

Owner: Ayaan Dewani

## Running in Vivado

`cache_tb_cfg.sv` holds 18 named configurations, one module per run. Picking a
configuration means setting that module as the simulation top.

1. In the Sources window, right click a config such as `cfg_row_lat8` and
   choose **Set as Top**. Pick the wrapper, not `cache_tb`.
2. Run Simulation, Run Behavioral Simulation.
3. In the Tcl Console at the bottom, type:

```tcl
run all
```

Vivado runs 1000 ns on its own when the simulation launches, which prints
nothing. You have to type `run all` to get output.

### Running all 18 without clicking

Paste this into the Tcl Console:

```tcl
foreach cfg {cfg_row_lat1 cfg_col_lat1 cfg_row_lat8 cfg_col_lat8 \
             cfg_row_lat16 cfg_col_lat16 \
             cfg_row_line2 cfg_row_line4 cfg_row_line8 \
             cfg_col_line2 cfg_col_line4 cfg_col_line8 \
             cfg_ws_64 cfg_ws_128 cfg_ws_256 cfg_ws_512 cfg_ws_1024 \
             cfg_row_nostats} {
    set_property top $cfg [get_filesets sim_1]
    launch_simulation
    run all
    close_sim
}
```

Takes a few minutes. `cfg_ws_1024` alone is about 1.3 ms of simulated time.

## Reading the output

Each run prints one block:

```
RESULT_BEGIN
tag=col32_lat8
status=PASS
cycles=76543
instructions=8501
cpi=9.0040
axi.ar_instr=188
axi.ar_data=4096
cache.read_hits=10500
cache.read_misses=1072
cache.hit_rate_pct=83.34
check.sum_ok=1
RESULT_END
```

- **`status=PASS`** means the program computed the right answer. If this says
  FAIL, ignore every other number in the block.
- **`cycles`** is the headline performance number.
- **`axi.ar_instr` / `axi.ar_data`** are the reads that actually reached
  memory, split into instruction fetches and data. Counted on the bus,
  independently of anything the cache reports about itself.
- **`cache.read_misses`** is what the cache says about itself.

The bus counters and the cache counters measure the same thing from opposite
ends, so if they disagree, something is wrong.

Measured results are in `RESULTS_baseline.txt`.
