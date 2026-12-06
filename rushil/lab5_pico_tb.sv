`timescale 1ns / 1ps


module lab5_pico_tb();

localparam string HEX_PATH = "/home/a/ayaand/lab5/lab5_sort.hex";
localparam int BRAM_AW = 20;   


bit clk;
bit rst;

wire      awready;
bit       awvalid;
bit[BRAM_AW-1:0] awaddr;

wire      wready;
bit       wvalid;
bit[31:0] wdata;

bit       bready;
wire      bvalid;
wire[1:0] bresp;

wire       arready;
wire       arvalid;
wire[BRAM_AW-1:0] araddr;

wire       rready;
wire       rvalid;
wire[31:0] rdata;

reg _rst;
reg       _awvalid;
reg[BRAM_AW-1:0] _awaddr;
reg       _wvalid;
reg[31:0] _wdata;
reg       _bready;

wire[2:0] cpu_arprot;
wire[2:0] cpu_awprot;
wire       cpu_awvalid;
wire[19:0] cpu_awaddr;
wire       cpu_wvalid;
wire[31:0] cpu_wdata;
wire[3:0]  cpu_wstrb;
wire       cpu_bready;

always #5ns clk = ~clk;

always @ (posedge clk) begin
    _rst     <= rst;
    _awvalid <= awvalid;
    _awaddr  <= awaddr;
    _wvalid  <= wvalid;
    _wdata   <= wdata;
    _bready  <= bready;
end

bit started_pico;

bram_module my_bram(                       // <-- rename here if your IP differs
    .s_axi_aclk(clk),
    .s_axi_aresetn(~_rst),
    .s_axi_araddr(araddr),
    .s_axi_arprot(!started_pico ? 3'd0 : cpu_arprot),
    .s_axi_arready(arready),
    .s_axi_arvalid(arvalid),
    .s_axi_awaddr(!started_pico ? _awaddr : cpu_awaddr),
    .s_axi_awprot(!started_pico ? 3'd0 : cpu_awprot),
    .s_axi_awready(awready),
    .s_axi_awvalid(!started_pico ? _awvalid : cpu_awvalid),
    .s_axi_bready(!started_pico ? _bready : cpu_bready),
    .s_axi_bresp(bresp),
    .s_axi_bvalid(bvalid),
    .s_axi_rdata(rdata),
    .s_axi_rready(rready),
    .s_axi_rvalid(rvalid),
    .s_axi_wdata(!started_pico ? _wdata : cpu_wdata),
    .s_axi_wready(wready),
    .s_axi_wstrb(!started_pico ? 4'b1111 : cpu_wstrb),
    .s_axi_wvalid(!started_pico ? _wvalid : cpu_wvalid)
);

wire trap;
wire[31:0] irq;
wire[31:0] eoi;
wire       trace_valid;
wire[35:0] trace_data;

bit rst_pico;

picorv32_axi pico_core(
    .clk(clk & started_pico),
    .resetn(~rst_pico),
    .trap(trap),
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
    .mem_axi_arvalid(arvalid),
    .mem_axi_arready(arready),
    .mem_axi_araddr (araddr),
    .mem_axi_arprot (cpu_arprot),
    .mem_axi_rvalid (rvalid),
    .mem_axi_rready (rready),
    .mem_axi_rdata  (rdata),
    .irq(irq),
    .eoi(eoi),
    .trace_valid(trace_valid),
    .trace_data(trace_data)
);

reg [7:0] my_memory[1023:0];

// ========================= performance counters =========================
bit     counting;
longint cycles, ar_fetch, ar_data, r_beats, aw_beats, w_beats, b_beats, bus_busy;
longint t_start;

always @(posedge clk) if (counting) begin
    cycles <= cycles + 1;
    // PicoRV32 marks an instruction fetch with arprot[2]
    if (arvalid && arready) begin
        if (cpu_arprot[2]) ar_fetch <= ar_fetch + 1;
        else               ar_data  <= ar_data  + 1;
    end
    if (rvalid  && rready)      r_beats  <= r_beats  + 1;
    if (cpu_awvalid && awready) aw_beats <= aw_beats + 1;
    if (cpu_wvalid  && wready)  w_beats  <= w_beats  + 1;
    if (bvalid && cpu_bready)   b_beats  <= b_beats  + 1;
    if (arvalid || rvalid || cpu_awvalid || cpu_wvalid || bvalid)
        bus_busy <= bus_busy + 1;
end

initial begin
    started_pico = 0;
    rst = 1;
    #20ns;
    rst = 0;
    #20ns;

    $readmemh(HEX_PATH, my_memory);
    if (my_memory[0] === 8'hxx)
        $fatal(1, "could not read %s - check HEX_PATH is absolute", HEX_PATH);

    #40ns;

    for (int i = 0; i < 1024; i+=4) begin
        awvalid = 1;
        wvalid  = 1;
        awaddr  = i;
        wdata   = {my_memory[i+3], my_memory[i+2], my_memory[i+1], my_memory[i+0]};
        #40ns;
        awvalid = 0;
        wvalid  = 0;
        bready  = 1;
        #20ns;
        bready  = 0;
        #20ns;
    end

    #20ns;
    awvalid <= 0; wvalid <= 0; awaddr <= 0; wdata <= 0; bready <= 0;
    #40ns;

    started_pico = 1;
    rst_pico     = 1;
    #20ns;
    rst_pico = 0;

    @(posedge clk);
    t_start  = $time;
    counting = 1;

    fork
        begin
            wait (trap === 1'b1);
            $display("[%0t] ebreak encountered", $time);
        end
        begin
            #200000ns;
            $display("[%0t] timeout: trap never asserted", $time);
        end
    join_any
    disable fork;

    counting = 0;

    $display("");
    $display("================ PicoRV32 =================");
    $display("program              : %s", HEX_PATH);
    $display("instructions retired : %0d", pico_core.picorv32_core.count_instr);
    $display("cycles               : %0d", pico_core.picorv32_core.count_cycle);
    $display("execution time       : %0d ns at 100 MHz", $time - t_start);
    $display("AXI instr fetches    : %0d", ar_fetch);
    $display("AXI data reads       : %0d", ar_data);
    $display("AXI R beats          : %0d", r_beats);
    $display("AXI writes AW/W/B    : %0d / %0d / %0d", aw_beats, w_beats, b_beats);
    $display("bus-busy cycles      : %0d", bus_busy);
    $display("===========================================");
    $display("");

    #20ns;
    dump_regs_ascii();
    $finish;
end

function automatic byte to_printable(input logic [7:0] b);
    return (b >= 8'h20 && b <= 8'h7e) ? b : ".";
endfunction

task automatic dump_regs_ascii();
    logic [31:0] v;
    $display(" reg   |    hex     | ascii (BE) |      signed");
    for (int r = 0; r < 32; r++) begin
        v = (r == 0) ? 32'h0 : pico_core.picorv32_core.cpuregs[r];
        $display(" x%-2d   | 0x%08h |   \"%c%c%c%c\"   | %12d",
                 r, v,
                 to_printable(v[31:24]), to_printable(v[23:16]),
                 to_printable(v[15:8]),  to_printable(v[7:0]),
                 $signed(v));
    end
endtask

endmodule