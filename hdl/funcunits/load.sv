module load_fu
import rv32i_types::*;
import lsq_types::*;
#(
   parameter                ROB_DEPTH           = 64,
   parameter                LOAD_RS_DEPTH       = 4,
   parameter                NUM_CDB             = 4,
   parameter                STORE_QUEUE_DEPTH   = 4
)
(
    input   logic                       clk,
    input   logic                       rst,

    input   logic                       flush,

    // Input/output from dispatch
    input   dispatch_signals_t dispatch_signals_in,

    input   logic           us_valid,

    output  logic           valid,
    output  logic           ready,

    input   logic           ds_ready,

    input   logic   [$clog2(ROB_DEPTH)-1:0] rob_idx,
    
    // input from store to keep track of older stores
    input   logic   [$clog2(STORE_QUEUE_DEPTH):0] store_amnt,
    input   logic                                   store_dequeue,

    // input/output to cdb
    input   cdb_signals_t   cdb_in [NUM_CDB],
    output  cdb_signals_t   cdb_out,

    // inputs outputs to prf
    input   logic   [31:0]  prf_rd_data,    // Data read from port 1
    output  logic   [5:0]   prf_rd_addr,    // Physical register to read from (port 1)

    // input/output to memory
    output  logic   [31:0]  dmem_addr,
    output  logic   [3:0]   dmem_rmask,
    input   logic   [31:0]  dmem_rdata,
    input   logic           dmem_resp
);  

    localparam      LOAD_RS_DEPTH_BITS = $clog2(LOAD_RS_DEPTH);

    // loads go ooo with respect to other loads
    // wait until all older stores are gone before loading

    lq_entry_t                              lrs[LOAD_RS_DEPTH];                 // here is our load LRS yay!
    logic       [LOAD_RS_DEPTH_BITS:0]      insertion_index, wakeup_index;      // holds the next index to insert to. MSB = 1 means full/none
    logic       [LOAD_RS_DEPTH_BITS:0]      wakeup_index_reg;
    logic                                   insertion, wakeup, full, issue;     // wakeup = there is an instruction ready to be issued; issue = ready instruction is currently being issued
    logic                                   waiting, valid_dmem_resp, valid_dmem_resp_reg;
    logic       [LOAD_RS_DEPTH_BITS:0]      waiting_index;                      // holds the lrs value that we're waiting on
    logic       [31:0]                      mem_addr, aligned_mem_addr, dmem_rdata_reg;
    logic       [3:0]                       mem_rmask;
    logic       [31:0]                      rs1_v, rd_v;

    logic       [$clog2(ROB_DEPTH)-1:0]     rob_idx_reg; 
    rvfi_t                                  rvfi_signals_reg;
    logic       [5:0]                       rd_s_phy_reg;
    logic       [31:0]                      pc_wdata_reg;
    logic       [31:0]                      rs1_data_reg, mem_addr_reg;
    logic       [2:0]                       load_op_reg;

    always_ff @(posedge clk) begin
        if(rst | flush) begin
            for (integer i = 0; i < LOAD_RS_DEPTH; i++)
                lrs[i] <= '0;
        end else begin
            // if an instruction is currently waking up, and a response comes in OR there's no valid instruction in reg yet
            if(wakeup & (valid_dmem_resp_reg | ~valid))
                lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].valid <= '0;

            // if an instruction is currently being inserted
            if(insertion) begin
                lrs[insertion_index].valid <= '1;
                lrs[insertion_index].rob_idx <= rob_idx;
                lrs[insertion_index].rvfi_signals <= dispatch_signals_in.rvfi_signals;
                lrs[insertion_index].rs1_rdy <= dispatch_signals_in.rs1_rdy;
                lrs[insertion_index].rs1_s <= dispatch_signals_in.renamed_regs.rs1_s;
                lrs[insertion_index].imm <= dispatch_signals_in.control_signals.imm;
                lrs[insertion_index].mem_rmask <= dispatch_signals_in.control_signals.mem_rmask;
                lrs[insertion_index].rd_s_phy <= dispatch_signals_in.renamed_regs.rd_s;
                lrs[insertion_index].pc_wdata <= dispatch_signals_in.control_signals.pc + 4;
                lrs[insertion_index].load_op <= dispatch_signals_in.control_signals.load_op;
                lrs[insertion_index].counter <= store_amnt;
            end

            // update counters
            if(store_dequeue) begin
                foreach(lrs[i]) begin
                    if(lrs[i].counter > 0)
                        lrs[i].counter <= lrs[i].counter - 1'b1;
                end
            end

            // cdb writeback if no immediate dequeue (load queue doesn't support immediate dequeue rn : D )
            foreach(cdb_in[i]) begin
                if (cdb_in[i].valid /*&& ~(cdb_dequeue)*/) begin

                    foreach( lrs[j] ) begin
                        if(lrs[j].valid) begin
                            if(cdb_in[i].reg_writeback & cdb_in[i].rd_paddr == lrs[j].rs1_s)
                                lrs[j].rs1_rdy <= '1;
                        end
                    end

                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if(rst | flush) begin
            dmem_addr <= 'x;
            dmem_rmask <= '0;
            valid <= '0;
        end else begin
            if (wakeup & (valid_dmem_resp_reg | ~valid)) begin
                valid <= '1;
                dmem_addr <= aligned_mem_addr;
                dmem_rmask <= mem_rmask;

                rob_idx_reg <= lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].rob_idx;
                rd_s_phy_reg <= lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].rd_s_phy;
                pc_wdata_reg <= lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].pc_wdata;
                rvfi_signals_reg <= lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].rvfi_signals;
                rs1_data_reg <= prf_rd_data;
                load_op_reg <= lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].load_op;
                mem_addr_reg <= mem_addr;
            end

            // valid only goes low upon dmem_resp
            if(~wakeup & valid_dmem_resp_reg)
                valid <= '0;
        end
    end

    always_ff @( posedge clk ) begin
        if(rst | valid_dmem_resp | flush) begin
            waiting <= '0;
            waiting_index <= { 1'b1, {(LOAD_RS_DEPTH_BITS){1'b0}} };
        end else begin
            if (issue) begin
                waiting <= '1;
                waiting_index <= wakeup_index;
            end
        end
    end

    always_ff @( posedge clk ) begin
        if(rst) begin
            valid_dmem_resp_reg <= '0;
            dmem_rdata_reg <= 'x;
        end else begin
            valid_dmem_resp_reg <= valid_dmem_resp;
            if(valid_dmem_resp) begin
                dmem_rdata_reg <= dmem_rdata;
            end
        end
    end

    always_comb begin
        mem_rmask = '0;
        rd_v = '0;
        unique case (lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].mem_rmask)
            4'b0001: mem_rmask = lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].mem_rmask << mem_addr[1:0];
            4'b0011: mem_rmask = lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].mem_rmask << mem_addr[1:0];
            4'b1111: mem_rmask = lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].mem_rmask;
            default: ;
        endcase

        unique case (load_op_reg)
                load_f3_lb : rd_v = {{24{dmem_rdata_reg[7 +8 *mem_addr_reg[1:0]]}}, dmem_rdata_reg[8 *mem_addr_reg[1:0] +: 8 ]};
                load_f3_lbu: rd_v = {{24{1'b0}}                          , dmem_rdata_reg[8 *mem_addr_reg[1:0] +: 8 ]};
                load_f3_lh : rd_v = {{16{dmem_rdata_reg[15+16*mem_addr_reg[1]  ]}}, dmem_rdata_reg[16*mem_addr_reg[1]   +: 16]};
                load_f3_lhu: rd_v = {{16{1'b0}}                          , dmem_rdata_reg[16*mem_addr_reg[1]   +: 16]};
                load_f3_lw : rd_v = dmem_rdata_reg;
                default    : rd_v = '0;
        endcase
    end

    always_comb begin
        // find first free to insert into
        wakeup = '0;
        insertion_index = {1'b1, {(LOAD_RS_DEPTH_BITS){1'b0}} };
        wakeup_index = {1'b1, {(LOAD_RS_DEPTH_BITS){1'b0}} };

        foreach(lrs[i]) begin
            if(~lrs[i].valid) begin
                insertion_index = $unsigned((LOAD_RS_DEPTH_BITS+1)'(i));
                break;
            end
        end
        
        // wakeup index CANNOT change 
        // check if any are ready for scheduling
        foreach(lrs[i]) begin
            if(lrs[i].valid && lrs[i].counter == '0 && lrs[i].rs1_rdy) begin
                wakeup = '1;
                wakeup_index = $unsigned((LOAD_RS_DEPTH_BITS+1)'(i));
                break;
            end
        end
        
        // set mem_signals
        prf_rd_addr =  lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].rs1_s;
        rs1_v = prf_rd_data;

        // only broadcats to cdb and dequeue once dmem_resp comes back
        cdb_out = '0;
        if(valid_dmem_resp_reg) begin
            cdb_out.valid = '1;
            cdb_out.rob_idx = rob_idx_reg;
            cdb_out.reg_writeback = '1;
            cdb_out.rd_paddr = rd_s_phy_reg;
            cdb_out.rd_val = rd_v;
            cdb_out.pc_wdata = pc_wdata_reg;
            cdb_out.rvfi = rvfi_signals_reg;
            
            cdb_out.rvfi.mem_addr = dmem_addr;
            cdb_out.rvfi.mem_rmask = dmem_rmask;
            cdb_out.rvfi.mem_rdata = dmem_rdata_reg;
            cdb_out.rvfi.rd_wdata = rd_v;
            cdb_out.rvfi.rs1_rdata = rs1_data_reg;
            cdb_out.rvfi.pc_wdata = pc_wdata_reg;
        end
    end

    always_comb begin
        wakeup_index_reg = 'x; /*{1'b1, {(LOAD_RS_DEPTH_BITS){1'b0}} };*/
        if(waiting & ~valid_dmem_resp_reg) wakeup_index_reg = waiting_index;
        else if(wakeup & (valid_dmem_resp_reg | ~valid)) wakeup_index_reg = wakeup_index;
    end

    assign valid_dmem_resp = dmem_resp & (issue | waiting); // dmem resp is only valid if it comes from a waiting period or same cycle during an issue

    assign mem_addr = rs1_v + lrs[wakeup_index_reg[LOAD_RS_DEPTH_BITS-1:0]].imm;
    assign aligned_mem_addr = {mem_addr[31:2], 2'd0};

    assign issue = valid & ds_ready & ~waiting & ~valid_dmem_resp_reg;
    assign insertion = ready & us_valid;
    assign full = insertion_index[LOAD_RS_DEPTH_BITS];
    assign ready = ~full;

endmodule