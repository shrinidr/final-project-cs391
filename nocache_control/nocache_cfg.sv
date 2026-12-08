module cfg_nc_row ();
    nocache_tb #(.HEX_PATH("bench_row_32.hex"), .TAG("NOCACHE_row32"),
                 .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
                 .MEM_LATENCY(8), .CACHE_STATS(0)) u ();
endmodule
module cfg_nc_col ();
    nocache_tb #(.HEX_PATH("bench_col_32.hex"), .TAG("NOCACHE_col32"),
                 .GOLDEN_SUM(32'h0007FE00), .GOLDEN_COUNT(1024),
                 .MEM_LATENCY(8), .CACHE_STATS(0)) u ();
endmodule
module cfg_nc_ws256 ();
    nocache_tb #(.HEX_PATH("bench_ws_256_4.hex"), .TAG("NOCACHE_ws256"),
                 .GOLDEN_SUM(32'h0001FE00), .GOLDEN_COUNT(1024),
                 .MEM_LATENCY(8), .CACHE_STATS(0)) u ();
endmodule
module cfg_nc_ws1024 ();
    nocache_tb #(.HEX_PATH("bench_ws_1024_4.hex"), .TAG("NOCACHE_ws1024"),
                 .GOLDEN_SUM(32'h001FF800), .GOLDEN_COUNT(4096),
                 .MEM_LATENCY(8), .CACHE_STATS(0)) u ();
endmodule
