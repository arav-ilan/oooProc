module divider_fu
import rv32i_types::*;
#(
  parameter inst_a_width      = 32,
  parameter inst_b_width      = 32,
  parameter inst_num_stages   = 16,
  parameter inst_stall_mode   = 0,
  parameter inst_rem_mode     = 1,
  parameter inst_tc_mode      = 1,
  parameter inst_rst_mode     = 1,
  parameter inst_op_iso_mode  = 0,
  parameter ROB_DEPTH    = 16
)
(
  input   logic   clk,
  input   logic   rst,

  input  issue_signals_t                  issue_signals,
  input  logic                            us_valid,
  input   logic   [$clog2(ROB_DEPTH)-1:0] rob_idx,
  // output logic                             stall, // stall if and when arbitration of cdb (not used)

  output logic                             ready, // ready to accept a new issue
  input   logic                           branch,
  output cdb_signals_t                     cdb
 );
 
  control_signals_t control_signals;
  assign control_signals = issue_signals.control_signals;
    
  logic                                div_valid;
  logic [inst_a_width:0]               op_a_ext;
  logic [inst_b_width:0]               op_b_ext;
  logic                                divide_by_0_inst; 
  logic [inst_b_width : 0]             remainder_inst;
  logic [inst_a_width : 0]             quotient_inst;

   always_ff @(posedge clk) begin
    if (rst || branch) begin
      op_a_ext    <= '0;
      op_b_ext    <= '0;
    end
    else begin
      op_a_ext    <= op_a_ext;
      op_b_ext    <= op_b_ext;
      if (us_valid) begin
        unique case (issue_signals.control_signals.multdivop)
          multdiv_f3_div, multdiv_f3_rem: begin
            op_a_ext <= {issue_signals.rs1_v[inst_a_width-1], issue_signals.rs1_v}; // sign‑extend
            op_b_ext <= {issue_signals.rs2_v[inst_b_width-1], issue_signals.rs2_v}; // sign‑extend       
          end
          multdiv_f3_divu, multdiv_f3_remu: begin
            op_a_ext <= {1'b0, issue_signals.rs1_v}; // zero‑extend
            op_b_ext <= {1'b0, issue_signals.rs2_v}; // zero‑extend
          end
          default: begin

           end
        endcase
      end
    end
  end

  DW_div_pipe #(
  inst_a_width+1,
  inst_b_width+1,   
  inst_tc_mode,  
  inst_rem_mode,
  inst_num_stages,   
  inst_stall_mode,   
  inst_rst_mode,   
  inst_op_iso_mode
  ) 
  U1 (
    .clk(clk),   
    .rst_n(~(rst||branch)),   
    .en(div_valid),
    .a(op_a_ext),   
    .b(op_b_ext),   
    .quotient(quotient_inst),
    .remainder(remainder_inst),   
    .divide_by_0(divide_by_0_inst) 
  );

  localparam integer S = inst_num_stages;

  logic                      valid_pipe  [S-1:0];
  logic [$clog2(ROB_DEPTH)-1:0] rob_pipe    [S-1:0];
  logic [2:0]                 div_select    [S-1:0];
  logic [31:0]                 pc_wdata_reg    [S-1:0];
  logic [5:0]                 rd_pipe     [S-1:0];
  rvfi_t                      rvfi_pipe   [S-1:0];

  always_ff @(posedge clk) begin
    if (rst || branch) begin
      for (integer i = 0; i < S; i++) begin
        valid_pipe[i] <= 1'b0;
        rob_pipe[i]   <= '0;
        div_select[i]   <= '0;
        pc_wdata_reg[i] <= '0;
        rd_pipe[i]    <= '0;
        rvfi_pipe[i]  <= '0;
      end
    end else begin
      valid_pipe[0] <= div_valid;
      rob_pipe[0]   <= rob_idx;
      div_select[0]   <= issue_signals.control_signals.multdivop;
      pc_wdata_reg[0] <= issue_signals.control_signals.pc + 4;
      rd_pipe[0]    <= issue_signals.rd_s_phy;
      rvfi_pipe[0]  <= issue_signals.rvfi_signals;

      for (integer i = 1; i < S; i++) begin
        valid_pipe[i] <= valid_pipe[i-1];
        rob_pipe[i]   <= rob_pipe[i-1];
        div_select[i]   <= div_select[i-1];
        pc_wdata_reg[i] <= pc_wdata_reg[i-1];
        rd_pipe[i]    <= rd_pipe[i-1];
        rvfi_pipe[i]  <= rvfi_pipe[i-1];
      end
    end
  end

  // assign stall    = 1'b0;
  assign ready    = ~rst;  // immediately ready once out of reset

  always_comb begin
    if(rst || branch) begin
      div_valid = '0;
    end
    else begin
      if (us_valid) begin
        div_valid  = '1;
      end
      else begin
        div_valid = '0;
      end
    end
    cdb.valid    = valid_pipe[S-1];
    cdb.rob_idx  = rob_pipe[S-1];  
    cdb.rd_paddr = rd_pipe[S-1];
    cdb.rvfi     = rvfi_pipe[S-1];
    cdb.rvfi.pc_wdata = pc_wdata_reg[S-1];
    cdb.pc_wdata = pc_wdata_reg[S-1];

    unique case (div_select[S-1])
      multdiv_f3_div: begin
        if(divide_by_0_inst) 
          cdb.rd_val = '1;
        else
          cdb.rd_val =   quotient_inst[inst_a_width-1 : 0];   
      end
      multdiv_f3_divu: begin
        if(divide_by_0_inst)
          cdb.rd_val = '1;
        else
          cdb.rd_val =   quotient_inst[inst_a_width-1 : 0];  
      end
      multdiv_f3_rem: begin
          cdb.rd_val = remainder_inst[inst_a_width-1 : 0]; 
      end
      multdiv_f3_remu: begin
          cdb.rd_val = remainder_inst[inst_a_width-1 : 0];  
      end
      default: begin
        cdb.rd_val = quotient_inst[inst_a_width-1 : 0];
      end
    endcase
    cdb.rvfi.rd_wdata = cdb.rd_val;
    cdb.branch_result = '0;
    cdb.reg_writeback = '1;
  end


endmodule