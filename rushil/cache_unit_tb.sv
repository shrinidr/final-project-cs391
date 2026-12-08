`timescale 1ns / 1ps
// =============================================================================
// cache_unit_tb.sv - unit testbench for picorv32_cache (the L1 on its own)
//
// Owner: Rushil Kulkarni
//
// The DUT is picorv32_cache alone: no PicoRV32 core, no AXI, no program.
// This testbench plays everything around it:
//
//   fake CPU  --cpu_*-->  picorv32_cache  --mem_*-->  fake memory
//       |
//       +--> golden[] : what memory SHOULD hold. Every write updates it,
//                       every read is checked against it.
//
// Run (Icarus, from the repo root):
//   iverilog -g2012 -s cache_unit_tb -o .unit.vvp \
//       rushil/cache_unit_tb.sv picorv32_cache.sv && vvp .unit.vvp
//
// In Vivado: add this file and picorv32_cache.sv, set cache_unit_tb as top.
//
// Default cache geometry: 64 lines x 4 words = 1 KB, 16-byte lines.
//   addr = [31:10] tag | [9:4] index | [3:2] word | [1:0] byte
//   -> addresses exactly 1 KB (0x400) apart map to the SAME line.
//
// The directed tests run in order and share cache state, so each one uses
// lines no earlier test has touched (unless it means to):
//   index 16 (0x100/0x500)  cold_miss, read_hit, conflict
//   index 32 (0x200)        write_hit
//   index 48 (0x300)        write_no_alloc
//   index 10, 11 (0x0A0/B4) byte_strobes
//   index 0, 1 (0x400-0x414, 0x800, 0x810)  sb_full, raw_ordering
//   index 12, 13 (0x0C0/D0) instr_flag
//   index 14 (0x0E0)        reset_invalidates
// =============================================================================

module cache_unit_tb;

    // ------------------------------------------------------------ parameters
    localparam int L1_LINES  = 64;
    localparam int L1_LINE_WORDS = 4;
    // depth of the store buffer which holds writes to memory.
    localparam int SB_DEPTH  = 4;

    localparam int MEM_WORDS = 1024;   // 4 KB model memr
    int mem_latency = 1;

    logic clk = 0;
    logic resetn = 0;
    always #5 clk = ~clk; // 100 MHz

    logic cpu_valid = 0;
    logic cpu_instr = 0;
    logic cpu_ready;
    logic [31:0] cpu_addr = '0;
    logic [31:0] cpu_wdata = '0;
    logic [3:0] cpu_wstrb = '0;
    logic [31:0] cpu_rdata;

    logic flush = 1'b0;
    logic clean, hit, miss;

    // raised high until the memory read/write answers
    logic mem_valid;
    logic mem_instr;
    // driven by memory.
    logic mem_ready = 0;
    logic [31:0] mem_addr;
    logic [31:0] mem_wdata;
    // which byte to write in the word.
    logic [ 3:0] mem_wstrb;
    logic [31:0] mem_rdata = '0;

    picorv32_cache #(
        .L1_LINES     (L1_LINES),
        .L1_LINE_WORDS(L1_LINE_WORDS),
        .SB_DEPTH     (SB_DEPTH),
        .CACHE_STATS  (1)
    ) dut (
        .clk(clk), .resetn(resetn),
        .cpu_valid(cpu_valid), .cpu_instr(cpu_instr), .cpu_ready(cpu_ready),
        .cpu_addr(cpu_addr), .cpu_wdata(cpu_wdata), .cpu_wstrb(cpu_wstrb),
        .cpu_rdata(cpu_rdata),
        .flush(flush), .clean(clean), .hit(hit), .miss(miss),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb),
        .mem_rdata(mem_rdata)
    );


    logic [31:0] mem  [MEM_WORDS];      // simulating memory instea of using axi.
    logic [31:0] golden [MEM_WORDS];      // expected memory values.

    // Bus-side counters, kept by the fake memory. Compare them with what each
    // test expects (e.g. a cold miss = exactly L1_LINE_WORDS reads).
    int mem_reads = 0;
    int mem_writes = 0;
    int mem_instr_reads = 0;   // reads done with mem_instr = 1 (test_instr_flag)

    int n_checks = 0;
    int n_errors = 0;

    int last_wait = 0;         // wait_cycles of the most recent cpu_access

    int count = mem_latency;
    always @(posedge clk) begin
        if (!resetn) begin
            mem_ready <= 1'b0;
        end else begin
            mem_ready <= 1'b0;
            // only count while a request is waiting and not yet answered
            if (mem_valid && !mem_ready) begin
                if (count != 0) count <= count - 1;
                else begin
                    mem_ready <= 1'b1;
                    count <= mem_latency;
                    if (mem_wstrb == 0) begin
                        // reading always at word aligned addresses.
                        mem_rdata <= mem[mem_addr >> 2];
                        mem_reads <= mem_reads + 1;
                        if (mem_instr) mem_instr_reads <= mem_instr_reads + 1;
                    end else begin
                        for (int i = 0; i < 4; i++) begin
                            if (mem_wstrb[i] == 1'b1)
                                mem[mem_addr >> 2][8*i +: 8] <= mem_wdata[8*i +: 8];
                        end
                        mem_writes <= mem_writes + 1;
                    end
                end
            end
        end
    end

    task automatic cpu_access(input  logic [31:0] addr,
                              input  logic [31:0] wdata,
                              input  logic [3:0]  wstrb,
                              input  logic        instr,
                              output logic [31:0] rdata,
                              output int          wait_cycles);
        @(posedge clk);
        cpu_valid <= 1'b1;
        cpu_addr  <= addr;
        cpu_wdata <= wdata;
        cpu_wstrb <= wstrb;
        cpu_instr <= instr;

        wait_cycles = 0;
        forever begin
            @(posedge clk);
            if (cpu_ready) break;
            wait_cycles++;
            if (wait_cycles > 1000)
                $fatal(1, "cpu_access timeout: addr=%h wstrb=%b", addr, wstrb);
        end

        rdata = cpu_rdata;
        cpu_valid <= 1'b0;
        cpu_wstrb <= 4'b0000;
        last_wait = wait_cycles;
        // Let this clock edge's non-blocking updates land (cache stats,
        // store buffer count) so a test reading counters right after the
        // access sees them. Less than half a cycle, so no timing change.
        #1;
    endtask

    // Read and check against golden.
    task automatic cpu_read(input logic [31:0] addr, input logic instr = 0);
        logic [31:0] got;
        int w;
        cpu_access(addr, '0, 4'b0000, instr, got, w);
        // check against what memory should hold
        n_checks++;
        if (got !== golden[addr >> 2]) begin
            n_errors++;
            $display("[%0t] READ MISMATCH addr=%h expected=%h got=%h (wait=%0d)",
                     $time, addr, golden[addr >> 2], got, w);
        end
    endtask

    task automatic cpu_write(input logic [31:0] addr,
                             input logic [31:0] data,
                             input logic [3:0]  strb = 4'b1111);
        logic [31:0] unused;
        int w;
        // write to memory thru cache buffer and also write to the ground truth
        // golden memcopy.
        cpu_access(addr, data, strb, 1'b0, unused, w);
        for (int b = 0; b < 4; b++)
            if (strb[b]) golden[addr >> 2][8*b +: 8] = data[8*b +: 8];
    endtask

    task automatic wait_clean();
        int n = 0;
        @(posedge clk);
        while (!clean) begin
            @(posedge clk);
            n++;
            if (n > 10000)
                $fatal(1, "wait_clean timeout: store buffer never drained");
        end
        #1;
    endtask

    task automatic set_latency(input int l);
        wait_clean();
        mem_latency = l;
        count = l;
    endtask


    int s_reads, s_writes, s_rh, s_rm, s_wh, s_wm;

    // conv
    task automatic snap();
        s_reads  = mem_reads;
        s_writes = mem_writes;
        s_rh     = dut.cache_stats.read_hits;
        s_rm     = dut.cache_stats.read_misses;
        s_wh     = dut.cache_stats.write_hits;
        s_wm     = dut.cache_stats.write_misses;
    endtask

    task automatic check_eq(input string test, input string what,
                            input int got, input int expected);
        if (expected < 0) return;
        n_checks++;
        if (got != expected) begin
            n_errors++;
            $display("[%0t] %s: %s expected %0d got %0d",
                     $time, test, what, expected, got);
        end
    endtask

    task automatic check(input bit cond, input string test, input string what);
        n_checks++;
        if (!cond) begin
            n_errors++;
            $display("[%0t] %s: CHECK FAILED: %s", $time, test, what);
        end
    endtask

    task automatic expect_delta(input string test,
                                input int reads, input int writes,
                                input int rh, input int rm,
                                input int wh, input int wm);
        int e_before = n_errors;
        check_eq(test, "mem.reads",          mem_reads  - s_reads,  reads);
        check_eq(test, "mem.writes",         mem_writes - s_writes, writes);
        check_eq(test, "cache.read_hits",    dut.cache_stats.read_hits    - s_rh, rh);
        check_eq(test, "cache.read_misses",  dut.cache_stats.read_misses  - s_rm, rm);
        check_eq(test, "cache.write_hits",   dut.cache_stats.write_hits   - s_wh, wh);
        check_eq(test, "cache.write_misses", dut.cache_stats.write_misses - s_wm, wm);
        $display("%s: %s", test, (n_errors == e_before) ? "ok" : "FAILED");
    endtask

   
    task automatic test_cold_miss();        // read 0x100 - 4 mem reads.
         logic [31:0] addr = 32'h100;
         int mem_reads_before, hits_before, misses_before;

         snap();
         mem_reads_before = mem_reads;
         hits_before = dut.cache_stats.read_hits;
         misses_before = dut.cache_stats.read_misses;

         cpu_read(addr);

         $display("Memory reads=%0d ", mem_reads - mem_reads_before);
         $display("cache read_hits=%0d read_misses=%0d (this test)",
                  dut.cache_stats.read_hits   - hits_before,
                  dut.cache_stats.read_misses - misses_before);
         $display("cache totals so far : read_hits=%0d read_misses=%0d write_hits=%0d write_misses=%0d",
                  dut.cache_stats.read_hits, dut.cache_stats.read_misses,
                  dut.cache_stats.write_hits, dut.cache_stats.write_misses);
         expect_delta("cold_miss", 4, 0, 0, 1, 0, 0);
    endtask

    task automatic test_read_hit();         // reading 0x104.
         logic [31:0] addr = 32'h104;
         int mem_reads_before, hits_before, misses_before;

         snap();
         mem_reads_before = mem_reads;
         hits_before = dut.cache_stats.read_hits;
         misses_before = dut.cache_stats.read_misses;

         cpu_read(addr);
         $display("EXPECTED: mem reads = 0, cache read_hits = 1 cache read misses = 0");
         $display("Memory reads=%0d ", mem_reads - mem_reads_before);
         $display("cache read_hits=%0d read_misses=%0d (this test)",
                  dut.cache_stats.read_hits   - hits_before,
                  dut.cache_stats.read_misses - misses_before);
         $display("cache totals so far : read_hits=%0d read_misses=%0d write_hits=%0d write_misses=%0d",
                  dut.cache_stats.read_hits, dut.cache_stats.read_misses,
                  dut.cache_stats.write_hits, dut.cache_stats.write_misses);
         check(last_wait == 0, "read_hit", "hit should return with 0 wait cycles");
         expect_delta("read_hit", 0, 0, 1, 0, 0, 0);
    endtask

    task automatic test_conflict(); 
        // 0x500 maps to the same cache line as 100, so checking correct hits/misses when these are
        // read sequentially
        snap();
        cpu_read(32'h100);
        expect_delta("conflict: 0x100", 0, 0, 1, 0, 0, 0);

        snap();
        cpu_read(32'h500);
        expect_delta("conflict: 0x500", 4, 0, 0, 1, 0, 0);

        snap();
        cpu_read(32'h100);
        expect_delta("conflict: 0x100 again", 4, 0, 0, 1, 0, 0);
    endtask

    // read 0x200 (fill), write 0x204 (hit),
    // read 0x204 -> hit return the written val
    task automatic test_write_hit();
        snap();
        cpu_read(32'h200);
        cpu_write(32'h204, 32'h1234_5678);
        cpu_read(32'h204);
        wait_clean();
        expect_delta("write_hit", 4, 1, 1, 1, 1, 0);
    endtask

    // write 0x300 -> no fill, one
    // memory write. 
    task automatic test_write_no_alloc();
        snap();
        cpu_write(32'h300, 32'hBEEF_0300);
        wait_clean();
        expect_delta("write_no_alloc: write", 0, 1, 0, 0, 0, 1);

        snap();
        cpu_read(32'h300);
        expect_delta("write_no_alloc: read", 4, 0, 0, 1, 0, 0);
    endtask

    // Potential wstrb values
    function automatic logic [3:0] strb_of(input int k);
        case (k)
            0: return 4'b0001;
            1: return 4'b0010;
            2: return 4'b0100;
            3: return 4'b1000;
            4: return 4'b0011;
            5: return 4'b1100;
            default: return 4'b1111;
        endcase
    endfunction

    task automatic test_byte_strobes();
        logic [31:0] data;

        snap();
        cpu_read(32'h0A0);                        // bring the line in
        for (int k = 0; k < 6; k++) begin
            data = 32'h1111_1111 * (k + 1);       
            cpu_write(32'h0A0, data, strb_of(k));
            cpu_read(32'h0A0);                  
        end
        for (int k = 0; k < 6; k++) begin
            data = 32'h1111_1111 * (k + 1);
            cpu_write(32'h0B4, data, strb_of(k));
        end
        wait_clean();
        cpu_read(32'h0B4);                        // miss
        expect_delta("byte_strobes", 8, 12, 6, 2, 6, 6);
    endtask


    int waits [6];   // per-write stall cycles in test_sb_full
    task automatic test_sb_full();

        set_latency(16);
        snap();
        for (int i = 0; i < 6; i++) begin
            cpu_write(32'h400 + 4*i, 32'h5B00_0000 + i);
            waits[i] = last_wait;
        end
        $display("sb_full: write waits = %0d %0d %0d %0d | %0d %0d",
                 waits[0], waits[1], waits[2], waits[3], waits[4], waits[5]);
        for (int i = 0; i < SB_DEPTH; i++)
            check(waits[i] == 0, "sb_full", "writes into a non-full buffer must not stall");
        check(waits[SB_DEPTH] > 0, "sb_full", "write into a full buffer must stall");
        wait_clean();
        expect_delta("sb_full", 0, 6, 0, 0, 0, 6);
        set_latency(1);
    endtask

    task automatic test_raw_ordering();
        set_latency(8);
        snap();
        cpu_write(32'h800, 32'hCAFE_F00D);          // full word
        cpu_read(32'h800);
        cpu_write(32'h810, 32'h0000_BEEF, 4'b0011); // partial word
        cpu_read(32'h810);
        expect_delta("raw_ordering", 8, 2, 0, 2, 0, 2);
        set_latency(1);
    endtask

    task automatic test_instr_flag();
        int before = mem_instr_reads;

        cpu_read(32'h0C0, 1'b1);
        check_eq("instr_flag", "mem_instr reads (instr fill)",
                 mem_instr_reads - before, L1_LINE_WORDS);

        before = mem_instr_reads;
        cpu_read(32'h0D0, 1'b0);
        check_eq("instr_flag", "mem_instr reads (data fill)",
                 mem_instr_reads - before, 0);
        $display("%s: done", "instr_flag");
    endtask

    task automatic test_reset_invalidates();
        cpu_read(32'h0E0);                          // miss
        snap();
        cpu_read(32'h0E0);                          // hit
        expect_delta("reset: before", 0, 0, 1, 0, 0, 0);

        wait_clean();                               // don't lose stores
        resetn = 0;
        repeat (2) @(posedge clk);
        resetn = 1;
        @(posedge clk);
        #1;

        snap();
        cpu_read(32'h0E0);                          // must miss again
        expect_delta("reset: after", 4, 0, 0, 1, 0, 0);
    endtask

    task automatic test_random(input int n_ops, input int seed);
        int s = seed;                
        int errors_before = n_errors;
        int n_rd = 0, n_wr = 0;
        logic [31:0] addr;

        $display("random: seed=%0d n_ops=%0d", seed, n_ops);
        for (int i = 0; i < n_ops; i++) begin
            addr = ($unsigned($random(s)) % MEM_WORDS) << 2;
            if ($unsigned($random(s)) % 100 < 60) begin
                cpu_read(addr, ($unsigned($random(s)) % 4) == 0);
                n_rd++;
            end else begin
                cpu_write(addr, $random(s), strb_of($unsigned($random(s)) % 7));
                n_wr++;
            end
        end
        $display("%s: %s (%0d reads, %0d writes, %0d errors)", "random",
                 (n_errors == errors_before) ? "ok" : "FAILED",
                 n_rd, n_wr, n_errors - errors_before);
    endtask

    task automatic measure_miss_penalty();
        int lat, miss_w, hit_w;
        logic [31:0] addr;

        $display("");
        $display("MISS_PENALTY_BEGIN");
        for (int i = 0; i < 3; i++) begin
            lat = (i == 0) ? 1 : (i == 1) ? 8 : 16;
            set_latency(lat);
            addr = 32'hF00 + 32'h40 * i;
            snap();
            cpu_read(addr);
            miss_w = last_wait;
            cpu_read(addr);
            hit_w = last_wait;
            check_eq("miss_penalty", "read misses", dut.cache_stats.read_misses - s_rm, 1);
            check(hit_w == 0, "miss_penalty", "second read should hit with 0 wait");
            $display("latency=%0d miss_penalty=%0d hit_time=%0d",
                     lat, miss_w, hit_w);
        end
        $display("MISS_PENALTY_END");
        $display("");
        set_latency(1);
    endtask

    // check if mem == golden. 
    task automatic check_memory();
        int bad = 0;
        for (int i = 0; i < MEM_WORDS; i++) begin
            if (mem[i] !== golden[i]) begin
                bad++;
                if (bad <= 10)
                    $display("MEM MISMATCH addr=%h expected=%h got=%h",
                             i << 2, golden[i], mem[i]);
            end
        end
        n_checks++;
        if (bad != 0) n_errors++;
        $display("%s: %s (%0d mismatching words)", "memory == golden",
                 (bad == 0) ? "ok" : "FAILED", bad);
    endtask

    initial begin
        $dumpfile("cache_unit_tb.vcd");
        $dumpvars(0, cache_unit_tb);

        for (int i = 0; i < MEM_WORDS; i++) begin
            mem[i]    = 32'hA000_0000 | (i << 2);  
            golden[i] = mem[i];
        end

        resetn = 0;
        repeat (5) @(posedge clk);
        resetn = 1;
        @(posedge clk);

        test_cold_miss();
        test_read_hit();
        test_conflict();
        test_write_hit();
        test_write_no_alloc();
        test_byte_strobes();
        test_sb_full();
        test_raw_ordering();
        test_instr_flag();
        test_reset_invalidates();   // resets the cache_stats counters
        measure_miss_penalty();     
        test_random(5000, 391);

        wait_clean();
        check_memory();

        report();
        $finish;
    end

    task automatic report();
        $display("");
        $display("UNIT_RESULT_BEGIN");
        $display("status=%s", (n_errors == 0 && n_checks > 0) ? "PASS" : "FAIL");
        $display("checks=%0d errors=%0d", n_checks, n_errors);
        $display("mem.reads=%0d mem.writes=%0d", mem_reads, mem_writes);
        $display("cache.read_hits=%0d cache.read_misses=%0d",
                 dut.cache_stats.read_hits, dut.cache_stats.read_misses);
        $display("cache.write_hits=%0d cache.write_misses=%0d",
                 dut.cache_stats.write_hits, dut.cache_stats.write_misses);
        $display("UNIT_RESULT_END");
    endtask

    initial begin
        #5ms;
        $fatal(1, "watchdog: simulation ran past 5 ms - a handshake is stuck");
    end

endmodule
