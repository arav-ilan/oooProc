module issue
import rv32i_types::*;
#(
   parameter                  ROB_DEPTH    = 16
)
(
    input    logic                                      clk,
    input    logic                                      rst,

    // input and outputs from RS
    input   dispatch_signals_t                          dispatch_signals,
    input   logic             [$clog2(ROB_DEPTH)-1:0]   rob_idx_in,
    
    input   logic                                       us_valid,               // rs has valid input
    output  logic                                       ready,                   // lets reservation station know that the current instruction it is taking in has been issued

    output  logic                                       valid,
    input   logic                                       ds_ready,
    output  issue_signals_t                             issue_signals,
    output  logic             [$clog2(ROB_DEPTH)-1:0]   rob_idx_out,  
    // inputs outputs to prf
    input   logic   [31:0]  prf_rd_data1,    // Data read from port 1
    input   logic   [31:0]  prf_rd_data2,    // Data read from port 2
    output  logic   [5:0]   prf_rd_addr1,    // Physical register to read from (port 1)
    output  logic   [5:0]   prf_rd_addr2    // Physical register to read from (port 2)
);

    dispatch_signals_t                          dispatch_signals_reg;
    logic             [$clog2(ROB_DEPTH)-1:0]   rob_idx_in_reg;
    logic                                       incoming;

    always_ff @(posedge clk) begin
        if(rst) begin
            dispatch_signals_reg <= '0;
            rob_idx_in_reg <= '0;
            valid <= '0;
        end else begin
            valid <= us_valid;
            if(incoming) begin
                dispatch_signals_reg <= dispatch_signals;
                rob_idx_in_reg <= rob_idx_in;
            end
        end
    end

    always_comb begin
        issue_signals = '0;

        prf_rd_addr1 = dispatch_signals_reg.renamed_regs.rs1_s;
        prf_rd_addr2 = dispatch_signals_reg.renamed_regs.rs2_s;

        issue_signals.control_signals   = dispatch_signals_reg.control_signals;
        issue_signals.rvfi_signals      = dispatch_signals_reg.rvfi_signals;
        issue_signals.rs1_v             = prf_rd_data1;
        issue_signals.rs2_v             = prf_rd_data2;
        issue_signals.rd_s_phy          = dispatch_signals_reg.renamed_regs.rd_s;

        issue_signals.rvfi_signals.rs1_rdata = prf_rd_data1;
        issue_signals.rvfi_signals.rs2_rdata = prf_rd_data2;

        rob_idx_out = rob_idx_in_reg;
    end

    assign ready = ds_ready;
    assign incoming = us_valid & ready;

endmodule : issue