`timescale 1ns / 1ps
//   - LOAD_BYTES is a parameter instead of a hardcoded 1024, and the loader
//     handshakes rather than counting fixed delays, so bigger images load in
//     about half the simulated time and without a magic number to keep in sync.
//   - The testbench takes the bus back after the core halts and reads the
//     results out over AXI, so the golden check does not depend on reaching
//     into the memory model and keeps working if you swap in the Xilinx IP.
//   - AXI counters are split instruction / data, which is what makes the cache
//     visible on the memory side without needing anything from the cache
//     itself. These work against the current baseline today.
//   - Cache hit/miss counters are read from the CACHE_STATS block when it is
//     compiled in, and quietly report zero when it is not.
//
//
// =============================================================================

module nocache_tb #(
    // ---- what to run -------------------------------------------------------
    parameter string       HEX_PATH     = "bench_row_32.hex",
    parameter string       TAG          = "row32",
    parameter int          LOAD_BYTES   = 4096,          // image load window
    parameter logic [31:0] GOLDEN_SUM   = 32'h0007FE00,  // from build.sh
    parameter int          GOLDEN_COUNT = 1024,          // from build.sh

    // ---- what to run it on -------------------------------------------------
    parameter int L1_LINES      = 64,
    parameter int L1_LINE_WORDS = 4,
    parameter int SB_DEPTH      = 4,
    parameter int CACHE_STATS   = 1,

    // ---- how slow the memory is -------------------------------------------
    parameter int MEM_LATENCY   = 1,   // sweep this: a cache needs a miss penalty

    // ---- plumbing ----------------------------------------------------------
    parameter int          BRAM_AW     = 20,
    parameter logic [31:0] RESULT_BASE = 32'h0001_0000,
    parameter longint      TIMEOUT_NS  = 20_000_000
) ();

    localparam logic [31:0] DONE_MAGIC = 32'h600D_C0DE;

    // ------------------------------------------------------------------ clock
    bit clk;
    always #5ns clk = ~clk;          // 100 MHz

    bit rst;                 // memory reset
    bit rst_core = 1;        // core reset
    bit core_running;        // core owns the bus and its clock is ungated

    // ------------------------------------------------------- testbench master
    bit              tb_awvalid, tb_wvalid, tb_bready, tb_arvalid, tb_rready;
    bit [BRAM_AW-1:0] tb_awaddr, tb_araddr;
    bit [31:0]       tb_wdata;
    bit [3:0]        tb_wstrb;

    // ------------------------------------------------------------- core wires
    wire        cpu_awvalid, cpu_wvalid, cpu_bready, cpu_arvalid, cpu_rready;
    wire [31:0] cpu_awaddr, cpu_araddr, cpu_wdata;
    wire [3:0]  cpu_wstrb;
    wire [2:0]  cpu_arprot, cpu_awprot;

    // ------------------------------------------------- shared bus, muxed by owner
    wire              awready, wready, bvalid, arready, rvalid;
    wire [1:0]        bresp, rresp;
    wire [31:0]       rdata;

    wire              awvalid = core_running ? cpu_awvalid : tb_awvalid;
    wire [BRAM_AW-1:0] awaddr = core_running ? cpu_awaddr[BRAM_AW-1:0] : tb_awaddr;
    wire [31:0]       wdata   = core_running ? cpu_wdata   : tb_wdata;
    wire [3:0]        wstrb   = core_running ? cpu_wstrb   : tb_wstrb;
    wire              wvalid  = core_running ? cpu_wvalid  : tb_wvalid;
    wire              bready  = core_running ? cpu_bready  : tb_bready;
    wire              arvalid = core_running ? cpu_arvalid : tb_arvalid;
    wire [BRAM_AW-1:0] araddr = core_running ? cpu_araddr[BRAM_AW-1:0] : tb_araddr;
    wire              rready  = core_running ? cpu_rready  : tb_rready;
    wire [2:0]        arprot  = core_running ? cpu_arprot  : 3'd0;

    // ----------------------------------------------------------------- memory
    // <-- swap this one line for the Xilinx IP (bram_module) if you want to
    //     benchmark against the real controller. You lose MEM_LATENCY control.
    axi_bram_sim #(
        .ADDR_W      (BRAM_AW),
        .READ_LATENCY(MEM_LATENCY),
        .WRITE_LATENCY(1)
    ) mem_model (
        .s_axi_aclk   (clk),
        .s_axi_aresetn(~rst),
        .s_axi_araddr (araddr),
        .s_axi_arprot (arprot),
        .s_axi_arready(arready),
        .s_axi_arvalid(arvalid),
        .s_axi_awaddr (awaddr),
        .s_axi_awprot (3'd0),
        .s_axi_awready(awready),
        .s_axi_awvalid(awvalid),
        .s_axi_bready (bready),
        .s_axi_bresp  (bresp),
        .s_axi_bvalid (bvalid),
        .s_axi_rdata  (rdata),
        .s_axi_rready (rready),
        .s_axi_rresp  (rresp),
        .s_axi_rvalid (rvalid),
        .s_axi_wdata  (wdata),
        .s_axi_wready (wready),
        .s_axi_wstrb  (wstrb),
        .s_axi_wvalid (wvalid)
    );

    // ------------------------------------------------------------------- core
    wire        trap;
    wire [31:0] irq = '0;

    picorv32_axi_nocache dut (
        .clk   (clk & core_running),
        .resetn(~rst_core),
        .trap  (trap),

        .mem_axi_awvalid(cpu_awvalid),
        .mem_axi_awready(awready),
        .mem_axi_awaddr (cpu_awaddr),
        .mem_axi_awprot (cpu_awprot),
        .mem_axi_wvalid (cpu_wvalid),
        .mem_axi_wready (wready),
        .mem_axi_wdata  (cpu_wdata),
        .mem_axi_wstrb  (cpu_wstrb),
        .mem_axi_bvalid (bvalid),
        .mem_axi_bready (cpu_bready),
        .mem_axi_arvalid(cpu_arvalid),
        .mem_axi_arready(arready),
        .mem_axi_araddr (cpu_araddr),
        .mem_axi_arprot (cpu_arprot),
        .mem_axi_rvalid (rvalid),
        .mem_axi_rready (cpu_rready),
        .mem_axi_rdata  (rdata),

        .pcpi_valid(), .pcpi_insn(), .pcpi_rs1(), .pcpi_rs2(),
        .pcpi_wr(1'b0), .pcpi_rd(32'd0), .pcpi_wait(1'b0), .pcpi_ready(1'b0),
        .irq(irq), .eoi(),
        .trace_valid(), .trace_data()
    );

    // =========================== instrumentation ============================
    bit     counting;
    longint cycles;
    longint ar_instr, ar_data, r_beats, aw_beats, w_beats, b_beats, bus_busy;
    longint t_start, t_end;

    always @(posedge clk) if (counting) begin
        cycles <= cycles + 1;
        if (cpu_arvalid && arready) begin
            if (cpu_arprot[2]) ar_instr <= ar_instr + 1;   // adapter: instr -> arprot[2]
            else               ar_data  <= ar_data  + 1;
        end
        if (rvalid && cpu_rready)   r_beats  <= r_beats  + 1;
        if (cpu_awvalid && awready) aw_beats <= aw_beats + 1;
        if (cpu_wvalid  && wready)  w_beats  <= w_beats  + 1;
        if (bvalid && cpu_bready)   b_beats  <= b_beats  + 1;
        if (cpu_arvalid || rvalid || cpu_awvalid || cpu_wvalid || bvalid)
            bus_busy <= bus_busy + 1;
    end

    // Cache counters live inside a generate block that only exists when
    // CACHE_STATS is on, so probe it the same way.
    longint c_read_hits, c_read_misses, c_write_hits, c_write_misses;

    generate
        if (CACHE_STATS) begin : stats_probe
            always_comb begin
                c_read_hits    = dut.l1_cache.cache_stats.read_hits;
                c_read_misses  = dut.l1_cache.cache_stats.read_misses;
                c_write_hits   = dut.l1_cache.cache_stats.write_hits;
                c_write_misses = dut.l1_cache.cache_stats.write_misses;
            end
        end else begin : stats_probe
            always_comb begin
                c_read_hits = 0; c_read_misses = 0;
                c_write_hits = 0; c_write_misses = 0;
            end
        end
    endgenerate

    // ============================ bus utilities =============================
    task automatic axi_write_word(input logic [BRAM_AW-1:0] addr,
                                  input logic [31:0] data);
        @(negedge clk);
        tb_awaddr = addr; tb_wdata = data; tb_wstrb = 4'hF;
        tb_awvalid = 1; tb_wvalid = 1; tb_bready = 1;
        @(posedge clk);
        while (!(awready && wready)) @(posedge clk);
        @(negedge clk);
        tb_awvalid = 0; tb_wvalid = 0;
        while (!bvalid) @(posedge clk);
        @(negedge clk);
        tb_bready = 0;
    endtask

    task automatic axi_read_word(input  logic [BRAM_AW-1:0] addr,
                                 output logic [31:0] data);
        @(negedge clk);
        tb_araddr = addr; tb_arvalid = 1; tb_rready = 1;
        @(posedge clk);
        while (!arready) @(posedge clk);
        @(negedge clk);
        tb_arvalid = 0;
        while (!rvalid) @(posedge clk);
        data = rdata;
        @(negedge clk);
        tb_rready = 0;
    endtask

    // =============================== stimulus ===============================
    logic [7:0]  prog [0:LOAD_BYTES-1];
    logic [31:0] got_sum, got_count, got_done;
    int          words_loaded;
    bit          pass_sum, pass_count, pass_done, timed_out;

    initial begin
        core_running = 0;
        rst = 1; rst_core = 1;
        repeat (4) @(posedge clk);
        rst = 0;
        repeat (2) @(posedge clk);

        // ---- load the image ------------------------------------------------
        for (int i = 0; i < LOAD_BYTES; i++) prog[i] = 8'hxx;
        $readmemh(HEX_PATH, prog);
        if (prog[0] === 8'hxx)
            $fatal(1, "could not read %s - use an absolute path, xsim runs from <proj>.sim/sim_1/behav/xsim", HEX_PATH);

        words_loaded = 0;
        for (int i = 0; i < LOAD_BYTES; i += 4) begin
            // the image is usually far smaller than the load window; skip the
            // tail rather than writing X into memory and slowing the run down
            if (prog[i] !== 8'hxx) begin
                axi_write_word(BRAM_AW'(i),
                               {prog[i+3], prog[i+2], prog[i+1], prog[i+0]});
                words_loaded++;
            end
        end

        // ---- release the core ----------------------------------------------
        repeat (4) @(posedge clk);
        core_running = 1;
        rst_core     = 1;
        repeat (2) @(negedge clk);
        rst_core = 0;              // falling edge, so it does not race the core

        // Arm on the falling edge. A blocking assignment to `counting` on a
        // rising edge races the always @(posedge clk) block that reads it:
        // Icarus ran this process first and counted that edge, xsim ran the
        // always block first and did not, which is where a one cycle
        // difference between the two simulators came from. Half a cycle of
        // setup removes the ordering question entirely.
        @(negedge clk);
        t_start  = $time;
        counting = 1;

        fork
            begin wait (trap === 1'b1); end
            begin #(TIMEOUT_NS); timed_out = 1; end
        join_any
        disable fork;

        t_end    = $time;   // stop the clock here, not at report time: the
        counting = 0;       // result readback is not part of execution
        repeat (2) @(posedge clk);

        // ---- read the results back over the bus ----------------------------
        core_running = 0;
        repeat (2) @(posedge clk);
        axi_read_word(BRAM_AW'(RESULT_BASE + 0), got_sum);
        axi_read_word(BRAM_AW'(RESULT_BASE + 4), got_count);
        axi_read_word(BRAM_AW'(RESULT_BASE + 8), got_done);

        pass_done  = (got_done  === DONE_MAGIC);
        pass_sum   = (got_sum   === GOLDEN_SUM);
        pass_count = (got_count === GOLDEN_COUNT);

        report_results();
        $finish;
    end

    // ========================================================================
    // report_results - the only place output format lives.
    // Swap the body for the team's agreed layout without touching anything else.
    // ========================================================================
    task automatic report_results();
        longint total_ar, total_axi, total_acc, total_hits;
        real    cpi, hit_rate, mpki;
        longint instret;
        string  status_s;

        instret   = dut.picorv32_core.count_instr;
        total_ar  = ar_instr + ar_data;
        total_axi = total_ar + aw_beats;
        total_hits = c_read_hits + c_write_hits;
        total_acc  = total_hits + c_read_misses + c_write_misses;

        cpi      = (instret   > 0) ? real'(cycles) / real'(instret)   : 0.0;
        hit_rate = (total_acc > 0) ? 100.0 * real'(total_hits) / real'(total_acc) : 0.0;
        mpki     = (instret   > 0) ? 1000.0 * real'(c_read_misses + c_write_misses)
                                            / real'(instret) : 0.0;

        $display("");
        $display("RESULT_BEGIN");
        $display("tag=%s", TAG);
        $display("program=%s", HEX_PATH);
        status_s = timed_out ? "TIMEOUT"
                 : (pass_done && pass_sum && pass_count) ? "PASS" : "FAIL";
        $display("status=%s", status_s);
        // configuration, so a row in the results matrix is self describing
        $display("cfg.l1_lines=%0d", L1_LINES);
        $display("cfg.l1_line_words=%0d", L1_LINE_WORDS);
        $display("cfg.l1_bytes=%0d", L1_LINES * L1_LINE_WORDS * 4);
        $display("cfg.sb_depth=%0d", SB_DEPTH);
        $display("cfg.mem_latency=%0d", MEM_LATENCY);
        // headline
        $display("cycles=%0d", cycles);
        $display("instructions=%0d", instret);
        $display("cpi=%.4f", cpi);
        $display("exec_ns=%0d", t_end - t_start);
        // memory side, works with or without the cache counters
        $display("axi.ar_instr=%0d", ar_instr);
        $display("axi.ar_data=%0d", ar_data);
        $display("axi.ar_total=%0d", total_ar);
        $display("axi.r_beats=%0d", r_beats);
        $display("axi.aw=%0d", aw_beats);
        $display("axi.w=%0d", w_beats);
        $display("axi.b=%0d", b_beats);
        $display("axi.transactions=%0d", total_axi);
        $display("axi.bus_busy=%0d", bus_busy);
        // cache side, zero when CACHE_STATS is off
        $display("cache.read_hits=%0d", c_read_hits);
        $display("cache.read_misses=%0d", c_read_misses);
        $display("cache.write_hits=%0d", c_write_hits);
        $display("cache.write_misses=%0d", c_write_misses);
        $display("cache.hit_rate_pct=%.2f", hit_rate);
        $display("cache.mpki=%.2f", mpki);
        // correctness
        $display("check.sum=0x%08h", got_sum);
        $display("check.sum_expected=0x%08h", GOLDEN_SUM);
        $display("check.sum_ok=%0d", pass_sum);
        $display("check.count=%0d", got_count);
        $display("check.count_expected=%0d", GOLDEN_COUNT);
        $display("check.count_ok=%0d", pass_count);
        $display("check.done=0x%08h", got_done);
        $display("check.done_ok=%0d", pass_done);
        $display("load.words=%0d", words_loaded);
        $display("RESULT_END");
        $display("");
    endtask

endmodule
