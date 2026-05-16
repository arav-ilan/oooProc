module dispatch 
import rv32i_types::*;
#(
   parameter               ROB_DEPTH    = 64,
   parameter               NUM_RS       = 3
)
(
    // signals to/from decode
    input   decode_signals_t            decode_signals,

    output  logic                       valid     [NUM_RS-1+2:0],
    input   logic                       ds_ready  [NUM_RS-1+2:0],

    output  logic                       ready,

    // signals from rename
    input   renamed_registers_t         renamed_regs,

    // signals to/from rob
    input   logic [$clog2(ROB_DEPTH)-1:0]       rob_idx_in,
    output  logic                               rob_enqueue,
    output  rob_data_t                          rob_wdata,

    //branch signals from rename (if instr is branch, branch_id to get rollback head ptr)
    input   logic [3:0]                 branch_id,

    // output signals to downstream
    output  logic   [$clog2(ROB_DEPTH)-1:0]     rob_idx_out, // assuming QUEUE_DEPTH=64 in the ROB
    output  dispatch_signals_t                  dispatch_signals,

    // signals to/from prf
    input    logic                      prf_rd_valid    [1:0],              // Is the data from port valid?
    output   logic   [5:0]              prf_rd_valid_addr[1:0]              // Physical register to read from for validity
);

  always_comb begin
    foreach(valid[i])
      valid[i] = '0;

    rob_enqueue = '0;
    rob_wdata = '0;

    dispatch_signals = '0;
    dispatch_signals.renamed_regs = renamed_regs;
    dispatch_signals.control_signals = decode_signals.control_signals;
    dispatch_signals.rvfi_signals = decode_signals.rvfi_signals;

    ready = ds_ready[decode_signals.drd_signals.instruction_type]; // kinda sussy...

    if(decode_signals.control_signals.valid && renamed_regs.valid) begin
      dispatch_signals.rs1_rdy = prf_rd_valid[0];
      dispatch_signals.rs2_rdy = prf_rd_valid[1];
      valid[decode_signals.drd_signals.instruction_type] = '1;

      rob_enqueue = '1;
      rob_wdata.valid = '1;
      rob_wdata.rd_paddr = renamed_regs.rd_s;
      rob_wdata.rd_addr = decode_signals.drd_signals.rd_s;
      rob_wdata.rob_id = rob_idx_in;
      rob_wdata.commit_status = '0;
      rob_wdata.branch_pred = '0;
      rob_wdata.branch_id   = branch_id;
      rob_wdata.branch_result = '0;
      rob_wdata.rvfi = '0;            // we will steal this from the cdb at the end
    end
  end

  assign rob_idx_out = rob_idx_in;
  assign prf_rd_valid_addr[0] = renamed_regs.rs1_s;
  assign prf_rd_valid_addr[1] = renamed_regs.rs2_s;

endmodule