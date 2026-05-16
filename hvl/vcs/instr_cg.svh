covergroup instr_cg with function sample(instr_t instr);
    // Coverpoint for opcodes - limited to ALU operations
    all_opcodes : coverpoint instr.i_type.opcode {
        // Only include ALU related opcodes
        ignore_bins non_alu_opcodes = {op_b_load, op_b_store, op_b_br, op_b_jal, op_b_jalr};
    }

    coverpoint instr.i_type.opcode {
        ignore_bins non_alu_opcodes = {op_b_load, op_b_store, op_b_br, op_b_jal, op_b_jalr};
    }

    coverpoint instr.r_type.opcode {
        ignore_bins non_alu_opcodes = {op_b_load, op_b_store, op_b_br, op_b_jal, op_b_jalr};
    }

    // Coverpoint for funct7 field
    all_funct7 : coverpoint funct7_t'(instr.r_type.funct7);

    // Coverpoint for funct3 field
    all_funct3 : coverpoint instr.r_type.funct3;

    // Coverpoints for register fields
    all_regs_rs1 : coverpoint instr.r_type.rs1;
    all_regs_rs2 : coverpoint instr.r_type.rs2;

    // Cross coverage for funct3 field
    funct3_cross : cross instr.i_type.opcode, instr.i_type.funct3 {
        // Ignore non-ALU opcodes
        ignore_bins LOAD_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_load);
        ignore_bins STORE_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_store);
        ignore_bins BR_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_br);
        ignore_bins JAL_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_jal);
        ignore_bins JALR_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_jalr);
        
        // LUI and AUIPC don't use funct3
        ignore_bins AUIPC_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_auipc);
        ignore_bins LUI_FUNCT3 = funct3_cross with (instr.i_type.opcode == op_b_lui);
    }

    // Coverpoint for funct7 values
    coverpoint instr.r_type.funct7 {
        bins range[] = {[0:$]};
        ignore_bins not_in_spec = {[2:31], [33:127]};
    }

    // Cross coverage for funct7 field
    funct7_cross : cross instr.r_type.opcode, instr.r_type.funct3, instr.r_type.funct7 {
        // Ignore non-ALU opcodes
        ignore_bins LOAD_INSTS = funct7_cross with (instr.r_type.opcode == op_b_load);
        ignore_bins STORE_INSTS = funct7_cross with (instr.r_type.opcode == op_b_store);
        ignore_bins BR_INSTS = funct7_cross with (instr.r_type.opcode == op_b_br);
        ignore_bins JAL_INSTS = funct7_cross with (instr.r_type.opcode == op_b_jal);
        ignore_bins JALR_INSTS = funct7_cross with (instr.r_type.opcode == op_b_jalr);
        
        // No opcodes except op_b_reg and op_b_imm use funct7
        ignore_bins OTHER_INSTS = funct7_cross with
        (!(instr.r_type.opcode inside {op_b_reg, op_b_imm}));

        // Constraint for immediate operations
        ignore_bins IMM_FUNCT7 = funct7_cross with 
            (instr.r_type.opcode == op_b_imm && !(instr.r_type.funct3 inside {arith_f3_sll, arith_f3_sr}));
            
        // Illegal funct7 combinations for immediate operations
        illegal_bins IMM_VIOLATION_FUNCT7 = funct7_cross with 
            (instr.r_type.opcode == op_b_imm && instr.r_type.funct3 inside {arith_f3_sll, arith_f3_sr} && 
            (!(instr.r_type.funct7 inside {base, variant}) || 
            (instr.r_type.funct3 == arith_f3_sll && instr.r_type.funct7 == variant)));
            
        // Illegal funct7 combinations for register operations
        illegal_bins REG_OPERATIONS = funct7_cross with 
            (instr.r_type.opcode == op_b_reg && 
            (!(instr.r_type.funct7 inside {base, variant, m_ext}) || 
            (instr.r_type.funct7 == variant && !(instr.r_type.funct3 inside {arith_f3_add, arith_f3_sr})) ||
            (instr.r_type.funct7 == m_ext && !(instr.r_type.funct3 inside {multdiv_f3_div, multdiv_f3_mul, multdiv_f3_mulhsu,
                                multdiv_f3_rem, multdiv_f3_divu, multdiv_f3_mulh,
                                multdiv_f3_mulhu, multdiv_f3_remu}))
            ));
    }


endgroup : instr_cg