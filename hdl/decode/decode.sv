module decode
import rv32i_types::*;
(
    input   logic           ds_ready,
    input   logic           us_valid,
    input   logic           rob_full,

    output  logic           ready,
    output  logic           valid,
    // input   branching_t     branching,

    input   fetch_signals_t    fetch_signals,   // isntruction queue outputs fetch_signals
    output  decode_signals_t   decode_signals
);

    // these are all assigned at the bottom
    logic   [2:0]   funct3;
    logic   [6:0]   funct7;
    logic   [6:0]   opcode;
    logic   [31:0]  i_imm;
    logic   [31:0]  s_imm;
    logic   [31:0]  b_imm;
    logic   [31:0]  u_imm;
    logic   [31:0]  j_imm;
    logic   [4:0]   rs1_s;
    logic   [4:0]   rs2_s;
    logic   [4:0]   rd_s;
    logic   [4:0]   shamt;

    drd_signals_t       drd_signals;
    control_signals_t   control_signals;
    rvfi_t              rvfi_signals;

    // set handshaking signals
    assign ready = ds_ready & ~rob_full;
    assign valid = us_valid;

    // set drd and control signals
    always_comb begin
        control_signals = '0;
        drd_signals     = '0;

        control_signals.valid = ready & valid;
        control_signals.pc = fetch_signals.pc;

        unique case (opcode)
            op_b_lui  : begin
                // Load the zero-extended imm into rd
                control_signals.alu1_mux_sel    = ZERO_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = ALU_OUT;
                control_signals.imm             = u_imm;
                control_signals.reg_writeback   = '1;

                drd_signals.rd_s                = rd_s;
            end

            op_b_auipc: begin
                // Add an immediate to the current PC, store into rd
                control_signals.alu1_mux_sel    = PC_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = ALU_OUT;
                control_signals.imm             = u_imm;
                control_signals.reg_writeback   = '1;

                drd_signals.rd_s                = rd_s;
            end

            op_b_jal  : begin
                // Jump to a PC-relative offset and store the return address in rd
                control_signals.alu1_mux_sel    = PC_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = BRANCH_OUT;
                control_signals.imm             = j_imm;
                control_signals.reg_writeback   = '1;
                control_signals.jump            = '1;
                drd_signals.instruction_type    = BRU;
                drd_signals.rd_s                = rd_s;
            end

            op_b_jalr : begin
                // Jump to an address formed by adding rs1 to a signed offset then
                // clearing the least significant b**, and store the return address in rd
                control_signals.alu1_mux_sel    = RS1_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = BRANCH_OUT;
                control_signals.imm             = i_imm;
                control_signals.reg_writeback   = '1;
                control_signals.jump            = '1;
                control_signals.jalr            = '1;
                drd_signals.instruction_type    = BRU;
                drd_signals.rd_s                = rd_s;

                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;
            end

            op_b_br : begin
                control_signals.alu1_mux_sel    = PC_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = ALU_OUT;
                control_signals.cmp_in_mux_sel  = BRANCH;
                control_signals.imm             = b_imm;
                control_signals.cmpop           = funct3;
                control_signals.branch          = '1;
                drd_signals.instruction_type    = BRU;
                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;

                control_signals.use_rs2 = '1;
                drd_signals.rs2_s = rs2_s;
            end

            op_b_load : begin
                control_signals.alu1_mux_sel    = RS1_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = ALU_OUT;
                control_signals.imm             = i_imm;
                control_signals.load_op         = funct3;
                control_signals.mem_read        = '1;
                control_signals.reg_writeback   = '1;

                drd_signals.rd_s                = rd_s;

                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;

                // memory writeback mask
                // for load_f3_lb, load_f3_lbu, load_f3_lh, load_f3_lhu,<< mem_addr[1:0]
                // is applied in execute
                unique case (funct3)
                    load_f3_lb, load_f3_lbu: control_signals.mem_rmask  = 4'b0001;
                    load_f3_lh, load_f3_lhu: control_signals.mem_rmask  = 4'b0011;
                    load_f3_lw             : control_signals.mem_rmask  = 4'b1111;
                    default                : control_signals.mem_rmask  = '0;
                endcase
                drd_signals.instruction_type = LOAD;
            end

            op_b_store: begin
                control_signals.alu1_mux_sel    = RS1_OUT;
                control_signals.alu2_mux_sel    = IMM_OUT;
                control_signals.rd_v_mux_sel    = ALU_OUT;
                control_signals.imm             = s_imm;
                control_signals.mem_write       = '1;

                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;
                control_signals.use_rs2 = '1;
                drd_signals.rs2_s = rs2_s;

                // memory read mask
                // for store_f3_sb, store_f3_sh << mem_addr[1:0]
                // is applied in execute
                unique case (funct3)
                    store_f3_sb: control_signals.mem_wmask  = 4'b0001;
                    store_f3_sh: control_signals.mem_wmask  = 4'b0011;
                    store_f3_sw: control_signals.mem_wmask  = 4'b1111;
                    default    : control_signals.mem_wmask  = '0;
                endcase
                drd_signals.instruction_type = STORE;
            end

            op_b_imm  : begin
                control_signals.alu1_mux_sel    = RS1_OUT;
                control_signals.imm             = i_imm;    // only used for SRLI and SRAI
                control_signals.reg_writeback   = '1;

                drd_signals.rd_s                = rd_s;

                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;


                // set aluop
                unique case (funct3)
                    arith_f3_sr: begin
                        control_signals.shamt = shamt;
                        control_signals.alu2_mux_sel = SHAMT_OUT;
                        if (funct7[5]) begin
                            control_signals.aluop = alu_op_sra;
                        end else begin
                            control_signals.aluop = alu_op_srl;
                        end
                    end
                    arith_f3_sll: begin
                        control_signals.aluop = funct3;
                        control_signals.shamt = shamt;
                        control_signals.alu2_mux_sel = SHAMT_OUT;
                    end
                    default: begin
                        control_signals.aluop = funct3;
                        control_signals.alu2_mux_sel = IMM_OUT;
                    end
                endcase

                // set cmpop
                if (funct3  == arith_f3_slt) begin
                    control_signals.cmpop = branch_f3_blt;
                    control_signals.rd_v_mux_sel = COMPARATOR_OUT;
                end else if (funct3 == arith_f3_sltu) begin
                    control_signals.cmpop = branch_f3_bltu;
                    control_signals.rd_v_mux_sel = COMPARATOR_OUT;
                end else begin
                    control_signals.rd_v_mux_sel = ALU_OUT;
                end
            end

            op_b_reg  : begin
                control_signals.alu1_mux_sel    = RS1_OUT;
                control_signals.alu2_mux_sel    = RS2_OUT;
                control_signals.reg_writeback   = '1;

                drd_signals.rd_s                = rd_s;

                control_signals.use_rs1 = '1;
                drd_signals.rs1_s = rs1_s;

                control_signals.use_rs2 = '1;
                drd_signals.rs2_s = rs2_s;

                // set multdivop
                if (funct7[0]) begin // multdiv
                    control_signals.multdivop = funct3; 
                end
                // set aluop
                else begin
                    unique case (funct3)
                        arith_f3_add: begin
                            if (funct7[5]) begin
                                control_signals.aluop = alu_op_sub;
                            end else begin
                                control_signals.aluop = alu_op_add;
                            end
                        end
                        arith_f3_sr: begin
                            if (funct7[5]) begin
                                control_signals.aluop = alu_op_sra;
                            end else begin
                                control_signals.aluop = alu_op_srl;
                            end
                        end
                        default: control_signals.aluop = funct3;
                    endcase                        
                end

                // set cmpop
                if (funct3 == arith_f3_slt && funct7[0] == 0) begin
                    control_signals.cmpop = branch_f3_blt;
                    control_signals.rd_v_mux_sel = COMPARATOR_OUT;
                end else if (funct3 == arith_f3_sltu && funct7[0] == 0) begin
                    control_signals.cmpop = branch_f3_bltu;
                    control_signals.rd_v_mux_sel = COMPARATOR_OUT;
                end else begin
                    control_signals.rd_v_mux_sel = ALU_OUT;
                end

                // set instr type
                if (funct7[0]) begin  // a mult/div instruction
                    if (funct3 == multdiv_f3_div || funct3 == multdiv_f3_divu || funct3 == multdiv_f3_rem || funct3 == multdiv_f3_remu)
                        drd_signals.instruction_type = DIVIDER;
                    else
                        drd_signals.instruction_type = MULTIPLIER;
                end
            end

            default   : ;

        endcase

    end

    // set rvfi signals
    always_comb begin
        rvfi_signals = '0;
        rvfi_signals.instr = fetch_signals.instr;
        rvfi_signals.rs1_addr = rs1_s;
        rvfi_signals.rs2_addr = rs2_s;
        rvfi_signals.rd_addr = rd_s;
        rvfi_signals.pc_rdata = fetch_signals.pc;
    end

    assign funct3 = fetch_signals.instr[14:12];
    assign funct7 = fetch_signals.instr[31:25];
    assign opcode = fetch_signals.instr[6:0];
    assign i_imm  = {{21{fetch_signals.instr[31]}}, fetch_signals.instr[30:20]};
    assign s_imm  = {{21{fetch_signals.instr[31]}}, fetch_signals.instr[30:25], fetch_signals.instr[11:7]};
    assign b_imm  = {{20{fetch_signals.instr[31]}}, fetch_signals.instr[7], fetch_signals.instr[30:25], fetch_signals.instr[11:8], 1'b0};
    assign u_imm  = {fetch_signals.instr[31:12], 12'h000};
    assign j_imm  = {{12{fetch_signals.instr[31]}}, fetch_signals.instr[19:12], fetch_signals.instr[20], fetch_signals.instr[30:21], 1'b0};
    assign rs1_s  = ((opcode == op_b_lui) || (opcode == op_b_auipc) || (opcode == op_b_jal)) ? '0 : fetch_signals.instr[19:15];
    assign rs2_s  = ((opcode == op_b_br) || (opcode == op_b_store) || (opcode == op_b_reg)) ? fetch_signals.instr[24:20] : '0;
    assign rd_s   = ((opcode == op_b_br) || (opcode == op_b_store)) ? '0 : fetch_signals.instr[11:7];
    assign shamt  = fetch_signals.instr[24:20];

    assign decode_signals.drd_signals = drd_signals;
    assign decode_signals.control_signals = control_signals;
    assign decode_signals.rvfi_signals = rvfi_signals;


endmodule : decode