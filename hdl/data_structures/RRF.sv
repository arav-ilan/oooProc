module rrf
import rv32i_types::*;
(
    input   logic           clk,
    input   logic           rst,
    
    // When an instruction commits, we update the RRF
    input   logic           commit_en,
    input rob_data_t         rrf_wdata,
    // For rollback
    output  logic   [5:0]   rollback_rat[31:0],  // RAT state to restore

    output logic [5:0]      commit_old_phys_rd,
    output logic            freelist_enqueue
);

    // The RRF - 32 entries, each 7 bts (for 128 physical registers)
    logic [5:0] rrf_table [31:0];
    logic [4:0]   commit_arch_rd;
    logic [5:0]   commit_phys_rd;
    
    // Provide rollback state
    assign rollback_rat = rrf_table;
    assign commit_arch_rd = rrf_wdata.rd_addr;
    assign commit_phys_rd = rrf_wdata.rd_paddr;
    
    // Update logic
    always_ff @(posedge clk) begin
        if (rst) begin
            freelist_enqueue          <= 1'b0;
            commit_old_phys_rd        <= 'x;
            // Initialize RRF - each architectural register maps to the same physical register
            for (integer i = 0; i < 32; i++) begin
                rrf_table[i] <= $unsigned(6'(i));  // Map arch reg i to phys reg i
            end
        end
        else if (commit_en && (commit_arch_rd != 5'd0)) begin
            // Update mapping for committed destination register (never update x0)
            freelist_enqueue          <= 1'b1;
            commit_old_phys_rd        <= rrf_table[commit_arch_rd];
            rrf_table[commit_arch_rd] <= commit_phys_rd;
        end else begin
            freelist_enqueue          <= 1'b0;
            commit_old_phys_rd        <= 'x;
        end
    end

endmodule : rrf
