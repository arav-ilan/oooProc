// This class generates random valid RISC-V instructions to test your
// RISC-V cores.

class RandInst;
    // You will increment this number as you generate more random instruction
    // types. Once finished, NUM_TYPES should be 9, for each opcode type in
    // rv32i_opcode.
    localparam NUM_TYPES = 4;

    // Note that the 'instr_t' type is from ../pkg/types.sv, there are TODOs
    // you must complete there to fully define 'instr_t'.
    rand instr_t instr;
    rand bit [NUM_TYPES-1:0] instr_type;
    rand logic [2:0] randfunct3;
    rand funct7_t randfunct7;

    // Make sure we have an even distribution of instruction types.
    constraint solve_order_c { solve instr_type before instr; }

    // Hint/TODO: you will need another solve_order constraint for funct3
    // to get 100% coverage with 500 calls to .randomize().
    constraint solve_order_funct3_c { 
        solve randfunct3 before randfunct7;
        solve randfunct3 before instr;
        solve randfunct7 before instr; }
    // Pick one of the instruction types.
    constraint instr_type_c {
        $countones(instr_type) == 1; // Ensures one-hot.
    }

    constraint assign_funct37 {
    if (instr_type[0])
      instr.r_type.funct3 == randfunct3;
    else if (instr_type[1]) {
      instr.r_type.funct3 == randfunct3;
      instr.r_type.funct7 == randfunct7;
    } else if (instr_type[2]) {
        instr.r_type.funct3 == randfunct3;
        instr.r_type.funct7 == 7'h01;
    }
    }

    // Constraints for actually generating instructions, given the type.
    // Again, see the instruction set listings to see the valid set of
    // instructions, and constrain to meet it. Refer to ../pkg/types.sv
    // to see the typedef enums.

    constraint instr_c {
        // Reg-imm instructions
        instr_type[0] -> {
            instr.i_type.opcode == op_b_imm;

            // Implies syntax: if funct3 is arith_f3_sr, then funct7 must be
            // one of two possibilities.
            randfunct3 == arith_f3_sr -> {
                // Use r_type here to be able to constrain funct7.
                instr.r_type.funct7 inside {base, variant};
            }

            // This if syntax is equivalent to the implies syntax above
            // but also supports an else { ... } clause.
            if (randfunct3 == arith_f3_sll) {
                instr.r_type.funct7 == base;
            }
        }

        // Reg-reg instructions
        // TODO: check
        instr_type[1] -> {
            instr.r_type.opcode == op_b_reg;

            randfunct7 == variant -> {
                randfunct3 inside {arith_f3_add, arith_f3_sr};
            }
        }

        // add upper imm PC (using j_type structure)
        // instr_type[4] -> {
        //     instr.j_type.opcode == op_b_auipc;
        // }

        instr_type[3] -> {
            instr.j_type.opcode == op_b_lui;
        }

        instr_type[2] -> {
            instr.r_type.opcode == op_b_reg;
            instr.r_type.funct7 == 7'h01;

            randfunct3 inside {multdiv_f3_div, multdiv_f3_mul, multdiv_f3_mulhsu,
                                multdiv_f3_rem, multdiv_f3_divu, multdiv_f3_mulh,
                                multdiv_f3_mulhu, multdiv_f3_remu};
        }

        // Load and Store instructions
    instr_type[5] -> {
        // Load instructions (lb, lh, lw, lbu, lhu)
        instr.i_type.opcode == op_b_load;
        
        // Define the load instructions
        randfunct3 inside {arith_f3_lb, arith_f3_lh, arith_f3_lw, arith_f3_lbu, arith_f3_lhu} -> {
            // For load instructions, funct7 should be zero (no extension)
            instr.r_type.funct7 == 7'b0000000;

            // Example: lb
            if (randfunct3 == arith_f3_lb) {
                // Define any specific constraints related to lb (e.g., data width)
            }

            // Example: lbu
            if (randfunct3 == arith_f3_lbu) {
                // Define constraints for unsigned load byte (lbu)
            }
        }
    }

    instr_type[6] -> {
        // Store instructions (sb, sh, sw)
        instr.i_type.opcode == op_b_store;

        // Define the store instructions
        randfunct3 inside {arith_f3_sb, arith_f3_sh, arith_f3_sw} -> {
            // For store instructions, funct7 should be zero (no extension)
            instr.r_type.funct7 == 7'b0000000;

            // Example: sb (store byte)
            if (randfunct3 == arith_f3_sb) {
                // Define any specific constraints related to sb (e.g., address alignment)
            }

            // Example: sh (store half-word)
            if (randfunct3 == arith_f3_sh) {
                // Define constraints for half-word store
            }

            // Example: sw (store word)
            if (randfunct3 == arith_f3_sw) {
                // Define constraints for word store
            }
        }
    }

    // add upper imm PC
    instr_type[4] -> {
        instr.j_type.opcode == op_b_auipc;
    }

    instr_type[3] -> {
        instr.j_type.opcode == op_b_lui;
    }

    instr_type[2] -> {
        instr.r_type.opcode == op_b_reg;
        instr.r_type.funct7 == 7'h01;

        randfunct3 inside {multdiv_f3_div, multdiv_f3_mulhsu,
                            multdiv_f3_rem, multdiv_f3_divu, multdiv_f3_mulh,
                            multdiv_f3_mulhu, multdiv_f3_remu};
    }

        // TODO: Do all 9 types!
    }

    `include "instr_cg.svh"

    // Constructor, make sure we construct the covergroup.
    function new();
        instr_cg = new();
    endfunction : new

    // Whenever randomize() is called, sample the covergroup. This assumes
    // that every generated random instruction are send it into the CPU.
    function void post_randomize();
        instr_cg.sample(this.instr);
    endfunction : post_randomize

    // A nice part of writing constraints is that we get constraint checking
    // for free -- this function will check if a bitvector is a valid RISC-V
    // instruction (assuming you have written all the relevant constraints).
    function bit verify_valid_instr(instr_t inp);
        bit valid = 1'b0;
        this.instr = inp;
        for (int i = 0; i < NUM_TYPES; ++i) begin
            this.instr_type = NUM_TYPES'(1 << i);
            if (this.randomize(null)) begin
                valid = 1'b1;
                break;
            end
        end
        return valid;
    endfunction : verify_valid_instr

endclass : RandInst