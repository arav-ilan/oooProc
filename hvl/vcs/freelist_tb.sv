module freelist_tb;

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
    
    // Free List interface signals
    logic        alloc_en;        // Enable signal for allocation
    logic [6:0]  alloc_reg;       // Allocated physical register
    logic        alloc_valid;     // Whether allocation was successful
    
    logic        free_en;         // Enable signal for freeing
    logic [6:0]  free_reg;        // Physical register to free
    
    logic        checkpoint_en;   // Take a checkpoint of current state
    logic [2:0]  checkpoint_id;   // ID assigned to this checkpoint
    
    logic        rollback_en;     // Signal to restore state from checkpoint
    logic [2:0]  rollback_id;     // Checkpoint to restore from
    logic [7:0] temp;
    
    // Instantiate the Free List
    freelist dut (
        .clk(clk),
        .rst(rst),
        .alloc_en(alloc_en),
        .alloc_reg(alloc_reg),
        .alloc_valid(alloc_valid),
        .free_en(free_en),
        .free_reg(free_reg),
        .checkpoint_en(checkpoint_en),
        .checkpoint_id(checkpoint_id),
        .rollback_en(rollback_en),
        .rollback_id(rollback_id)
    );
    
    // Reset task
    task reset;
        begin
            clk = 1'b0;
            rst = 1'b1;
            alloc_en = '0;
            free_en = '0;
            free_reg = '0;
            checkpoint_en = '0;
            rollback_en = '0;
            rollback_id = '0;
            
            repeat (2) @(posedge clk);
            rst = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Task to allocate a register
    task allocate_register(output logic [6:0] allocated_reg, output logic success);
        begin
            alloc_en = 1'b1;
            @(posedge clk);
            allocated_reg = alloc_reg;
            success = alloc_valid;
            alloc_en = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Task to free a register
    task free_register(input logic [6:0] reg_to_free);
        begin
            free_en = 1'b1;
            free_reg = reg_to_free;
            @(posedge clk);
            free_en = 1'b0;
            free_reg = 7'bx;
            @(posedge clk);
        end
    endtask
    
    // Task to create a checkpoint
    task create_checkpoint(output logic [2:0] cp_id);
        begin
            checkpoint_en = 1'b1;
            @(posedge clk);
            cp_id = checkpoint_id;
            checkpoint_en = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Task to perform rollback
    task perform_rollback(input logic [2:0] cp_id);
        begin
            rollback_en = 1'b1;
            rollback_id = cp_id;
            @(posedge clk);
            rollback_en = 1'b0;
            @(posedge clk);
        end
    endtask
    
    // Variables for the tests
    logic [6:0] allocated_regs[128];
    logic [6:0] reg_temp;
    logic       success;
    logic [2:0] cp_id;
    
    // Test scenario
    initial begin
        // Initial reset
        reset();
        
        // Verify initial state - after reset, we should have 96 free registers (128 - 32 initial architectural regs)
        // Allocate all free registers and check
        for (int i = 0; i < 96; i++) begin
            allocate_register(reg_temp, success);
            a1: assert(success && i<96) else $error("Allocation %0d failed but should have free registers", i);
            a2: assert(reg_temp >= 32 && reg_temp < 128 && i<96) else 
                $error("Allocated register %0d out of range: %0d", i, reg_temp);
            
            // Save for later freeing
            allocated_regs[i] = reg_temp;
        end
        
        // Now should be out of registers
        allocate_register(reg_temp, success);
        a3: assert(!success) else $error("Allocation succeeded but should be out of registers");
        $display("Initial state and allocation limit test passed.");
        
        // Test 1: Free and re-allocate a register
        free_register(allocated_regs[0]);
        allocate_register(reg_temp, success);
        a4: assert(success) else $error("Allocation failed after freeing a register");
        a5: assert(reg_temp == allocated_regs[0]) else 
            $error("Allocated register %0d doesn't match freed register %0d", 
                   reg_temp, allocated_regs[0]);
        $display("Free and re-allocate test passed.");
        
        $display("All Free List tests completed successfully!");
        $finish;
    end
    
endmodule