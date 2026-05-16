module branch_fu
import rv32i_types::*;
#(
   parameter               ROB_DEPTH = 16
)
(
    input   issue_signals_t issue_signals,
    input   logic           us_valid,
    output  logic           ready,
    input logic             flush,
    input   logic   [$clog2(ROB_DEPTH)-1:0] rob_idx,
    output  cdb_signals_t   cdb
);

    control_signals_t control_signals;
    assign control_signals = issue_signals.control_signals;

    logic [31:0] a, b, final_result;
    logic signed [31:0] as, bs;
    logic unsigned [31:0] au, bu;
    logic        branch_taken;

    assign as = signed'(a);
    assign bs = signed'(b);
    assign au = unsigned'(a);
    assign bu = unsigned'(b);

    always_comb begin
        case (control_signals.cmp_in_mux_sel)
            BRANCH:  a = issue_signals.rs1_v;
            NO_BRANCH:   a = control_signals.pc;
            default:  a = 32'd0;
        endcase

        case (control_signals.cmp_in_mux_sel)
            BRANCH:  b = issue_signals.rs2_v;
            NO_BRANCH:  b = control_signals.imm;
            default:  b = 32'd0;
        endcase
    end

    always_comb begin
        case (control_signals.cmpop)
            branch_f3_beq : branch_taken = (au == bu);
            branch_f3_bne : branch_taken = (au != bu);
            branch_f3_blt : branch_taken = (as <  bs);
            branch_f3_bge : branch_taken = (as >= bs);
            branch_f3_bltu: branch_taken = (au <  bu);
            branch_f3_bgeu: branch_taken = (au >= bu);
            default       : branch_taken = 1'b0;
        endcase
    end

    always_comb begin
        case (control_signals.rd_v_mux_sel)
            COMPARATOR_OUT: final_result = {31'd0, branch_taken};
            BRANCH_OUT:     final_result = control_signals.pc + 4; // pc+4 for jal/jalr where pc would have been set in fetch after flush
            default:        final_result = 32'd0;
        endcase
    end

    always_comb begin
        ready = 1'b1;
        cdb.valid = (us_valid&(~flush));
        cdb.rob_idx = rob_idx;
        cdb.rd_paddr = issue_signals.rd_s_phy;
        cdb.rd_val = final_result;
        cdb.reg_writeback = control_signals.reg_writeback;
        cdb.rvfi = issue_signals.rvfi_signals;
        cdb.rvfi.rd_wdata = final_result;
        if(issue_signals.rvfi_signals.instr[6:0] == op_b_jalr) begin
            cdb.rvfi.pc_wdata = (issue_signals.rs1_v + control_signals.imm);
            cdb.pc_wdata = (issue_signals.rs1_v + control_signals.imm);  
            cdb.reg_writeback = '1;          
        end
        else if(issue_signals.rvfi_signals.instr[6:0] == op_b_jal) begin
            cdb.rvfi.pc_wdata = (control_signals.pc + control_signals.imm);
            cdb.pc_wdata = (control_signals.pc + control_signals.imm);      
            cdb.reg_writeback = '1;        
        end

        else begin //branch
            cdb.rvfi.pc_wdata = branch_taken ? (control_signals.pc + control_signals.imm) : (control_signals.pc + 4);
            cdb.pc_wdata = branch_taken ? (control_signals.pc + control_signals.imm) : (control_signals.pc + 4);    
            cdb.reg_writeback = '0;          
        end
        
        cdb.branch_result = ((issue_signals.rvfi_signals.instr[6:0] == op_b_jalr) || (issue_signals.rvfi_signals.instr[6:0] == op_b_jal)) ? 1'b1: branch_taken; //needs to go back with cdb
    end

endmodule
