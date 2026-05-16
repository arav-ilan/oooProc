module rrf_tb;

    timeunit 1ps;
    timeprecision 1ps;

    int clock_half_period_ps;
    initial begin
        $value$plusargs("CLOCK_PERIOD_PS_ECE411=%d", clock_half_period_ps);
        clock_half_period_ps = clock_half_period_ps / 2;
    end

    bit clk;
    always #(clock_half_period_ps) clk = ~clk;
    bit rst;

    initial begin
        $fsdbDumpfile("dump.fsdb");
        if ($test$plusargs("NO_DUMP_ALL_ECE411")) begin
            $fsdbDumpvars(0, dut, "+all");
            $fsdbDumpoff();
        end else begin
            $fsdbDumpvars(0, "+all");
        end
        rst = 1'b1;
        repeat (2) @(posedge clk);
        rst <= 1'b0;
    end
    
    // RRF interface signals
    logic        commit_en;       // Enable signal for committing
    logic [4:0]  commit_arch_rd;  // Architectural register that was written
    logic [6:0]  commit_phys_rd;  // Physical register that holds the value
    
    logic [6:0]  rollback_rat[31:0]; // RAT state to restore
    
    // Instantiate the RRF
    rrf dut (
        .clk(clk),
        .rst(rst),
        .commit_en(commit_en),
        .commit_arch_rd(commit_arch_rd),
        .commit_phys_rd(commit_phys_rd),
        .rollback_rat(rollback_rat)
    );
    
    // Reset task
    task reset;
        begin
            clk = 1'b0;
            rst = 1'b1;
            commit_en = 1'b0;
            commit_arch_rd = '0;
            commit_phys_rd = '0;
            
            repeat (2) @(posedge clk);
            rst = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Task to commit a register
    task commit_register(input logic [4:0] arch_reg, input logic [6:0] phys_reg);
        begin
            commit_en = 1'b1;
            commit_arch_rd = arch_reg;
            commit_phys_rd = phys_reg;
            @(posedge clk);
            commit_en = 1'b0;
            commit_arch_rd = 5'bx;
            commit_phys_rd = 7'bx;
            @(posedge clk);
        end
    endtask
    
    // Task to verify rollback state
    task verify_rollback_state(input logic [4:0] arch_reg, input logic [6:0] expected_phys_reg);
        begin
            a1: assert(rollback_rat[arch_reg] == expected_phys_reg) else
                $error("Rollback state wrong for arch_reg %0d. Expected phys_reg %0d, got %0d", 
                        arch_reg, expected_phys_reg, rollback_rat[arch_reg]);
        end
    endtask
    
    // Test scenario
    initial begin
        // Initial reset
        reset();
        
        // Verify initial state - after reset, each architectural register maps to same physical register
        for (int i = 0; i < 32; i++) begin
            verify_rollback_state(i[4:0], 7'(i));
        end
        $display("Initial RRF state verified.");
        
        // Test 1: Basic commit
        // Commit r1 -> p32
        commit_register(5'd1, 7'd32);
        verify_rollback_state(5'd1, 7'd32);
        verify_rollback_state(5'd0, 7'd0); // r0 should still be p0
        $display("Basic commit test passed.");
        
        // Test 2: Multiple commits
        commit_register(5'd2, 7'd33);
        commit_register(5'd3, 7'd34);
        commit_register(5'd4, 7'd35);
        
        verify_rollback_state(5'd1, 7'd32);
        verify_rollback_state(5'd2, 7'd33);
        verify_rollback_state(5'd3, 7'd34);
        verify_rollback_state(5'd4, 7'd35);
        $display("Multiple commits test passed.");
        
        // Test 3: Overwrite commits
        commit_register(5'd1, 7'd40);
        verify_rollback_state(5'd1, 7'd40);
        $display("Overwrite commit test passed.");
        
        // Test 4: r0 special handling
        commit_register(5'd0, 7'd99);
        verify_rollback_state(5'd0, 7'd0); // r0 should still be p0 since commit should have no effect
        $display("r0 special handling test passed.");
        
        // Test 5: Commit with commit_en=0 should have no effect
        commit_en = 1'b0;
        commit_arch_rd = 5'd10;
        commit_phys_rd = 7'd50;
        @(posedge clk);
        verify_rollback_state(5'd10, 7'd10); // Should still have initial mapping
        $display("Disabled commit test passed.");
        
        // Test 6: Rapid commits to same register
        commit_register(5'd15, 7'd60);
        commit_register(5'd15, 7'd61);
        commit_register(5'd15, 7'd62);
        verify_rollback_state(5'd15, 7'd62); // Should have the latest mapping
        $display("Rapid commits test passed.");
        
        // Test 7: Verify all other registers are unchanged
        for (int i = 5; i < 15; i++) begin
            verify_rollback_state(i[4:0], i[7:0]);
        end
        for (int i = 16; i < 32; i++) begin
            verify_rollback_state(i[4:0], i[7:0]);
        end
        $display("Unchanged registers test passed.");
        
        $display("All RRF tests completed successfully!");
        $finish;
    end
    
endmodule
