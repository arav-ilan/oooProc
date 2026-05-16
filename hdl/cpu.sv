module cpu
import cache_types::*;
import rv32i_types::*;
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [31:0]      bmem_addr,
    output  logic               bmem_read,
    output  logic               bmem_write,
    output  logic   [63:0]      bmem_wdata,
    input   logic               bmem_ready,

    input   logic   [31:0]      bmem_raddr,
    input   logic   [63:0]      bmem_rdata,
    input   logic               bmem_rvalid
);
    localparam NUM_PRF_PORTS        = 11;
    localparam NUM_CDB              = 5;
    localparam STORE_QUEUE_DEPTH    = 4;
    localparam ROB_DEPTH            = 16;
    localparam NUM_RS               = 4;

    // cache signals
    logic   [31:0]  i_ufp_mem_addr;
    logic   [3:0]   i_ufp_mem_rmask;
    logic   [31:0]  i_ufp_mem_rdata;
    logic           i_ufp_mem_resp;

    logic   [31:0]  d_ufp_mem_addr;
    logic   [3:0]   d_ufp_mem_rmask;
    logic   [3:0]   d_ufp_mem_wmask;
    logic   [31:0]  d_ufp_mem_rdata;
    logic   [31:0]  d_ufp_mem_wdata;
    logic           d_ufp_mem_resp;

    i_cache_dfp_t       arbiter_to_icache;     // goes from arbiter->icache
    o_cache_dfp_t       icache_to_arbiter;     // goes from icache->arbiter

    i_cache_dfp_t       arbiter_to_dcache;     // goes from arbiter->dcache
    o_cache_dfp_t       dcache_to_arbiter;     // goes from dcache->arbiter

    i_cache_dfp_t       adapter_to_arbiter;
    o_cache_dfp_t       arbiter_to_adapter;

    
    //queue -> decode signals
    fetch_signals_t iq_data_in, iq_data_out;
    logic iq_enqueue, iq_dequeue, iq_empty, iq_full;

    // decode -> rename/dispatch signals
    decode_signals_t decode_signals;

    // drd general signals
    logic   drd_valid; 
    logic   dispatch_ready;
    renamed_registers_t renamed_regs;

    logic   [2:0]   branch_checkpoint_id;

    // dispatch <-> ooo signals
    dispatch_signals_t dispatch_signals;
    logic   dispatch_valid [NUM_RS-1+2:0];
    logic   rs_ready [NUM_RS-1+2:0];

    logic           rob_enqueue;
    logic           rob_full;
    logic           [$clog2(ROB_DEPTH)-1:0] rob_idx, dispatch_rob_idx, rob_head_idx;
    logic           rob_empty;
    rob_data_t      rob_wdata;

    // rrf signals
    logic           rrf_en;     // enable signal for writing to RRF
    rob_data_t      rrf_wdata;
    logic   [5:0]   rollback_rat[31:0];

    // prf
    logic           prf_we[NUM_CDB+1];          // Write enable
    logic   [5:0]   prf_wr_addr[NUM_CDB+1];     // Physical register to write to
    logic   [31:0]  prf_wr_data[NUM_CDB+1];     // Data to write
    logic           prf_wr_valid[NUM_CDB+1];    // Is the data valid?
    logic [5:0] prf_temp_addr;
    logic prf_temp_we, free_alloc_valid;
    
    // Read ports (combinational)
    logic   [5:0]   prf_rd_data_addr[NUM_PRF_PORTS-1:0];   // Physical register to read from for data
    logic   [31:0]  prf_rd_data     [NUM_PRF_PORTS-1:0];    // Data read from ports

    logic   [5:0]   prf_rd_valid_addr[1:0];             // Physical register to read from for validity
    logic           prf_rd_valid    [1:0];               // Is the data from port valid?

    cdb_signals_t cdb_signals[NUM_CDB];

    // rename signal
    logic freelist_enqueue;
    logic [5:0] commit_old_phys_rd;

    // rob/rename branch signals
    logic flush;                            // flush signals for mispredict
    logic branch_instr;                     // in decode, check if instruction is branch
    logic [3:0] branch_id, mispredict_id;   // indexes for rolling back free list in mispredict
    logic [31:0] mispredict_addr;           // new pc in case of mispredict

    //commit order
    logic [63:0] order;

    // prf valid logic
    always_comb begin 

        for(integer i = 0; i <= NUM_CDB; i++) begin
            prf_we[i] = '0;
            prf_wr_addr[i] = '0;        // Physical register to write to
            prf_wr_data[i] = '0;        // Data to write
            prf_wr_valid[i] = '0;        // Is the data valid?       
        end

        // cdb sets things valid
        for(integer i = 0; i < NUM_CDB; i++) begin
            if(cdb_signals[i].reg_writeback) begin
                prf_we[i] = cdb_signals[i].valid;
                prf_wr_addr[i] = cdb_signals[i].rd_paddr;        // Physical register to write to
                prf_wr_data[i] = cdb_signals[i].rd_val;        // Data to write
                prf_wr_valid[i] = cdb_signals[i].valid;        // Is the data valid?  
            end     
        end

        // upon freelist enqueue, invalidate reg to prepare it for potential next cycle use
        if(freelist_enqueue) begin
            prf_we[NUM_CDB] = '1;
            prf_wr_addr[NUM_CDB] = commit_old_phys_rd;        // Physical register to write to
            prf_wr_data[NUM_CDB] = '0;        // Data to write
            prf_wr_valid[NUM_CDB] = '0;        // Is the data valid?
        end
    end



    // prf #(
    //     .NUM_READ_PORTS              (NUM_PRF_PORTS),
    //     .NUM_WRITE_PORTS             (NUM_CDB+1)
    // ) prf (
    //     .*
    // );

    fetch fetch(
        .clk(clk),
        .rst(rst),
        .branch_taken('0),
        .branch_target('0),
        .branch_mispredict(flush),
        .branch_mispredict_target(mispredict_addr),
        .queue_full(iq_full),
        .icache_addr(i_ufp_mem_addr),    
        .icache_rmask(i_ufp_mem_rmask), 
        .icache_rdata(i_ufp_mem_rdata),   
        .icache_resp(i_ufp_mem_resp),
        .fetch_instr(iq_data_in),     
        .enqueue_signal(iq_enqueue) 
    );

    queue #(
        .DATA_WIDTH         ($bits(iq_data_in)),
        .QUEUE_DEPTH        (8)
    )  instruction_queue (
        .clk(clk),
        .rst(rst),
        .flush(flush), 
        .enqueue(iq_enqueue),
        .dequeue(iq_dequeue && renamed_regs.valid),
        .wdata(iq_data_in),
        .rdata(iq_data_out),
        .full(iq_full),
        .empty(iq_empty)
    );

    decode decode (
        .ds_ready(dispatch_ready),
        .us_valid(~iq_empty),
        .rob_full(rob_full),
        .ready(iq_dequeue),
        .valid(drd_valid),
        .fetch_signals(iq_data_out), 
        .decode_signals(decode_signals)
    );

    always_comb begin
        if ((decode_signals.control_signals.branch == 1'b1) || (decode_signals.control_signals.jump == 1'b1)) begin 
            branch_instr = 1'b1;
        end else begin
            branch_instr = 1'b0;
        end

        if (free_alloc_valid) begin 
            prf_temp_we = 1'b1;
            prf_temp_addr = renamed_regs.rd_s;
        end else begin 
            prf_temp_we = 1'b0;
            prf_temp_addr = '0;
        end
    end

    rename rename (
        .clk(clk),
        .rst(rst),
        
        // Input instruction information
        .control_signals(decode_signals.control_signals),
        .drd_signals(decode_signals.drd_signals),

        // Outputs all renames, old rds, and valid
        .renamed_regs(renamed_regs),
        .free_alloc_valid(free_alloc_valid),
        
        // For branch handling
        .branch_instr(branch_instr),    // Instruction is a branch
        .branch_mispredict(flush), // Branch was mispredicted (comes from ROB?)
        .branch_id(branch_id), // Checkpoint ID for this branch (goes to ROB)
        .mispredict_id(mispredict_id),  // input for rollback in case of mispredict on commit (comes from ROB?)
        
        // For commit handling
        .commit_en(freelist_enqueue),       // Instruction is committing
        .commit_old_rd(commit_old_phys_rd),   // Old physical register to free

        .rrf_en(rrf_en),
        .rrf_wdata(rrf_wdata),

        // Interface with RRF (now external)
        .rrf_rollback_rat(rollback_rat)
    );


    dispatch #(
        .ROB_DEPTH          (ROB_DEPTH),
        .NUM_RS             (NUM_RS)
    ) dispatch (
        .decode_signals(decode_signals),

        .valid(dispatch_valid),
        .ds_ready(rs_ready),

        .ready(dispatch_ready),

        .renamed_regs(renamed_regs),

        .rob_idx_in(rob_idx),
        .rob_enqueue(rob_enqueue),
        .rob_wdata(rob_wdata),

        // branch signals to add to ROB
        .branch_id(branch_id),
        
        // output signals to downstream
        .rob_idx_out(dispatch_rob_idx),                        // assuming QUEUE_DEPTH=64 in the ROB
        .dispatch_signals(dispatch_signals),

        // query the prf to see if it is valid
        .prf_rd_valid_addr(prf_rd_valid_addr),              // Physical register to read from for validity
        .prf_rd_valid(prf_rd_valid)                        // Is the data from port valid?
    );

    ROB #(
        .QUEUE_DEPTH          (ROB_DEPTH),
        .NUM_CDB              (NUM_CDB)
    ) ROB (
            .clk(clk),
            .rst(rst),
            .enqueue(rob_enqueue), // signal to enqueue into the FIFO
            .dequeue(rrf_en), //signal that FIFO is dequeuing
            .wdata(rob_wdata), // data to be enqueued into the FIFO
            .rdata(rrf_wdata), // data to be dequeued from the FIFO
            .full(rob_full),
            .empty(rob_empty), 

            // these are the port signals
            .cdb(cdb_signals),

            .flush(flush),
            .mispredict_addr(mispredict_addr),
            .mispredict_id(mispredict_id),
            .rob_id(rob_idx), //tail of rob output for dispatch
            .rob_head_idx(rob_head_idx),
            .commit_order(order)

    );


    ooo #(
        .ROB_DEPTH          (ROB_DEPTH),
        .NUM_PRF_PORTS      (NUM_PRF_PORTS),
        .NUM_RS             (NUM_RS),
        .NUM_CDB            (NUM_CDB),
        .STORE_QUEUE_DEPTH  (STORE_QUEUE_DEPTH)
    ) ooo (
        .clk(clk),
        .rst(rst),

        .us_valid(dispatch_valid),
        .ready(rs_ready),

        .rob_idx_in(dispatch_rob_idx),
        .rob_head_idx(rob_head_idx),
        .dispatch_signals(dispatch_signals),

        // outputs to cdb
        .cdb_candidates(cdb_signals),

        // inputs outputs to prf
        .prf_rd_data_addr(prf_rd_data_addr), // Physical register to read from
        .prf_rd_data(prf_rd_data), // Data read from port 1

        // inputs outputs to mem
        .dmem_addr(d_ufp_mem_addr),
        .dmem_rmask(d_ufp_mem_rmask),
        .dmem_wmask(d_ufp_mem_wmask),
        .dmem_rdata(d_ufp_mem_rdata),
        .dmem_wdata(d_ufp_mem_wdata),
        .dmem_resp(d_ufp_mem_resp),

        .flush(flush)
    );

    rrf RRF (
        .clk(clk),
        .rst(rst),
        .commit_en(rrf_en),
        .rrf_wdata(rrf_wdata),
        .rollback_rat(rollback_rat),
        .commit_old_phys_rd(commit_old_phys_rd),
        .freelist_enqueue(freelist_enqueue)
    );
    
    
    cache imem_cache(
        .clk(clk),
        .rst(rst),

        // ufp/CPU side 
        .ufp_addr(i_ufp_mem_addr),
        .ufp_rmask(i_ufp_mem_rmask),
        .ufp_wmask('0), //imem_cache will never write since it is read only
        .ufp_wdata('0), //imem_cache will never write since it is read only
        .ufp_rdata(i_ufp_mem_rdata),
        .ufp_resp(i_ufp_mem_resp),

        // dfp/DRAM side
        .i_dfp(arbiter_to_icache),
        .o_dfp(icache_to_arbiter)
    );

    cache dmem_cache(
        .clk(clk),
        .rst(rst),

        // ufp/CPU side 
        .ufp_addr(d_ufp_mem_addr),
        .ufp_rmask(d_ufp_mem_rmask),
        .ufp_wmask(d_ufp_mem_wmask),
        .ufp_wdata(d_ufp_mem_wdata),
        .ufp_rdata(d_ufp_mem_rdata),
        .ufp_resp(d_ufp_mem_resp),

        // dfp/DRAM side
        .i_dfp(arbiter_to_dcache),
        .o_dfp(dcache_to_arbiter)
    );

    cache_arbiter arbiter (
        .clk(clk),
        .rst(rst),
        
        .o_icache(icache_to_arbiter),
        .i_icache(arbiter_to_icache),
        .o_dcache(dcache_to_arbiter),
        .i_dcache(arbiter_to_dcache),

        .o_adapter(adapter_to_arbiter),
        .i_adapter(arbiter_to_adapter)
    );

    cacheline_adapter adapter (
        .clk(clk),
        .rst(rst),

        .i_ufp(arbiter_to_adapter),
        .o_ufp(adapter_to_arbiter),

        .dfp_addr(bmem_addr),
        .dfp_read(bmem_read),
        .dfp_write(bmem_write),
        .dfp_rdata(bmem_rdata),
        .dfp_raddr(bmem_raddr),
        .dfp_wdata(bmem_wdata),
        .dfp_ready(bmem_ready),
        .dfp_resp(bmem_rvalid)
    );

    prf #(
        .NUM_READ_PORTS              (NUM_PRF_PORTS),
        .NUM_WRITE_PORTS             (NUM_CDB+1)
    ) prf (
        .*
    );


    logic           monitor_valid    ;
    logic [31:0]    monitor_inst     ;
    logic [63:0]    monitor_order    ;
    logic [4:0]     monitor_rs1_addr ;
    logic [4:0]     monitor_rs2_addr ;
    logic [31:0]    monitor_rs1_rdata;
    logic [31:0]    monitor_rs2_rdata;
    logic [4:0]     monitor_rd_addr  ;
    logic [31:0]    monitor_rd_wdata ;
    logic [31:0]    monitor_pc_rdata ;
    logic [31:0]    monitor_pc_wdata ;
    logic [31:0]    monitor_mem_addr ;
    logic [3:0]     monitor_mem_rmask;
    logic [31:0]    monitor_mem_rdata;
    logic [3:0]     monitor_mem_wmask;
    logic [31:0]    monitor_mem_wdata;

    always_comb begin
        if(rrf_en) begin
            monitor_valid     = rrf_wdata.rvfi.final_valid;
            monitor_inst      = rrf_wdata.rvfi.instr;
            monitor_order     = order;
            monitor_rs1_addr  = rrf_wdata.rvfi.rs1_addr;
            monitor_rs2_addr  = rrf_wdata.rvfi.rs2_addr;
            monitor_rs1_rdata = rrf_wdata.rvfi.rs1_rdata;
            monitor_rs2_rdata = rrf_wdata.rvfi.rs2_rdata;
            monitor_rd_addr   = rrf_wdata.rvfi.rd_addr;
            monitor_rd_wdata  = rrf_wdata.rvfi.rd_wdata;
            monitor_pc_rdata  = rrf_wdata.rvfi.pc_rdata;
            monitor_pc_wdata  = rrf_wdata.rvfi.pc_wdata;
            monitor_mem_addr  = rrf_wdata.rvfi.mem_addr;
            monitor_mem_rmask = rrf_wdata.rvfi.mem_rmask;
            monitor_mem_rdata = rrf_wdata.rvfi.mem_rdata;
            monitor_mem_wmask = rrf_wdata.rvfi.mem_wmask;
            monitor_mem_wdata = rrf_wdata.rvfi.mem_wdata;
        end
        else begin
           monitor_valid     = '0;
           monitor_inst      = 'x;
           monitor_order     = 'x;
           monitor_rs1_addr  = 'x;
           monitor_rs2_addr  = 'x;
           monitor_rs1_rdata = 'x;
           monitor_rs2_rdata = 'x;
           monitor_rd_addr   = 'x;
           monitor_rd_wdata  = 'x;
           monitor_pc_rdata  = 'x;
           monitor_pc_wdata  = 'x;
           monitor_mem_addr = 'x;
           monitor_mem_rmask = 'x;
           monitor_mem_rdata = 'x;
           monitor_mem_wmask = 'x;
           monitor_mem_wdata = 'x;
        end

    end


    endmodule : cpu