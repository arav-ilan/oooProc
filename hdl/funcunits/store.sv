module store_fu
import rv32i_types::*;
import lsq_types::*;
#(
   parameter                ROB_DEPTH = 64,
   parameter                STORE_QUEUE_DEPTH = 4,
   parameter                NUM_CDB        = 4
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

    // input   logic           ds_ready,

    input   logic   [$clog2(ROB_DEPTH)-1:0] rob_idx,
    
    // input/output with ROB
    input   logic   [$clog2(ROB_DEPTH)-1:0] rob_head_idx,

    // output to load queue
    output  logic   [$clog2(STORE_QUEUE_DEPTH):0]   store_amnt,
    output  logic                                   dequeue,

    // input/output to cdb
    input   cdb_signals_t   cdb_in [NUM_CDB],
    output  cdb_signals_t   cdb_out,

    // inputs outputs to prf
    input   logic   [31:0]  prf_rd_data1,    // Data read from port 1
    input   logic   [31:0]  prf_rd_data2,    // Data read from port 2
    output  logic   [5:0]   prf_rd_addr1,    // Physical register to read from (port 1)
    output  logic   [5:0]   prf_rd_addr2,    // Physical register to read from (port 2)

    // input/output to memory
    output  logic   [31:0]  dmem_addr,
    output  logic   [3:0]   dmem_wmask,
    output  logic   [31:0]  dmem_wdata,
    input   logic           dmem_resp
);

    // stores can only leave the queue once: 1) both operands are ready AND 2) it is at the head of the rob

    localparam      PTR_WIDTH           =  $clog2(STORE_QUEUE_DEPTH); // the pointer width is needs to be 1 higher than the queue depth to indicate overflow
    localparam      QUEUE_DEPTH_BITS    =  $clog2(STORE_QUEUE_DEPTH) - 1;
    localparam      NUM_CDB_BIT_WIDTH   = $clog2(NUM_CDB);

    logic   [PTR_WIDTH:0]        head;
    logic   [PTR_WIDTH:0]        tail;
    sq_entry_t                   fifo_queue[STORE_QUEUE_DEPTH]; // here is our queue yay!


    logic                           full, empty, enqueue, wakeup;
    sq_entry_t                      wdata, rdata;
    logic       [31:0]              mem_addr, aligned_mem_addr;
    logic       [3:0]               mem_wmask;
    logic       [31:0]              mem_wdata;

    logic       [31:0]              rs1_v, rs2_v;

    logic   [$clog2(STORE_QUEUE_DEPTH):0]   num_entries;

    control_signals_t       control_signals;


    logic   [$clog2(ROB_DEPTH)-1:0] rob_idx_reg;
    logic   [31:0]                  pc_wdata_reg, rs1_rdata_reg, rs2_rdata_reg;
    rvfi_t                          rvfi_signals_reg;

    always_ff @(posedge clk) begin
        if(rst | flush) begin
            head <= '0;
            tail <= '0;
            num_entries <= '0;
            for (integer i = 0; i < STORE_QUEUE_DEPTH; i++)
                fifo_queue[i] <= '0;
        end else begin

            casez ({enqueue, dequeue, full, empty})
                // dequeue
                4'b01?0: begin
                    head <= head + 1'b1;
                    num_entries <= num_entries - 1'b1;
                end

                // enqueue
                4'b100?: begin
                    fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
                    tail <= tail + 1'b1;
                    num_entries <= num_entries + 1'b1;
                end

                // enqueue+dequeue from a non-empty queue that may or may not be full
                4'b11?0: begin
                    fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
                    head <= head + 1'b1;
                    tail <= tail + 1'b1;
                end

                // all other cases will not be reached/we should do nothing
                default: ;
            endcase

            // cdb writeback if no immediate dequeue
            foreach(cdb_in[i]) begin
                if (cdb_in[i].valid) begin

                    foreach( fifo_queue[j] ) begin
                    
                        if(cdb_in[i].reg_writeback & cdb_in[i].rd_paddr == fifo_queue[j].rs1_s)
                            fifo_queue[j].rs1_rdy <= '1;

                        if(cdb_in[i].reg_writeback & cdb_in[i].rd_paddr == fifo_queue[j].rs2_s)
                            fifo_queue[j].rs2_rdy <= '1;

                    end

                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if(rst | flush) begin
            dmem_addr <= 'x;
            dmem_wmask <= '0;
            dmem_wdata <= 'x;
            valid <= '0;
        end else begin
            if (dequeue) begin
                valid <= '1;
                dmem_addr <= aligned_mem_addr;
                dmem_wmask <= mem_wmask;
                dmem_wdata <= mem_wdata;

                rob_idx_reg <= rdata.rob_idx;
                pc_wdata_reg <= rdata.pc_wdata;
                rs1_rdata_reg <= prf_rd_data1;
                rs2_rdata_reg <= prf_rd_data2;
                rvfi_signals_reg <= rdata.rvfi_signals;
            end

            // valid only goes low upon dmem_resp
            if(~wakeup & dmem_resp)
                valid <= '0;
        end
    end

    always_comb begin
        mem_wdata = '0;
        mem_wmask = '0;

        unique case (rdata.mem_wmask)
            4'b0001: mem_wmask = rdata.mem_wmask << mem_addr[1:0];
            4'b0011: mem_wmask = rdata.mem_wmask << mem_addr[1:0];
            4'b1111: mem_wmask = rdata.mem_wmask;
            default: ;
        endcase

        unique case (mem_wmask)
            4'b0001, 4'b0010, 4'b0100, 4'b1000: mem_wdata[8 * mem_addr[1:0] +: 8 ] = rs2_v[7 :0];
            4'b0011, 4'b0110, 4'b1100: mem_wdata[16* mem_addr[1]   +: 16] = rs2_v[15:0];
            4'b1111: mem_wdata = rs2_v;
            default: ;
        endcase
    end

    always_comb begin
        wdata.rob_idx = rob_idx;
        wdata.rvfi_signals = dispatch_signals_in.rvfi_signals;
        wdata.rs1_rdy = dispatch_signals_in.rs1_rdy;
        wdata.rs1_s = dispatch_signals_in.renamed_regs.rs1_s;
        wdata.rs2_rdy = dispatch_signals_in.rs2_rdy;
        wdata.rs2_s = dispatch_signals_in.renamed_regs.rs2_s;
        wdata.rs2_s = dispatch_signals_in.renamed_regs.rs2_s;
        wdata.imm = control_signals.imm;
        wdata.mem_wmask = control_signals.mem_wmask;
        wdata.pc_wdata = control_signals.pc+4;
        cdb_out = '0;

        prf_rd_addr1 =  rdata.rs1_s;
        prf_rd_addr2 = rdata.rs2_s;

        rs1_v = prf_rd_data1;
        rs2_v = prf_rd_data2;

        if(dmem_resp) begin
            cdb_out.valid = '1;
            cdb_out.rob_idx = rob_idx_reg;
            cdb_out.reg_writeback = '0;
            cdb_out.rd_paddr = '0;
            cdb_out.rd_val = '0;
            cdb_out.pc_wdata = pc_wdata_reg;
            cdb_out.rvfi = rvfi_signals_reg;

            cdb_out.rvfi.mem_addr = dmem_addr;
            cdb_out.rvfi.mem_wmask = dmem_wmask;
            cdb_out.rvfi.mem_wdata = dmem_wdata;
            cdb_out.rvfi.rs1_rdata = rs1_rdata_reg;
            cdb_out.rvfi.rs2_rdata = rs2_rdata_reg;
            cdb_out.rvfi.pc_wdata = pc_wdata_reg;
        end
    end

    assign  rdata = fifo_queue[head[PTR_WIDTH-1:0]];
    assign  mem_addr = rs1_v + rdata.imm;
    assign  aligned_mem_addr = {mem_addr[31:2], 2'd0};

    assign  control_signals = dispatch_signals_in.control_signals;

    assign  store_amnt = dequeue ? num_entries - 1'b1 : num_entries;

    assign  enqueue = ready & us_valid;

    assign  dequeue = wakeup & (~valid | dmem_resp);

    assign  full  = ((head[PTR_WIDTH] != tail[PTR_WIDTH]) && (head[PTR_WIDTH-1:0] == tail[PTR_WIDTH-1:0])); //MSB does not match
    assign  empty = (head == tail); //everything matches!

    assign  wakeup = ~empty & ((fifo_queue[head[PTR_WIDTH-1:0]].rob_idx == rob_head_idx && fifo_queue[head[PTR_WIDTH-1:0]].rs1_rdy && fifo_queue[head[PTR_WIDTH-1:0]].rs2_rdy));
    assign  ready = ~full;

endmodule