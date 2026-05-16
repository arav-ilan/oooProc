module rename
import rv32i_types::*;
(
    input   logic           clk,
    input   logic           rst,
    
    // Input instruction information
    input   control_signals_t   control_signals,
    input   drd_signals_t       drd_signals,

    output  renamed_registers_t renamed_regs,
    output  logic               free_alloc_valid,
    
    // For branch handling
    input   logic           branch_instr,    // Instruction is a branch
    input   logic           branch_mispredict, // Branch was mispredicted
    output  logic   [3:0]   branch_id, // Checkpoint ID for this branch
    input   logic   [3:0]   mispredict_id,

    input   logic            rrf_en,
    input rob_data_t         rrf_wdata,
    
    // For commit handling
    input   logic           commit_en,       // Instruction is committing
    input   logic   [5:0]   commit_old_rd,   // Old physical register to free
    
    // Interface with RRF (now external)
    input   logic   [5:0]   rrf_rollback_rat[31:0] // Rollback state from RRF
);

    // struct deassignment
    logic           instr_valid;     // Instruction is valid
    logic   [4:0]   rs1_addr;        // Source register 1 address
    logic   [4:0]   rs2_addr;        // Source register 2 address
    logic   [4:0]   rd_addr;         // Destination register address
    logic           use_rs1;         // Instruction uses rs1
    logic           use_rs2;         // Instruction uses rs2
    logic           use_rd;          // Instruction uses rd (writes to a register)
    
    // // Output renamed register information
    logic   [5:0]   renamed_rs1;     // Renamed source register 1
    logic   [5:0]   renamed_rs2;     // Renamed source register 2
    logic   [5:0]   renamed_rd;      // Renamed destination register
    logic   [5:0]   old_rd;          // Old mapping of rd (to be freed later)
    logic           rename_valid;    // Renaming was successful

    // Instantiate the Register Alias Table (RAT)
    logic [5:0] rat_phys_rs1, rat_phys_rs2, rat_phys_rd_old;
    
    rat rat (
        .clk(clk),
        .rst(rst),
        .ren_en(instr_valid && use_rd && rd_addr != 0),
        .arch_rd(rd_addr),
        .phys_rd_new(renamed_rd),
        .arch_rs1(rs1_addr),
        .arch_rs2(rs2_addr),
        .phys_rs1(rat_phys_rs1),
        .phys_rs2(rat_phys_rs2),
        .phys_rd_old(rat_phys_rd_old),
        .rollback(branch_mispredict),
        .rollback_rat(rrf_rollback_rat),
        .rrf_en(rrf_en),
        .rrf_wdata(rrf_wdata)
    );
    
    // Instantiate the Free List
    logic [5:0] free_alloc_reg;
    
    freelist freelist (
        .clk(clk),
        .rst(rst),
        .alloc_en(control_signals.valid && use_rd && rd_addr != 0),
        .alloc_reg(free_alloc_reg),
        .alloc_valid(free_alloc_valid),
        .free_en(commit_en && commit_old_rd != 0),
        .free_reg(commit_old_rd),
        .branch_id(branch_id),
        .branch_en(branch_instr),
        .mispredict_en(branch_mispredict),
        .mispredict_id(mispredict_id)
    );
    
    // Assign outputs
    assign renamed_rs1 = (rs1_addr == 5'd0) ? 6'd0 : (use_rs1 ? rat_phys_rs1 : 6'd0);
    assign renamed_rs2 = (rs2_addr == 5'd0) ? 6'd0 : (use_rs2 ? rat_phys_rs2 : 6'd0);
    assign renamed_rd = (rd_addr == 5'd0) ? 6'd0 : (use_rd ? free_alloc_reg : 6'd0);
    assign old_rd = (rd_addr == 5'd0) ? 6'd0 : (use_rd ? rat_phys_rd_old : 6'd0);
    assign rename_valid = !use_rd || (use_rd && free_alloc_valid && (rd_addr != 0)) || (control_signals.valid && use_rd && (rd_addr == 0));


    // var assignment
    assign instr_valid = control_signals.valid && rename_valid;
    assign rs1_addr = drd_signals.rs1_s;
    assign rs2_addr = drd_signals.rs2_s;
    assign rd_addr = drd_signals.rd_s;
    assign use_rs1 = control_signals.use_rs1;
    assign use_rs2 = control_signals.use_rs2;
    assign use_rd = control_signals.reg_writeback;
    
    assign renamed_regs.rs1_s = renamed_rs1;     // Renamed source register 1
    assign renamed_regs.rs2_s = renamed_rs2;     // Renamed source register 2
    assign renamed_regs.rd_s = renamed_rd;       // Renamed destination register
    assign renamed_regs.rd_s_old = old_rd;       // Old mapping of rd (to be freed later)
    assign renamed_regs.valid = rename_valid;    // Renaming was successful

endmodule : rename