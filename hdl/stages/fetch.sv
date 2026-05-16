module fetch
  import rv32i_types::*;

  (
    input   logic           clk,
    input   logic           rst,

    // Branch control signals
    input   logic           branch_taken,
    input   logic  [31:0]   branch_target,

    input   logic           branch_mispredict,
    input   logic  [31:0]   branch_mispredict_target,

    // Queue interface signal
    input   logic           queue_full,

    // Icache interface signals
    output  logic  [31:0]   icache_addr,
    output  logic  [3:0]    icache_rmask,
    input   logic  [31:0]   icache_rdata,
    input   logic           icache_resp,

    // Outputs to the downstream pipeline stage
    output  fetch_signals_t fetch_instr,
    output  logic           enqueue_signal
  );

  // Program counter
  logic [31:0] pc;
  logic [31:0] pc_next;
  logic        fetch_stall;

  // Pending mispredict state
  logic        pending_mispredict;
  logic [31:0] pending_target;

  // Stall when queue is full OR waiting on icache
  assign fetch_stall = queue_full || !icache_resp;

  // PC and pending logic
  always_ff @(posedge clk) begin
    if (rst) begin
      pc                     <= 32'hAAAAA000;
      pending_mispredict     <= 1'b0;
      pending_target         <= 32'b0;
    end else begin
      // If a mispredict arrives under stall, record it
      if (branch_mispredict && fetch_stall) begin
        pending_mispredict <= 1'b1;
        pending_target     <= branch_mispredict_target;
      end
      // Clear pending at the first non-stalled cycle
      else if (!fetch_stall) begin
        pending_mispredict <= 1'b0;
      end

      // Update PC only when not stalled
      if (!fetch_stall)
        pc <= pc_next;
    end
  end

  // Next-PC logic: handle pending mispredict first, then new mispredict, branch, or fall-through
  always_comb begin
    if (pending_mispredict)
      pc_next = pending_target;                 // first redirect to target
    else if (branch_mispredict)
      pc_next = branch_mispredict_target;       // immediate redirect on fresh mispredict
    else if (branch_taken)
      pc_next = branch_target;
    else
      pc_next = pc + 32'd4;
  end

  // Drive Icache interface
  assign icache_addr = pc;
  assign icache_rmask = 4'b1111;

  // Fetch / enqueue logic, with flush when recovering from a stall mispredict
  always_comb begin
    fetch_instr.instr = 32'b0;
    fetch_instr.pc    = 0;
    enqueue_signal    = 1'b0;

    // If we're just coming out of a stall with a pending mispredict, do not accept the stale icache response
    if (!(pending_mispredict && !fetch_stall) && icache_resp && !queue_full && !branch_mispredict) begin
      fetch_instr.instr = icache_rdata;
      fetch_instr.pc    = pc;
      enqueue_signal    = 1'b1;
    end
  end

endmodule : fetch