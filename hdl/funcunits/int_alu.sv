module int_alu_fu
import rv32i_types::*;
#(
   parameter               ROB_DEPTH = 16
)
(
    
    // Input/output from reservation station
    input   issue_signals_t issue_signals,

    input   logic           us_valid,
    input logic             flush,
    output  logic           ready,

    input   logic   [$clog2(ROB_DEPTH)-1:0] rob_idx,
    
    // Input/output to Common Data Bus (CDB)
    output  cdb_signals_t   cdb
);

    // read issue_signals
    control_signals_t control_signals;
    assign control_signals = issue_signals.control_signals;

    // Internal signals
    logic   [31:0]  a;          // First ALU operand
    logic   [31:0]  b;          // Second ALU operand
    logic   [31:0]  aluout;     // ALU computation result
    logic           alu_slt;      // Comparison result (for SLT/SLTU instructions)

    // Signed and unsigned versions for comparisons
    logic signed   [31:0] as;
    logic signed   [31:0] bs;
    logic unsigned [31:0] au;
    logic unsigned [31:0] bu;

    assign as = signed'(a);
    assign bs = signed'(b);
    assign au = unsigned'(a);
    assign bu = unsigned'(b);

    // ALU operation
    always_comb begin
        unique case (control_signals.aluop)
            alu_op_add: aluout = au + bu;
            alu_op_sll: aluout = au << bu[4:0];
            alu_op_sra: aluout = unsigned'(as >>> bu[4:0]);
            alu_op_sub: aluout = au - bu;
            alu_op_xor: aluout = au ^ bu;
            alu_op_srl: aluout = au >> bu[4:0];
            alu_op_or : aluout = au | bu;
            alu_op_and: aluout = au & bu;
            default   : aluout = 'x;
        endcase
    end

    // Comparison operation (for SLT/SLTU instructions)
    //
    // CHANGE THIS TO arith_funct3_slt and arith_funct3_sltu IF YOU DO NOT FOLLOW ALYSSA's DECODE
    //
    always_comb begin
        unique case (control_signals.cmpop)
            branch_f3_blt : alu_slt = (as < bs);   // SLT
            branch_f3_bltu: alu_slt = (au < bu);   // SLTU
            default       : alu_slt = 1'bx;
        endcase
    end

    // Input operand selection
    always_comb begin
        // ALU input 1 selection
        unique case (control_signals.alu1_mux_sel)
            RS1_OUT:    a = issue_signals.rs1_v;
            PC_OUT:     a = control_signals.pc;
            ZERO_OUT:   a = '0;
            default:    a = 'x;
        endcase

        // ALU input 2 selection
        unique case (control_signals.alu2_mux_sel)
            RS2_OUT:    b = issue_signals.rs2_v;
            IMM_OUT:    b = control_signals.imm;
            SHAMT_OUT:  b = {27'b0, control_signals.shamt};
            default:    b = 'x;
        endcase
    end

    // Result selection
    logic [31:0] final_result;
    always_comb begin
        unique case (control_signals.rd_v_mux_sel)
            ALU_OUT:        final_result = aluout;
            COMPARATOR_OUT: final_result = {31'd0, alu_slt};
            BRANCH_OUT:     final_result = control_signals.pc + 4; // For AUIPC/JAL
            default:        final_result = '0;
        endcase
    end

    // Output signal assignments
    always_comb begin
        ready = '1;
        cdb.valid = (us_valid&(~flush));
        cdb.rob_idx = rob_idx;
        cdb.reg_writeback = control_signals.reg_writeback;
        cdb.rd_paddr = issue_signals.rd_s_phy;
        cdb.rd_val = final_result;
        cdb.rvfi = issue_signals.rvfi_signals;
        cdb.rvfi.rd_wdata = final_result;
        cdb.rvfi.pc_wdata = control_signals.pc + 4;
        cdb.branch_result = '0;
        cdb.pc_wdata = control_signals.pc + 4;
    end


endmodule
