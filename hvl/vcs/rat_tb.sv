module rat_tb;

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
    
    // RAT interface signals
    logic        ren_en;         // Enable signal for renaming
    logic [4:0]  arch_rd;        // Architectural destination register
    logic [6:0]  phys_rd_new;    // New physical register (from free list)
    
    logic [4:0]  arch_rs1;       // Architectural source register 1
    logic [4:0]  arch_rs2;       // Architectural source register 2
    
    logic [6:0]  phys_rs1;       // Physical register for rs1
    logic [6:0]  phys_rs2;       // Physical register for rs2
    logic [6:0]  phys_rd_old;    // Current physical register for rd
    
    logic        rollback;       // Signal to restore state from RRF
    logic [6:0]  rollback_rat[31:0]; // RAT state to restore from RRF
    
    // Instantiate the RAT
    rat dut (
        .clk(clk),
        .rst(rst),
        .ren_en(ren_en),
        .arch_rd(arch_rd),
        .phys_rd_new(phys_rd_new),
        .arch_rs1(arch_rs1),
        .arch_rs2(arch_rs2),
        .phys_rs1(phys_rs1),
        .phys_rs2(phys_rs2),
        .phys_rd_old(phys_rd_old),
        .rollback(rollback),
        .rollback_rat(rollback_rat)
    );
    
    // Reset task
    task reset;
        begin
            clk = '0;
            rst = 1'b1;
            ren_en = 1'b0;
            arch_rd = '0;
            phys_rd_new = '0;
            arch_rs1 = '0;
            arch_rs2 = '0;
            rollback = '0;
            
            for (int i = 0; i < 32; i++) begin
                rollback_rat[i] = 7'(i);
            end
            
            repeat (2) @(posedge clk);
            rst = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Task to rename a register
    task rename_register(input logic [4:0] dest_reg, input logic [6:0] new_phys_reg);
        begin
            ren_en = 1'b1;
            arch_rd = dest_reg;
            phys_rd_new = new_phys_reg;
            @(posedge clk);
            ren_en = 1'b0;
            phys_rd_new = 7'bx;
            @(posedge clk);
        end
    endtask
    
    // Task to read mappings
    task read_mappings(input logic [4:0] rs1, input logic [4:0] rs2);
        begin
            arch_rs1 = rs1;
            arch_rs2 = rs2;
        end
    endtask
    
    // Task to perform rollback
    task perform_rollback;
        begin
            rollback = 1'b1;
            @(posedge clk);
            rollback = 1'b0;
        end
    endtask
    
    // Test scenario
    initial begin
        // Initial reset
        reset();
        
        // Verify initial state - after reset, each architectural register maps to same physical register
        for (int i = 0; i < 32; i++) begin
            read_mappings(i[4:0], 5'd0);
            @(posedge clk);
            a1: assert(phys_rs1 == 7'(i)) else $error("Initial mapping for register %0d is wrong. Expected %0d, got %0d", i, i, phys_rs1);
        end
        $display("Initial RAT state verified.");
        
        // Test 1: Basic renaming
        // Rename r1 -> p32
        rename_register(5'd1, 7'd32);
        read_mappings(5'd1, 5'd2);
        @(posedge clk);
        a2: assert (phys_rs1 == 7'd32) else $error("Rename failed. r1 should map to p32, but got %0d", phys_rs1);
        a3: assert (phys_rs2 == 7'd2) else $error("Reading r2 failed. Should map to p2, but got %0d", phys_rs2);
        $display("Basic renaming test passed.");
        
        // Test 2: Rename multiple registers
        rename_register(5'd2, 7'd33);
        rename_register(5'd3, 7'd34);
        rename_register(5'd4, 7'd35);
        
        read_mappings(5'd1, 5'd2);
        @(posedge clk);
        a4: assert(phys_rs1 == 7'd32) else $error("r1 mapping changed unexpectedly");
        a5: assert(phys_rs2 == 7'd33) else $error("r2 mapping failed");
        
        read_mappings(5'd3, 5'd4);
        @(posedge clk);
        a6: assert(phys_rs1 == 7'd34) else $error("r3 mapping failed");
        a7: assert(phys_rs2 == 7'd35) else $error("r4 mapping failed");
        $display("Multiple register renaming test passed.");
        
        // Test 3: Register r0 special handling (always maps to p0)
        rename_register(5'd0, 7'd99);
        read_mappings(5'd0, 5'd1);
        @(posedge clk);
        a8 :assert(phys_rs1 == 7'd0) else $error("r0 was renamed! Should always be p0, got %0d", phys_rs1);
        $display("r0 special handling test passed.");
        
        // Test 4: Get old mapping before renaming
        read_mappings(5'd1, 5'd0);
        arch_rd = 5'd1;
        @(posedge clk);
        a9 :assert(phys_rd_old == 7'd32) else $error("Failed to get old mapping for r1. Expected p32, got %0d", phys_rd_old);
        
        rename_register(5'd1, 7'd40);
        read_mappings(5'd1, 5'd0);
        @(posedge clk);
        a10 :assert(phys_rs1 == 7'd40) else $error("Failed to update r1 mapping to p40");
        $display("Old mapping retrieval test passed.");
        
        // Test 5: Rollback test - prepare a rollback state
        for (int i = 0; i < 32; i++) begin
            rollback_rat[i] = (i == 0) ? 7'd0 : 7'd64 + 7'(i);
        end
        
        // Perform rollback
        perform_rollback();
        
        // Verify all mappings are restored
        for (int i = 1; i < 32; i++) begin
            read_mappings(i[4:0], 5'd0);
            @(posedge clk);
            a8 :assert(phys_rs1 == (7'd64 + 7'(i))) else 
                $error("Rollback failed for r%0d. Expected p%0d, got p%0d", i, 64+i, phys_rs1);
        end
        
        // Check r0 is still p0
        read_mappings(5'd0, 5'd1);
        @(posedge clk);
        a11 :assert (phys_rs1 == 7'd0) else $error("r0 mapping changed after rollback!");
        $display("Rollback test passed.");
        
        // Test 6: Renaming after rollback still works
        rename_register(5'd10, 7'd100);
        read_mappings(5'd10, 5'd0);
        @(posedge clk);
        a12 :assert (phys_rs1 == 7'd100) else $error("Renaming after rollback failed!");
        $display("Post-rollback renaming test passed.");
        
        $display("All RAT tests completed successfully!");
        $finish;
    end
    

endmodule
