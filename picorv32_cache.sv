module picorv32_cache #(
        // TODO 
        // Parameterize Configuration for L1 Direct Mapped Cache
        parameter L1_LINES      = 64,
        parameter L1_LINE_WORDS = 4,
        parameter SB_DEPTH      = 4,
        parameter CACHE_STATS   = 0
        ) (
        input clk, resetn,
        // Native PicoRV32 memory interface
        // CPU SIDE
        input  logic        cpu_valid,
        input  logic        cpu_instr,
        output logic        cpu_ready,
        input  logic [31:0] cpu_addr,
        input  logic [31:0] cpu_wdata,
        input  logic [ 3:0] cpu_wstrb,
        output logic [31:0] cpu_rdata,

        // CACHE
        input  logic flush,
        output logic clean,
        output logic hit, miss,

        // MEM SIDE
        output logic        mem_valid,
        output logic        mem_instr,
        input  logic        mem_ready,
        output logic [31:0] mem_addr,
        output logic [31:0] mem_wdata,
        output logic [ 3:0] mem_wstrb,
        input  logic [31:0] mem_rdata
        );

        // L1 CACHE
        // CAPACITY : WORD_SIZE * L1_LINES * L1_LINE_WORDS
        // ARCHITECTURE : 
        //  - DIRECT MAPPED
        //  - NO WRITE ALLOCATE
        //  - WRITE THROUGH
        //  - STORE BUFFER
        //  - 0-WAIT 

        // L1 cache
        // index, tag, offset
        // addr : [ tag / index / offset / 1:0 ]
        localparam l1_size_offset = $clog2(L1_LINE_WORDS);
        localparam l1_size_index  = $clog2(L1_LINES);
        localparam l1_size_tag    = 32 - (2 + l1_size_offset + l1_size_index);

        (* ram_style = "distributed" *) // compiler directive to warn if no LUTRAM inference  has occured.
        logic [31:0]            l1_cache_data  [L1_LINES*L1_LINE_WORDS];
        logic [l1_size_tag-1:0] l1_cache_tag   [L1_LINES];
        logic                   l1_cache_valid [L1_LINES];

        // store buffer
        localparam sb_size_ptr = $clog2(SB_DEPTH);

        logic [sb_size_ptr-1:0] sb_head, sb_tail;
        logic [sb_size_ptr:0] sb_count;

        logic [31:0] sb_addr  [SB_DEPTH]; 
        logic [31:0] sb_data  [SB_DEPTH];
        logic [3:0]  sb_wstrb [SB_DEPTH];

        // first define getters
        function automatic logic[l1_size_offset-1:0] get_offset (logic [31:0] addr);
                return addr[2 +: l1_size_offset];
        endfunction
        function automatic logic[l1_size_index-1:0] get_index (logic [31:0] addr);
                return addr[(2 + l1_size_offset) +: l1_size_index];
        endfunction
        function automatic logic[l1_size_tag-1:0] get_tag (logic [31:0] addr); 
                return addr[31 -: l1_size_tag];
        endfunction

        wire [l1_size_offset-1:0] req_offset = get_offset(cpu_addr);
        wire [l1_size_index -1:0] req_index  = get_index (cpu_addr);
        wire [l1_size_tag   -1:0] req_tag    = get_tag   (cpu_addr);

        assign hit  = cpu_valid && l1_cache_valid[req_index] && (req_tag == l1_cache_tag[req_index]);
        assign miss = ~hit && cpu_valid;


        // states for FSM
        // controls action on cache MISS
        typedef enum logic [2:0] {
                IDLE,
                FILL
        } l1_cache_state_t;
        l1_cache_state_t l1_cache_state, l1_cache_state_n;

        // FILL state symbols start
        logic [l1_size_offset-1:0] beat; // a beat is defined as one word transfer in a burst
        logic [31:0] fill_addr; // address space to be worked on
        wire [l1_size_index-1:0] fill_index = get_index(fill_addr);
        wire beat_done = mem_valid && mem_ready;
        wire last_beat = (beat == l1_size_offset'(L1_LINE_WORDS-1));
        wire fill_done = last_beat && beat_done;
        // FILL state symbols end

        // ONE WRITE PORT FOR LUTRAM INFERENCE
        // these organize the indexing, the write port is further below.
        logic [l1_size_index-1 :0] cache_index;
        logic [l1_size_offset-1:0] cache_offset;
        always_comb begin
                cache_index  = l1_cache_state == IDLE ? req_index : fill_index;
                cache_offset = l1_cache_state == IDLE ? req_offset : beat;
        end
        // END

        logic xfer_wait; // need to hold low for at least one cycle between mem transactions

        // sb ptrs and status
        wire sb_empty = (sb_count == 0);
        wire sb_full  = (sb_count == SB_DEPTH);
        wire sb_push  = (l1_cache_state == IDLE) && cpu_valid && (cpu_wstrb != 0) && ~sb_full;
        wire sb_pop   = (l1_cache_state == IDLE) && beat_done && ~sb_empty;
        assign clean  = (l1_cache_state == IDLE) && sb_empty; 

        always_comb begin
                mem_valid = '0;
                mem_instr = '0;
                cpu_ready = '0;
                mem_addr  = '0;
                mem_wdata = '0;
                mem_wstrb = '0;
                cpu_rdata = '0;
                l1_cache_state_n = l1_cache_state;

                case (l1_cache_state) 
                        IDLE: begin
                                if (sb_empty == 0) begin // drive signals from SB
                                        mem_valid = ~xfer_wait;
                                        mem_addr  = sb_addr [sb_head];
                                        mem_wdata = sb_data [sb_head];
                                        mem_wstrb = sb_wstrb[sb_head];
                                end
                                if (cpu_valid && (cpu_wstrb != 0)) begin
                                        // WRITE HIT & MISS
                                        cpu_ready = ~sb_full; // stall CPU if sb full
                                end
                                else if (hit == 1 && cpu_wstrb == 0) begin 
                                        // READ HIT
                                        cpu_rdata = l1_cache_data[{cache_index,cache_offset}];
                                        cpu_ready = 1;
                                end 
                                else if (miss == 1 && sb_empty && ~xfer_wait) begin
                                        // READ MISS
                                        l1_cache_state_n = FILL;
                                end
                        end
                        FILL: begin
                                mem_valid = !xfer_wait;
                                mem_addr  = {fill_addr[31:l1_size_offset + 2], beat, 2'b00};
                                mem_instr = cpu_instr;
                                if (fill_done) begin
                                        l1_cache_state_n = IDLE;
                                end
                        end
                endcase
        end

        always_ff @(posedge clk) begin 
                if (!resetn) begin
                        for (int i = 0; i < L1_LINES; i++) begin
                                l1_cache_valid[i] <= '0;
                        end
                        l1_cache_state <= IDLE;
                        beat <= '0;
                        xfer_wait <= 0;
                        sb_head <= '0;
                        sb_tail <= '0;
                        sb_count <= '0;
                end
                else begin
                        l1_cache_state <= l1_cache_state_n;
                        xfer_wait <= beat_done;

                        // maintain SB 
                        if (sb_push) sb_tail <= sb_tail + 1;
                        if (sb_pop)  sb_head <= sb_head + 1;
                        sb_count <= sb_count + sb_push - sb_pop;

                        // SB writethrough
                        if (sb_push) begin
                                sb_addr [sb_tail] <= cpu_addr;
                                sb_data [sb_tail] <= cpu_wdata;
                                sb_wstrb[sb_tail] <= cpu_wstrb;
                        end

                        case (l1_cache_state)
                                IDLE: begin
                                        if (l1_cache_state_n == FILL) begin
                                                fill_addr <= cpu_addr; // latch for filling
                                                l1_cache_valid[req_index] <= 0; // eagerly mark as invalid
                                                beat <= '0;
                                        end
                                end
                                FILL: begin
                                        if (beat_done == 1) begin
                                                beat <= beat + 1;
                                                if (last_beat == 1) begin
                                                        l1_cache_tag[fill_index] <= get_tag(fill_addr);
                                                        l1_cache_valid[fill_index] <= 1;
                                                end
                                        end
                                end
                        endcase
                end
        end

        // ONE WRITE PORT FOR THE CACHE FOR LUTRAM
        // need to organize the two cases of {write,fill} into one write port
        // to synthesize to LUTRAM for area optimization
        wire       cache_fill_we = (l1_cache_state == FILL) && beat_done;
        wire [3:0] cache_wstrb   = cache_fill_we ? 4'hF : ((sb_push && hit) ? cpu_wstrb : 4'h0); // in english: if filling, full wstrb; if a write + hit, wstrb from cpi; if a miss no write: idle -> fill
        wire [31:0] cache_wdata = cache_fill_we ? mem_rdata : cpu_wdata;
        always_ff @(posedge clk) begin
                for (int b = 0; b < 4; b++) begin
                        if (cache_wstrb[b]) begin
                                l1_cache_data[{cache_index,cache_offset}][8*b +: 8] <= cache_wdata[8*b +: 8];
                        end
                end
        end

        generate if (CACHE_STATS) begin : cache_stats
                logic [31:0] read_hits, read_misses, write_hits, write_misses;
                logic last_cycle_fill_done;
                always_ff @(posedge clk) begin
                        if (~resetn) begin
                                read_hits    <= '0;
                                read_misses  <= '0;
                                write_hits   <= '0;
                                write_misses <= '0;
                                last_cycle_fill_done <= 0;
                        end
                        else begin
                                last_cycle_fill_done <= fill_done;
                                if (hit && cpu_wstrb == 0 && ~(last_cycle_fill_done)) // READ HIT
                                        read_hits <= read_hits + 1;
                                if (miss && l1_cache_state == IDLE && l1_cache_state_n == FILL) // READ MISS
                                        read_misses <= read_misses + 1;
                                if (hit && sb_push) // WRITE HIT
                                        write_hits <= write_hits + 1;
                                if (miss && sb_push) // WRITE MISS
                                        write_misses <= write_misses + 1;

                        end
                end
        end endgenerate
endmodule 
