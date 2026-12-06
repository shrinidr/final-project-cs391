`timescale 1ns / 1ps
// =============================================================================
// cache_tb_cfg.sv - named configurations of cache_tb, one module each
//
//
// Golden values come from build.sh, which prints them when it builds a hex:
//
//   bench_row_32 / bench_col_32   SUM=32'h0007FE00  COUNT=1024
//   bench_ws_64_4                 SUM=32'h00001F80  COUNT=256
//   bench_ws_128_4                SUM=32'h00007F00  COUNT=512
//   bench_ws_256_4                SUM=32'h0001FE00  COUNT=1024
//   bench_ws_512_4                SUM=32'h0007FC00  COUNT=2048
//   bench_ws_1024_4               SUM=32'h001FF800  COUNT=4096
//
// =============================================================================

// ------------------------------------------------- memory latency sweep ----


module cfg_row_lat1 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_lat1"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(1), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_col_lat1 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_lat1"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(1), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_row_lat8 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_lat8"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_col_lat8 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_lat8"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_row_lat16 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_lat16"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(16), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_col_lat16 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_lat16"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(16), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

// ----------------------------------------------------- line size sweep -----
// Capacity held at 1 KB across all three, so the only variable is line size.
// 128x2, 64x4 and 32x8 words are all 1024 bytes of data.

module cfg_row_line2 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_line2"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(128), .L1_LINE_WORDS(2)) u ();
endmodule

module cfg_row_line4 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_line4"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_row_line8 ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_line8"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(32), .L1_LINE_WORDS(8)) u ();
endmodule

module cfg_col_line2 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_line2"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(128), .L1_LINE_WORDS(2)) u ();
endmodule

module cfg_col_line4 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_line4"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_col_line8 ();
    cache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("col32_line8"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(32), .L1_LINE_WORDS(8)) u ();
endmodule

// --------------------------------------------------- working set sweep -----
// 1 KB cache throughout. The knee should land at 256 words, which is the
// point where the working set stops fitting.

module cfg_ws_64 ();
    cache_tb #(.HEX_PATH("bench_ws_64_4.hex"), .TAG("ws64"),
               .GOLDEN_SUM(32'h00001F80), .GOLDEN_COUNT(256),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_ws_128 ();
    cache_tb #(.HEX_PATH("bench_ws_128_4.hex"), .TAG("ws128"),
               .GOLDEN_SUM(32'h00007F00), .GOLDEN_COUNT(512),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_ws_256 ();
    cache_tb #(.HEX_PATH("bench_ws_256_4.hex"), .TAG("ws256"),
               .GOLDEN_SUM(32'h0001FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_ws_512 ();
    cache_tb #(.HEX_PATH("bench_ws_512_4.hex"), .TAG("ws512"),
               .GOLDEN_SUM(32'h0007FC00), .GOLDEN_COUNT(2048),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

module cfg_ws_1024 ();
    cache_tb #(.HEX_PATH("bench_ws_1024_4.hex"), .TAG("ws1024"),
               .GOLDEN_SUM(32'h001FF800), .GOLDEN_COUNT(4096),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4)) u ();
endmodule

// --------------------------------------------------------------- control ---
// Stats compiled out. Cycles must match cfg_row_lat8 exactly, which is what
// proves the counter block is timing neutral and the stats runs are valid.

module cfg_row_nostats ();
    cache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("row32_nostats"),
               .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
               .MEM_LATENCY(8), .L1_LINES(64), .L1_LINE_WORDS(4),
               .CACHE_STATS(0)) u ();
endmodule