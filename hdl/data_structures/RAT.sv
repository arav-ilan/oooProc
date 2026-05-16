module rat 
import rv32i_types::*;
(
    input   logic           clk,
    input   logic           rst,
    
    // When a new instruction is decoded, we need to rename its destination register
    input   logic           ren_en,          // Enable signal for renaming
    input   logic   [4:0]   arch_rd,         // Architectural destination register
    input   logic   [5:0]   phys_rd_new,     // New physical register (from free list)
    
    // For source register lookups
    input   logic   [4:0]   arch_rs1,        // Architectural source register 1
    input   logic   [4:0]   arch_rs2,        // Architectural source register 2
    
    // Outputs of the register mappings
    output  logic   [5:0]   phys_rs1,        // Physical register for rs1
    output  logic   [5:0]   phys_rs2,        // Physical register for rs2
    output  logic   [5:0]   phys_rd_old,     // Current physical register for rd (needed for freeing later)
    
    // For handling branch mispredictions and other speculative state
    input   logic           rollback,        // Signal to restore state from RRF
    input   logic   [5:0]   rollback_rat[31:0],  // RAT state to restore (from RRF)

    input   logic           rrf_en,
    input   rob_data_t      rrf_wdata
);

    // The RAT - 32 entries, each 7 bts (for 128 physical registers)
    logic [5:0] rat_table [31:0];
    logic [5:0] temp;
    logic [4:0]   commit_arch_rd;
    logic [5:0]   commit_phys_rd;
    
    // Read logic (combinational)
    assign phys_rs1 = (arch_rs1 == 5'd0) ? 6'd0 : rat_table[arch_rs1];
    assign phys_rs2 = (arch_rs2 == 5'd0) ? 6'd0 : rat_table[arch_rs2];
    assign phys_rd_old = (arch_rd == 5'd0) ? 6'd0 : rat_table[arch_rd];
    assign commit_arch_rd = rrf_wdata.rd_addr;
    assign commit_phys_rd = rrf_wdata.rd_paddr;
    
    // Write logic
    always_ff @(posedge clk) begin
        if (rst) begin
            // Initialize RAT - each architectural register maps to the same physical register initially
            for (integer unsigned i = 0; i < 32; i++) begin
                rat_table[i] <= 6'(i);  // Map arch reg i to phys reg i
            end
        end
        else if (rollback) begin
            // Restore state from RRF
            for (integer i = 0; i < 32; i++) begin
                if (rrf_en && ($unsigned(5'(i)) == commit_arch_rd) && (commit_arch_rd != 5'd0)) begin
                    rat_table[i] <= commit_phys_rd;
                end else begin
                    rat_table[i] <= rollback_rat[i];
                end
            end
        end
        else if (ren_en && (arch_rd != 5'd0)) begin
            // Update mapping for destination register (never remap x0)
            temp <= rat_table[arch_rd];
            rat_table[arch_rd] <= phys_rd_new;
        end
        else begin
            temp <= rat_table[arch_rd];
        end
    end

endmodule : rat
