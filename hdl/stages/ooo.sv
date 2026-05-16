// handles all out of order processes
module ooo
import rv32i_types::*;
import lsq_types::lsq_e;
#(
   parameter                  STORE_QUEUE_DEPTH     = 4,
   parameter                  ROB_DEPTH             = 16,
   parameter                  NUM_PRF_PORTS         = 11,
   parameter                  NUM_RS                = 4,
   parameter                  NUM_CDB               = 5
)
(
    input   logic           clk,
    input   logic           rst,

    input   logic                                       us_valid[NUM_RS-1 + 2:0],   // extra 2 for load and store queue
    output  logic                                       ready   [NUM_RS-1 + 2:0],   // extra 2 for load and store queue
    
    // inputs outputs from dispatch
    input   logic   [$clog2(ROB_DEPTH)-1:0]     rob_idx_in,         // rob index of instruction
    input   logic   [$clog2(ROB_DEPTH)-1:0]     rob_head_idx,       // for store queue
    input   dispatch_signals_t                  dispatch_signals,

    // outputs to cdb
    output  cdb_signals_t                       cdb_candidates[NUM_CDB],

    // inputs outputs to prf
    output  logic   [5:0]   prf_rd_data_addr    [NUM_PRF_PORTS-1:0], // Physical register to read from
    input   logic   [31:0]  prf_rd_data         [NUM_PRF_PORTS-1:0], // Data read from port 1

    // inputs outputs to dcache/mem
    output  logic   [31:0]  dmem_addr,
    output  logic   [3:0]   dmem_rmask,
    output  logic   [3:0]   dmem_wmask,
    input   logic   [31:0]  dmem_rdata,
    output  logic   [31:0]  dmem_wdata,
    input   logic           dmem_resp,

    input   logic           flush
);

    //***********************************
    // reservation station instantiations
    //***********************************
    
    localparam NUM_RS_BITS = $clog2(NUM_RS);

    logic                           rs_valid            [NUM_RS];
    dispatch_signals_t              rs_dispatch_out     [NUM_RS];
    logic [$clog2(ROB_DEPTH)-1:0]   rs_rob_idx_out      [NUM_RS];
    logic                           issue_ready         [NUM_RS];

    genvar i;
    generate
        for (i = 0; i < NUM_RS; i++) begin : gen_rs_units
            rs #(
                .DEPTH          (4),
                .ROB_DEPTH      (ROB_DEPTH),
                .NUM_CDB        (NUM_CDB)
            ) rs_inst (
                .clk(clk),
                .rst(rst),

                .dispatch_signals_in(dispatch_signals),
                .rob_idx_in(rob_idx_in),

                .us_valid(us_valid[i]),
                .ready(ready[i]),

                .valid(rs_valid[i]),
                .ds_ready(issue_ready[i]),

                .dispatch_signals_out(rs_dispatch_out[i]),
                .rob_idx_out(rs_rob_idx_out[i]),
                .flush(flush),

                .cdb( cdb_candidates )
            );
        end
    endgenerate



    //***********************************
    // issue unit instantiations
    //***********************************

    logic                           issue_valid             [NUM_RS];
    logic [$clog2(ROB_DEPTH)-1:0]   issue_rob_idx_out       [NUM_RS];
    logic                           fu_ready                [NUM_RS];
    issue_signals_t                 issue_signals           [NUM_RS];


    // genvar i;
    generate
        for (i = 0; i < NUM_RS; i++) begin : gen_issue_units
            issue issue_inst (
                .clk(clk),
                .rst(rst),

                // input and outputs to RS
                .dispatch_signals(rs_dispatch_out[i]),
                .rob_idx_in(rs_rob_idx_out[i]),

                .us_valid(rs_valid[i]),
                .ready(issue_ready[i]),

                // input and outputs to functional unit
                .valid(issue_valid[i]),
                .ds_ready(fu_ready[i]),
                .issue_signals(issue_signals[i]),
                .rob_idx_out(issue_rob_idx_out[i]),
                // inputs outputs to prf
                .prf_rd_data1(prf_rd_data[2*i]),
                .prf_rd_data2(prf_rd_data[2*i+1]),
                .prf_rd_addr1(prf_rd_data_addr[2*i]),
                .prf_rd_addr2(prf_rd_data_addr[2*i+1])
            );
        end
    endgenerate


    //***********************************
    // functional unit instantiations
    //***********************************
    // logic           arbiter_ready   [3:0];
    cdb_signals_t                           cdb_reg[NUM_CDB];

    int_alu_fu alu (

        // Input from reservation station
        .issue_signals(issue_signals[ALU]),  // Control signals

        .us_valid(issue_valid[ALU]),
        .ready(fu_ready[ALU]),

        .rob_idx(issue_rob_idx_out[ALU]),
        .flush(flush),
        // Output to Common Data Bus (CDB)
        .cdb(cdb_reg[CDB_ALU])
    );

    multiplier_fu multiplier (
        .clk(clk),
        .rst(rst),
        // Input from reservation station
        .issue_signals(issue_signals[MULTIPLIER]),  // Control signals
        .us_valid(issue_valid[MULTIPLIER]),
        .ready(fu_ready[MULTIPLIER]),
        .rob_idx(issue_rob_idx_out[MULTIPLIER]),
        // Output to Common Data Bus (CDB)
        .cdb(cdb_reg[CDB_MULTIPLIER]), 
        .branch(flush)
    );

    divider_fu divider (
        .clk(clk),
        .rst(rst),
        // Input from reservation station
        .issue_signals(issue_signals[DIVIDER]),  // Control signals
        .us_valid(issue_valid[DIVIDER]),
        .ready(fu_ready[DIVIDER]),
        .rob_idx(issue_rob_idx_out[DIVIDER]),
        // Output to Common Data Bus (CDB)
        .cdb(cdb_reg[CDB_DIVIDER]),
        .branch(flush) 
    );

    branch_fu branch (

        // Input from reservation station
        .issue_signals(issue_signals[BRU]),  // Control signals

        .us_valid(issue_valid[BRU]),
        .ready(fu_ready[BRU]),

        .rob_idx(issue_rob_idx_out[BRU]),
        .flush(flush),
        // Output to Common Data Bus (CDB)
        .cdb(cdb_reg[CDB_BRANCH])
    );


    logic   [$clog2(ROB_DEPTH)-1:0] store_head_idx;
    logic   [31:0]                  dmem_addr_candidate [2];
    logic                           mem_arbiter_rdy     [2];
    logic                           lsq_valid           [2];
    cdb_signals_t                   cdb_lsq             [2];

    logic   [3:0]   load_rmask;
    logic   [3:0]   store_wmask, pcsb_wmask;
    logic   [31:0]  load_rdata, store_wdata, store_addr, pcsb_wdata;
    logic           load_valid, load_resp, store_resp, store_valid, pcsb_resp, pcsb_hit;

    logic   [$clog2(STORE_QUEUE_DEPTH):0]   store_amnt;
    logic                                   store_dequeue;

    store_fu # (
        .ROB_DEPTH          (ROB_DEPTH),
        .STORE_QUEUE_DEPTH  (STORE_QUEUE_DEPTH),
        .NUM_CDB            (NUM_CDB)
    ) store_queue (
        .clk(clk),
        .rst(rst),
        .flush(flush),

        // Input/output from dispatch
        .dispatch_signals_in(dispatch_signals),

        .us_valid(us_valid[NUM_RS]),

        .valid(store_valid),
        .ready(ready[NUM_RS]),

        // .ds_ready(mem_arbiter_rdy[lsq_types::LSQ_STORE]),

        .rob_idx(rob_idx_in),
        
        // input/output with ROB
        .rob_head_idx(rob_head_idx),

        // output to load queue
        .store_amnt(store_amnt),
        .dequeue(store_dequeue),

        // cdb
        .cdb_in(cdb_candidates),
        .cdb_out(cdb_lsq[lsq_types::LSQ_STORE]),

        // inputs outputs to prf
        .prf_rd_data1(prf_rd_data[2*NUM_RS]),
        .prf_rd_data2(prf_rd_data[2*NUM_RS+1]),
        .prf_rd_addr1(prf_rd_data_addr[2*NUM_RS]),
        .prf_rd_addr2(prf_rd_data_addr[2*NUM_RS+1]),

        // input/output to memory
        .dmem_addr(store_addr),
        .dmem_wmask(store_wmask),
        .dmem_wdata(store_wdata),
        .dmem_resp(store_resp)
    );

    load_fu #(
        .ROB_DEPTH           (ROB_DEPTH),
        .LOAD_RS_DEPTH       (4),
        .NUM_CDB             (NUM_CDB),
        .STORE_QUEUE_DEPTH   (STORE_QUEUE_DEPTH)
    ) load_queue (

        .clk(clk),
        .rst(rst),
        .flush(flush),

        // Input/output from dispatch
        .dispatch_signals_in(dispatch_signals),

        .us_valid(us_valid[NUM_RS+1]),

        .valid(load_valid),
        .ready(ready[NUM_RS+1]),

        .ds_ready(pcsb_hit ? '1 : mem_arbiter_rdy[lsq_types::LSQ_LOAD]),

        .rob_idx(rob_idx_in),
    
        // input from store to keep track of older stores
        .store_amnt(store_amnt),
        .store_dequeue(store_dequeue),

        // input/output to cdb
        .cdb_in(cdb_candidates),
        .cdb_out(cdb_lsq[lsq_types::LSQ_LOAD]),

        // inputs outputs to prf
        .prf_rd_data(prf_rd_data[2*NUM_RS+2]),
        .prf_rd_addr(prf_rd_data_addr[2*NUM_RS+2]),

        // input/output to memory
        .dmem_addr(dmem_addr_candidate[lsq_types::LSQ_LOAD]),
        .dmem_rmask(load_rmask),
        .dmem_rdata(pcsb_hit ? load_rdata : dmem_rdata),
        .dmem_resp(load_resp | pcsb_hit) // sus, idk tbh?
    );


    //***********************************
    // post commit store buffer
    //***********************************

    PCSB #(
        .ROB_DEPTH(ROB_DEPTH),
        .PCSB_DEPTH(2)
    ) pcsb (
        .clk(clk),
        .rst(rst),

        .us_valid(store_valid),

        .valid(lsq_valid[lsq_types::LSQ_STORE]),
        .ds_ready(mem_arbiter_rdy[lsq_types::LSQ_STORE]),

        // input/output to store
        .store_addr(store_addr),
        .store_wmask(store_wmask),
        .store_wdata(store_wdata),
        .store_resp(store_resp),

        // input/output to load
        .load_valid(load_valid),
        .load_addr(dmem_addr_candidate[lsq_types::LSQ_LOAD]),
        .load_rmask(load_rmask),
        .pcsb_hit(pcsb_hit),

        // input/output to memory
        .load_request(lsq_valid[lsq_types::LSQ_LOAD]),
        .load_rdata(load_rdata),
        .dmem_addr(dmem_addr_candidate[lsq_types::LSQ_STORE]),
        .dmem_wmask(pcsb_wmask),
        .dmem_wdata(pcsb_wdata),
        .dmem_resp(pcsb_resp)
    );

    //***********************************
    // load/store arbiter
    //***********************************

    logic waiting, request, waiting_line, discard;

    always_ff @( posedge clk ) begin
        if(rst | dmem_resp)
            discard <= '0;
        else begin
            if(flush & request) begin
                discard <= '1;
            end
        end
    end

    always_ff @( posedge clk ) begin
        if(rst | dmem_resp | flush) begin
            waiting <= '0;
            waiting_line <= '0;
        end else begin
            if (request & ~waiting) begin
                waiting <= '1;
                if(lsq_valid[lsq_types::LSQ_STORE])
                    waiting_line <= '1;
                if(lsq_valid[lsq_types::LSQ_LOAD])
                    waiting_line <= '0;
            end
        end
    end

    always_comb begin
        dmem_rmask = '0;
        dmem_wmask = '0;
        dmem_wdata = 'x;
        dmem_addr = 'x;

        load_resp = '0;
        pcsb_resp = '0;

        cdb_reg[CDB_MEMORY] = '0;

        foreach(mem_arbiter_rdy[i])
            mem_arbiter_rdy[i] = ~waiting;

        // prioritize loads
        if(lsq_valid[lsq_types::LSQ_LOAD] & (~waiting | ~waiting_line)) begin
            dmem_addr = dmem_addr_candidate[lsq_types::LSQ_LOAD];
            dmem_rmask = load_rmask;
            load_resp = dmem_resp & ~discard;
        end else if (lsq_valid[lsq_types::LSQ_STORE] & (~waiting | waiting_line)) begin
            dmem_addr = dmem_addr_candidate[lsq_types::LSQ_STORE];
            dmem_wmask = pcsb_wmask;
            dmem_wdata = pcsb_wdata;
            pcsb_resp = dmem_resp & ~discard;
        end

        // cdb, wire in whichever one is valid because they'll never be valid in the same cycle anyway
        if(cdb_lsq[lsq_types::LSQ_LOAD].valid)
            cdb_reg[CDB_MEMORY] = cdb_lsq[lsq_types::LSQ_LOAD];
        if(cdb_lsq[lsq_types::LSQ_STORE].valid)
            cdb_reg[CDB_MEMORY] = cdb_lsq[lsq_types::LSQ_STORE];
    end

    assign request = lsq_valid[lsq_types::LSQ_LOAD] | lsq_valid[lsq_types::LSQ_STORE];

    //***********************************
    // cdb
    //***********************************

    always_ff @(posedge clk) begin
        if(rst|flush) begin
            foreach(cdb_candidates[i])
                cdb_candidates[i] <= '0;
        end else begin
            cdb_candidates[CDB_ALU] <= cdb_reg[CDB_ALU];
            cdb_candidates[CDB_MULTIPLIER] <= cdb_reg[CDB_MULTIPLIER];
            cdb_candidates[CDB_DIVIDER] <= cdb_reg[CDB_DIVIDER];
            cdb_candidates[CDB_MEMORY] <= cdb_reg[CDB_MEMORY];
            cdb_candidates[CDB_BRANCH] <= cdb_reg[CDB_BRANCH];
        end
    end


endmodule : ooo
