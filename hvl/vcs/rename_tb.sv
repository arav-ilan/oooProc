// module rename_tb;

//     timeunit 1ps;
//     timeprecision 1ps;

//     int clock_half_period_ps;
//     initial begin
//         $value$plusargs("CLOCK_PERIOD_PS_ECE411=%d", clock_half_period_ps);
//         clock_half_period_ps = clock_half_period_ps / 2;
//     end

//     bit clk;
//     always #(clock_half_period_ps) clk = ~clk;
//     bit rst;

//     initial begin
//         $fsdbDumpfile("dump.fsdb");
//         if ($test$plusargs("NO_DUMP_ALL_ECE411")) begin
//             $fsdbDumpvars(0, dut, "+all");
//             $fsdbDumpoff();
//         end else begin
//             $fsdbDumpvars(0, "+all");
//         end
//         rst = 1'b1;
//         repeat (2) @(posedge clk);
//         rst <= 1'b0;
//     end
    
//     // Rename module interface signals
//     logic           instr_valid;     // Instruction is valid
//     logic   [31:0]  instr;           // The instruction
//     logic   [4:0]   rs1_addr;        // Source register 1 address
//     logic   [4:0]   rs2_addr;        // Source register 2 address
//     logic   [4:0]   rd_addr;         // Destination register address
//     logic           use_rs1;         // Instruction uses rs1
//     logic           use_rs2;         // Instruction uses rs2
//     logic           use_rd;          // Instruction uses rd
    
//     logic   [6:0]   renamed_rs1;     // Renamed source register 1
//     logic   [6:0]   renamed_rs2;     // Renamed source register 2
//     logic   [6:0]   renamed_rd;      // Renamed destination register
//     logic   [6:0]   old_rd;          // Old mapping of rd
//     logic           rename_valid;    // Renaming was successful
    
//     logic           branch_instr;    // Instruction is a branch
//     logic           branch_taken;    // Branch was taken
//     logic           branch_mispredict; // Branch was mispredicted
//     logic   [2:0]   branch_checkpoint_id; // Checkpoint ID for this branch
    
//     logic           commit_en;       // Instruction is committing
//     logic   [4:0]   commit_rd;       // Architectural register being written
//     logic   [6:0]   commit_phys_rd;  // Physical register with the result
//     logic   [6:0]   commit_old_rd;   // Old physical register to free
    
//     // RRF interface signals
//     logic   [6:0]   rollback_rat[31:0]; // Rollback state from RRF
    
//     // PRF interface signals
//     logic           prf_we;          // Write enable
//     logic   [6:0]   prf_wr_addr;     // Physical register to write to
//     logic   [31:0]  prf_wr_data;     // Data to write
//     logic           prf_wr_valid;    // Is the data valid?
    
//     logic   [6:0]   prf_rd_addr1;    // Physical register to read from (port 1)
//     logic   [6:0]   prf_rd_addr2;    // Physical register to read from (port 2)
//     logic   [31:0]  prf_rd_data1;    // Data read from port 1
//     logic   [31:0]  prf_rd_data2;    // Data read from port 2
//     logic           prf_rd_valid1;   // Is the data from port 1 valid?
//     logic           prf_rd_valid2;   // Is the data from port 2 valid?
    
//     // Instantiate the Rename module
//     rename dut (
//         .clk(clk),
//         .rst(rst),
//         .instr_valid(instr_valid),
//         .instr(instr),
//         .rs1_addr(rs1_addr),
//         .rs2_addr(rs2_addr),
//         .rd_addr(rd_addr),
//         .use_rs1(use_rs1),
//         .use_rs2(use_rs2),
//         .use_rd(use_rd),
//         .renamed_rs1(renamed_rs1),
//         .renamed_rs2(renamed_rs2),
//         .renamed_rd(renamed_rd),
//         .old_rd(old_rd),
//         .rename_valid(rename_valid),
//         .branch_instr(branch_instr),
//         .branch_taken(branch_taken),
//         .branch_mispredict(branch_mispredict),
//         .branch_checkpoint_id(branch_checkpoint_id),
//         .commit_en(commit_en),
//         .commit_rd(commit_rd),
//         .commit_phys_rd(commit_phys_rd),
//         .commit_old_rd(commit_old_rd),
//         .rrf_rollback_rat(rollback_rat)
//     );
    
//     // Instantiate the RRF module
//     rrf rrf_inst (
//         .clk(clk),
//         .rst(rst),
//         .commit_en(commit_en),
//         .commit_arch_rd(commit_rd),
//         .commit_phys_rd(commit_phys_rd),
//         .rollback_rat(rollback_rat)
//     );
    
//     // Instantiate the PRF module
//     prf prf_inst (
//         .clk(clk),
//         .rst(rst),
//         .prf_we(prf_we),
//         .prf_wr_addr(prf_wr_addr),
//         .prf_wr_data(prf_wr_data),
//         .prf_wr_valid(prf_wr_valid),
//         .prf_rd_addr1(prf_rd_addr1),
//         .prf_rd_addr2(prf_rd_addr2),
//         .prf_rd_data1(prf_rd_data1),
//         .prf_rd_data2(prf_rd_data2),
//         .prf_rd_valid1(prf_rd_valid1),
//         .prf_rd_valid2(prf_rd_valid2)
//     );
    
//     // Reset task
//     task reset;
//         begin
//             clk = 0;
//             rst = 1;
            
//             // Reset all inputs
//             instr_valid = 0;
//             instr = 0;
//             rs1_addr = 0;
//             rs2_addr = 0;
//             rd_addr = 0;
//             use_rs1 = 0;
//             use_rs2 = 0;
//             use_rd = 0;
            
//             branch_instr = 0;
//             branch_taken = 0;
//             branch_mispredict = 0;
            
//             commit_en = 0;
//             commit_rd = 0;
//             commit_phys_rd = 0;
//             commit_old_rd = 0;
            
//             prf_we = 0;
//             prf_wr_addr = 0;
//             prf_wr_data = 0;
//             prf_wr_valid = 0;
//             prf_rd_addr1 = 0;
//             prf_rd_addr2 = 0;
            
//             repeat (2) @(posedge clk);
//             rst = 0;
//             @(posedge clk);
//         end
//     endtask
    
//     // Task to simulate instruction decode and rename
//     task decode_and_rename(
//         input logic [4:0] rs1,
//         input logic [4:0] rs2,
//         input logic [4:0] rd,
//         input logic use_rs1_val,
//         input logic use_rs2_val,
//         input logic use_rd_val,
//         input logic branch,
//         input logic taken
//     );
//         begin
//             instr_valid = 1'b1;
//             instr = 32'hxxxxxxxx; // Not relevant for this test
//             rs1_addr = rs1;
//             rs2_addr = rs2;
//             rd_addr = rd;
//             use_rs1 = use_rs1_val;
//             use_rs2 = use_rs2_val;
//             use_rd = use_rd_val;
            
//             branch_instr = branch;
//             branch_taken = taken;
            
//             @(posedge clk);
//             instr_valid = 1'b0;
//             branch_instr = 1'b0;
//             branch_taken = 1'b0;
//         end
//     endtask
    
//     // Task to commit an instruction
//     task commit_instruction(
//         input logic [4:0] arch_rd,
//         input logic [6:0] phys_rd,
//         input logic [6:0] old_phys_rd
//     );
//         begin
//             commit_en = 1'b1;
//             commit_rd = arch_rd;
//             commit_phys_rd = phys_rd;
//             commit_old_rd = old_phys_rd;
            
//             @(posedge clk);
//             commit_en = 1'b0;
//         end
//     endtask
    
//     // Task to write to a physical register
//     task write_to_prf(
//         input logic [6:0] phys_reg,
//         input logic [31:0] data
//     );
//         begin
//             prf_we = 1'b1;
//             prf_wr_addr = phys_reg;
//             prf_wr_data = data;
//             prf_wr_valid = 1'b1;
            
//             @(posedge clk);
//             prf_we = 1'b0;
//             prf_wr_valid = 1'b0;
//         end
//     endtask
    
//     // Task to read from physical registers
//     task read_from_prf(
//         input logic [6:0] phys_reg1,
//         input logic [6:0] phys_reg2,
//         output logic [31:0] data1,
//         output logic [31:0] data2,
//         output logic valid1,
//         output logic valid2
//     );
//         begin
//             prf_rd_addr1 = phys_reg1;
//             prf_rd_addr2 = phys_reg2;
            
//             #1; // Small delay to let combinational logic settle
//             data1 = prf_rd_data1;
//             data2 = prf_rd_data2;
//             valid1 = prf_rd_valid1;
//             valid2 = prf_rd_valid2;
//         end
//     endtask
    
//     // Task to simulate branch misprediction
//     task branch_mispredict_recovery(input logic [2:0] cp_id);
//         begin
//             branch_mispredict = 1'b1;
//             @(posedge clk);
//             branch_mispredict = 1'b0;
//         end
//     endtask
    
//     // Variables for tests
//     logic [31:0] prf_data1, prf_data2;
//     logic prf_valid1, prf_valid2;
//     logic [6:0] renamed_registers[32];
//     logic [6:0] old_mappings[32];
//     logic [2:0] saved_checkpoint_id;
//     logic [6:0] allocated_regs[150];
//     int count = 0;
//     logic [2:0] checkpoint_ids[3];
    
//     // Test scenario
//     initial begin
//         // Initial reset
//         reset();
        
//         // Store initial mappings for later comparison
//         for (int i = 0; i < 32; i++) begin
//             renamed_registers[i] = i; // After reset, arch reg i maps to phys reg i
//         end
        
//         // ==================== Basic Tests ====================
        
//         // Test 1: Rename simple instruction with single destination register
//         // Rename r1 -> new physical register
//         $display("Test 1: Basic renaming");
//         decode_and_rename(5'd0, 5'd0, 5'd1, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
        
//         assert(rename_valid) else $error("Renaming should be valid");
//         assert(renamed_rd != 7'd1 && renamed_rd >= 32) else 
//             $error("r1 should be renamed to a new physical register, got %0d", renamed_rd);
//         assert(old_rd == 7'd1) else 
//             $error("Old mapping of r1 should be p1, got %0d", old_rd);
            
//         // Save the new mapping
//         renamed_registers[1] = renamed_rd;
//         old_mappings[1] = 7'd1;
        
//         // Test 2: Rename instruction with source and destination registers
//         $display("Test 2: Renaming with source and destination");
//         decode_and_rename(5'd1, 5'd0, 5'd2, 1'b1, 1'b0, 1'b1, 1'b0, 1'b0);
        
//         assert(rename_valid) else $error("Renaming should be valid");
//         assert(renamed_rs1 == renamed_registers[1]) else 
//             $error("rs1 should use updated mapping for r1, expected %0d, got %0d", 
//                    renamed_registers[1], renamed_rs1);
//         assert(renamed_rd != 7'd2 && renamed_rd >= 32) else 
//             $error("r2 should be renamed to a new physical register, got %0d", renamed_rd);
//         assert(old_rd == 7'd2) else 
//             $error("Old mapping of r2 should be p2, got %0d", old_rd);
            
//         // Save the new mapping
//         renamed_registers[2] = renamed_rd;
//         old_mappings[2] = 7'd2;
        
//         // Test 3: Multiple instruction renaming
//         $display("Test 3: Multiple instruction renaming");
//         // Rename registers r3, r4, r5
//         for (int i = 3; i <= 5; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
            
//             assert(rename_valid) else $error("Renaming should be valid for r%0d", i);
//             assert(renamed_rd != i && renamed_rd >= 32) else 
//                 $error("r%0d should be renamed to a new physical register, got %0d", i, renamed_rd);
//             assert(old_rd == i) else 
//                 $error("Old mapping of r%0d should be p%0d, got %0d", i, i, old_rd);
                
//             // Save the new mapping
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i;
//         end
        
//         // Test 4: Register r0 special handling
//         $display("Test 4: Register r0 special handling");
//         decode_and_rename(5'd1, 5'd2, 5'd0, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0);
        
//         assert(rename_valid) else $error("Renaming should be valid even with r0 as destination");
//         assert(renamed_rs1 == renamed_registers[1]) else 
//             $error("rs1 mapping incorrect, expected %0d, got %0d", renamed_registers[1], renamed_rs1);
//         assert(renamed_rs2 == renamed_registers[2]) else 
//             $error("rs2 mapping incorrect, expected %0d, got %0d", renamed_registers[2], renamed_rs2);
//         assert(renamed_rd == 7'd0) else 
//             $error("r0 should always map to p0, got %0d", renamed_rd);
//         assert(old_rd == 7'd0) else 
//             $error("Old mapping of r0 should be p0, got %0d", old_rd);
            
//         // ==================== Writing to PRF and Reading ====================
        
//         // Test 5: Write to physical registers and read back
//         $display("Test 5: PRF write and read");
//         // Write data to the physical registers we've allocated
//         for (int i = 1; i <= 5; i++) begin
//             write_to_prf(renamed_registers[i], 32'hA0000000 + i);
//         end
        
//         // Read data from two registers at a time and verify
//         read_from_prf(renamed_registers[1], renamed_registers[2], prf_data1, prf_data2, prf_valid1, prf_valid2);
//         assert(prf_data1 == 32'hA0000001) else 
//             $error("PRF data for p%0d incorrect, expected 0xA0000001, got %0h", 
//                    renamed_registers[1], prf_data1);
//         assert(prf_data2 == 32'hA0000002) else 
//             $error("PRF data for p%0d incorrect, expected 0xA0000002, got %0h", 
//                    renamed_registers[2], prf_data2);
//         assert(prf_valid1 && prf_valid2) else 
//             $error("PRF validity bits incorrect");
            
//         read_from_prf(renamed_registers[3], renamed_registers[4], prf_data1, prf_data2, prf_valid1, prf_valid2);
//         assert(prf_data1 == 32'hA0000003) else 
//             $error("PRF data for p%0d incorrect, expected 0xA0000003, got %0h", 
//                    renamed_registers[3], prf_data1);
//         assert(prf_data2 == 32'hA0000004) else 
//             $error("PRF data for p%0d incorrect, expected 0xA0000004, got %0h", 
//                    renamed_registers[4], prf_data2);
            
//         // ==================== Commit Tests ====================
        
//         // Test 6: Commit instructions and free old physical registers
//         $display("Test 6: Commit test");
//         // Commit register r1
//         commit_instruction(5'd1, renamed_registers[1], old_mappings[1]);
        
//         // Verify RRF update (by peeking into the rollback state)
//         assert(rollback_rat[1] == renamed_registers[1]) else 
//             $error("RRF rollback state for r1 incorrect, expected %0d, got %0d", 
//                    renamed_registers[1], rollback_rat[1]);
                   
//         // Commit more registers
//         for (int i = 2; i <= 5; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
            
//             // Verify RRF update
//             assert(rollback_rat[i] == renamed_registers[i]) else 
//                 $error("RRF rollback state for r%0d incorrect, expected %0d, got %0d", 
//                        i, renamed_registers[i], rollback_rat[i]);
//         end
        
//         // ==================== Branch Handling Tests ====================
        
//         // Test 7: Branch Instruction and Checkpoint
//         $display("Test 7: Branch instruction and checkpoint");
//         // Rename r6 with a branch instruction
//         decode_and_rename(5'd0, 5'd0, 5'd6, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1);
        
//         assert(rename_valid) else $error("Renaming should be valid for branch");
//         assert(renamed_rd != 7'd6 && renamed_rd >= 32) else 
//             $error("r6 should be renamed to a new physical register even for branch, got %0d", renamed_rd);
            
//         // Save the new mapping and checkpoint ID
//         renamed_registers[6] = renamed_rd;
//         old_mappings[6] = 7'd6;
        
//         assign saved_checkpoint_id = branch_checkpoint_id;
        
//         // Rename a few more registers after branch
//         for (int i = 7; i <= 10; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
            
//             assert(rename_valid) else $error("Renaming should be valid for r%0d", i);
//             assert(renamed_rd != i[6:0] && renamed_rd >= 32) else 
//                 $error("r%0d should be renamed to a new physical register, got %0d", i, renamed_rd);
                
//             // Save the new mapping
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i;
//         end
        
//         // Test 8: Branch Misprediction Recovery
//         $display("Test 8: Branch misprediction recovery");
//         // Trigger branch misprediction recovery
//         branch_mispredict_recovery(saved_checkpoint_id);
        
//         // Verify that RAT is restored to state before branch (using RRF)
//         // After recovery, renaming r7 should give a different physical register
//         decode_and_rename(5'd1, 5'd2, 5'd7, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0);
        
//         assert(rename_valid) else $error("Renaming should be valid after recovery");
//         assert(renamed_rs1 == renamed_registers[1]) else 
//             $error("rs1 should map to %0d after recovery, got %0d", 
//                    renamed_registers[1], renamed_rs1);
//         assert(renamed_rs2 == renamed_registers[2]) else 
//             $error("rs2 should map to %0d after recovery, got %0d", 
//                    renamed_registers[2], renamed_rs2);
                   
//         // The new mapping for r7 should be different from before
//         assert(renamed_rd != renamed_registers[7]) else 
//             $error("r7 should get a different physical register after recovery");
        
//         // Update mapping
//         renamed_registers[7] = renamed_rd;
        
//         // ==================== Free List Overflow Test ====================
        
//         // Test 9: Free List Overflow
//         $display("Test 9: Free List overflow test");
//         // Rename registers until free list is exhausted (should be at ~96 renames)
//         count = 0;
        
//         // First, reset to start fresh
//         reset();
        
//         // Allocate all available physical registers
//         for (int i = 0; i < 150; i++) begin
//             decode_and_rename(5'd0, 5'd0, 5'd11, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
            
//             // If valid, save the register
//             if (rename_valid) begin
//                 allocated_regs[count] = renamed_rd;
//                 count++;
//             end else begin
//                 // We've hit the limit
//                 break;
//             end
//         end
        
//         // We should have allocated 96 registers (128 total - 32 initial)
//         assert(count == 96) else 
//             $error("Expected to allocate 96 registers, but allocated %0d", count);
            
//         // Next attempt should fail
//         decode_and_rename(5'd0, 5'd0, 5'd12, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         assert(!rename_valid) else $error("Renaming should fail when free list is empty");
        
//         // Now free a register and try again
//         commit_instruction(5'd11, allocated_regs[0], 5'd11);
        
//         // Small delay to let the free list update
//         repeat (2) @(posedge clk);
        
//         // Try to rename again
//         decode_and_rename(5'd0, 5'd0, 5'd13, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         assert(rename_valid) else $error("Renaming should succeed after freeing a register");
        
//         // ==================== Complex Test: Interleaved Operations ====================
        
//         // Test 10: Interleaved decode/rename, commit, and branch operations
//         $display("Test 10: Interleaved operations test");
//         reset();
        
//         // Step 1: Rename several registers
//         for (int i = 1; i <= 5; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i[6:0];
//         end
        
//         // Step 2: Branch instruction and checkpoint
//         decode_and_rename(5'd1, 5'd2, 5'd6, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1);
//         renamed_registers[6] = renamed_rd;
//         old_mappings[6] = 7'd6;
//         saved_checkpoint_id = branch_checkpoint_id;
        
//         // Step 3: More renames on speculative path
//         for (int i = 7; i <= 10; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i[6:0];
//         end
        
//         // Step 4: Commit some pre-branch instructions
//         for (int i = 1; i <= 3; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
//         end
        
//         // Step 5: Branch misprediction
//         branch_mispredict_recovery(saved_checkpoint_id);
        
//         // Step 6: Rename registers on correct path
//         for (int i = 7; i <= 10; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             // These should be different from speculative path
//             assert(renamed_rd != renamed_registers[i]) else
//                 $error("r%0d should get a different physical register after recovery", i);
            
//             // Update mappings
//             renamed_registers[i] = renamed_rd;
//         end
        
//         // Step 7: Commit remaining pre-branch and post-recovery instructions
//         for (int i = 4; i <= 10; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
//         end
        
//         // ==================== Edge Case: Fast-Path RAT Bypass ====================
        
//         // Test 11: RAT Bypass - Use just-renamed register as source in next instruction
//         $display("Test 11: RAT bypass test");
//         reset();
        
//         // Rename r1
//         decode_and_rename(5'd0, 5'd0, 5'd1, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         renamed_registers[1] = renamed_rd;
        
//         // Immediately use r1 as source in next instruction
//         decode_and_rename(5'd1, 5'd0, 5'd2, 1'b1, 1'b0, 1'b1, 1'b0, 1'b0);
        
//         // Verify that r1 mapping is correctly propagated
//         assert(renamed_rs1 == renamed_registers[1]) else
//             $error("RAT bypass failed - r1 should map to p%0d, got p%0d", 
//                    renamed_registers[1], renamed_rs1);
                   
//         // Save r2 mapping
//         renamed_registers[2] = renamed_rd;
        
//         // ==================== Edge Case: Multiple Branches ====================
        
//         // Test 12: Multiple Branch Checkpoints
//         $display("Test 12: Multiple branch checkpoints test");
//         reset();
        
//         // Create 3 branch checkpoints
        
//         for (int i = 0; i < 3; i++) begin
//             // Rename with branch
//             decode_and_rename(5'd0, 5'd0, 5'd1 + i, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1);
//             renamed_registers[1 + i] = renamed_rd;
//             checkpoint_ids[i] = branch_checkpoint_id;
            
//             // Rename a few more registers
//             for (int j = 0; j < 3; j++) begin
//                 decode_and_rename(5'd0, 5'd0, 5'd10 + (i*3) + j, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//                 renamed_registers[10 + (i*3) + j] = renamed_rd;
//             end
//         end
        
//         // Recover from the middle checkpoint
//         branch_mispredict_recovery(checkpoint_ids[1]);
        
//         // Rename a register and verify state is recovered correctly
//         decode_and_rename(5'd0, 5'd0, 5'd20, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         renamed_registers[20] = renamed_rd;
        
//         // Create another checkpoint
//         decode_and_rename(5'd0, 5'd0, 5'd21, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1);
//         logic [2:0] new_checkpoint_id = branch_checkpoint_id;
        
//         // Recover from the earliest checkpoint
//         branch_mispredict_recovery(checkpoint_ids[0]);
        
//         // Verify we're back to the first state by checking that we can rename registers 
//         // that were renamed after the first checkpoint
//         decode_and_rename(5'd0, 5'd0, 5'd13, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         assert(rename_valid) else $error("Renaming should succeed after rollback to first checkpoint");
        
//         // ==================== Edge Case: Alternating Rename and Commit ====================
        
//         // Test 13: Rename and immediate commit (stress RAT and Free List)
//         $display("Test 13: Alternating rename and commit test");
//         reset();
        
//         // Rename and immediately commit 20 registers in sequence
//         for (int i = 1; i <= 20; i++) begin
//             // Rename register i
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i[6:0];
            
//             // Immediately commit it
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
            
//             // Verify RRF state
//             assert(rollback_rat[i] == renamed_registers[i]) else 
//                 $error("RRF state incorrect after commit for r%0d", i);
//         end
        
//         // ==================== Edge Case: Branch on Register 0 ====================
        
//         // Test 14: Branch instruction that writes to r0
//         $display("Test 14: Branch to r0 test");
//         reset();
        
//         // Rename with branch that writes to r0
//         decode_and_rename(5'd1, 5'd2, 5'd0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1);
        
//         // Should still create a checkpoint
//         saved_checkpoint_id = branch_checkpoint_id;
        
//         // Rename a register after branch
//         decode_and_rename(5'd0, 5'd0, 5'd5, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         renamed_registers[5] = renamed_rd;
        
//         // Trigger branch misprediction
//         branch_mispredict_recovery(saved_checkpoint_id);
        
//         // Rename the same register again
//         decode_and_rename(5'd0, 5'd0, 5'd5, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
        
//         // Should get a different physical register
//         assert(renamed_rd != renamed_registers[5]) else 
//             $error("Should get different physical register after recovery even with r0 branch");
            
//         // ==================== Edge Case: Register Renaming Dependencies ====================
        
//         // Test 15: Chain of register dependencies 
//         $display("Test 15: Register dependency chain test");
//         reset();
        
//         // Create a chain of register dependencies: r1 -> r2 -> r3 -> r4 -> r5
//         decode_and_rename(5'd0, 5'd0, 5'd1, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         renamed_registers[1] = renamed_rd;
        
//         for (int i = 2; i <= 5; i++) begin
//             // Use previous register as source
//             decode_and_rename(i[4:0]-1, 5'd0, i[4:0], 1'b1, 1'b0, 1'b1, 1'b0, 1'b0);
            
//             // Verify source mapping
//             assert(renamed_rs1 == renamed_registers[i-1]) else 
//                 $error("Source register mapping incorrect in dependency chain");
                
//             // Save destination mapping
//             renamed_registers[i] = renamed_rd;
//         end
        
//         // ==================== Edge Case: Maximum Checkpoints ====================
        
//         // Test 16: Create maximum number of checkpoints (8)
//         $display("Test 16: Maximum checkpoints test");
//         reset();
        
//         // Create 8 checkpoints (maximum supported)
//         logic [2:0] max_checkpoint_ids[8];
        
//         for (int i = 0; i < 8; i++) begin
//             // Rename with branch
//             decode_and_rename(5'd0, 5'd0, 5'd1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1);
//             max_checkpoint_ids[i] = branch_checkpoint_id;
            
//             // Verify checkpoint ID increments properly
//             assert(max_checkpoint_ids[i] == i[2:0]) else 
//                 $error("Checkpoint ID incorrect, expected %0d, got %0d", i, max_checkpoint_ids[i]);
                
//             // Rename another register to change state
//             decode_and_rename(5'd0, 5'd0, 5'd10+i, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//         end
        
//         // Create 9th checkpoint (should wrap around to 0)
//         decode_and_rename(5'd0, 5'd0, 5'd1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1);
//         assert(branch_checkpoint_id == 3'd0) else 
//             $error("Checkpoint ID should wrap to 0, got %0d", branch_checkpoint_id);
            
//         // Rollback to each checkpoint, starting from newest
//         for (int i = 7; i >= 0; i--) begin
//             branch_mispredict_recovery(max_checkpoint_ids[i]);
            
//             // Verify we can rename after each rollback
//             decode_and_rename(5'd0, 5'd0, 5'd20+i, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             assert(rename_valid) else $error("Renaming should succeed after rollback to checkpoint %0d", i);
//         end
        
//         // ==================== Edge Case: Complex Interleaving with RAT, RRF, and Free List ====================
        
//         // Test 17: Comprehensive rename section test with all components
//         $display("Test 17: Comprehensive rename section test");
//         reset();
        
//         // Phase 1: Initial renaming
//         for (int i = 1; i <= 10; i++) begin
//             decode_and_rename(5'd0, 5'd0, i[4:0], 1'b0, 1'b0, 1'b1, 1'b0, 1'b0);
//             renamed_registers[i] = renamed_rd;
//             old_mappings[i] = i[6:0];
            
//             // Write data to physical registers
//             write_to_prf(renamed_rd, 32'hA0000000 + i);
//         end
        
//         // Phase 2: Commit some registers
//         for (int i = 1; i <= 5; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
//         end
        
//         // Phase 3: Create branch checkpoint
//         decode_and_rename(5'd1, 5'd2, 5'd11, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1);
//         renamed_registers[11] = renamed_rd;
//         saved_checkpoint_id = branch_checkpoint_id;
        
//         // Phase 4: Speculative execution path
//         for (int i = 12; i <= 15; i++) begin
//             decode_and_rename(i[4:0]-1, 5'd0, i[4:0], 1'b1, 1'b0, 1'b1, 1'b0, 1'b0);
//             renamed_registers[i] = renamed_rd;
            
//             // Write speculative data
//             write_to_prf(renamed_rd, 32'hB0000000 + i);
//         end
        
//         // Phase 5: Commit more non-speculative registers
//         for (int i = 6; i <= 10; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
//         end
        
//         // Phase 6: Branch misprediction
//         branch_mispredict_recovery(saved_checkpoint_id);
        
//         // Phase 7: Correct execution path
//         for (int i = 12; i <= 15; i++) begin
//             decode_and_rename(i[4:0]-1, 5'd0, i[4:0], 1'b1, 1'b0, 1'b1, 1'b0, 1'b0);
            
//             // Should get different physical registers
//             assert(renamed_rd != renamed_registers[i]) else 
//                 $error("Should get different physical register after recovery");
                
//             // Update mapping
//             logic [6:0] old_mapping = renamed_registers[i];
//             renamed_registers[i] = renamed_rd;
            
//             // Write correct data
//             write_to_prf(renamed_rd, 32'hC0000000 + i);
            
//             // Read and verify
//             read_from_prf(renamed_rd, old_mapping, prf_data1, prf_data2, prf_valid1, prf_valid2);
//             assert(prf_data1 == 32'hC0000000 + i) else 
//                 $error("PRF data incorrect after recovery write");
//         end
        
//         // Phase 8: Commit all registers
//         for (int i = 11; i <= 15; i++) begin
//             commit_instruction(i[4:0], renamed_registers[i], old_mappings[i]);
//         end
        
//         // Final verification: Read from several physical registers via RAT
//         for (int i = 1; i <= 15; i++) begin
//             // Use renamed_registers array to get physical register
//             read_from_prf(renamed_registers[i], 7'd0, prf_data1, prf_data2, prf_valid1, prf_valid2);
            
//             // Expected data depends on register:
//             // - Registers 1-10: Should have original data (0xA0000000 + i)
//             // - Registers 11-15: Should have corrected data (0xC0000000 + i)
//             logic [31:0] expected_data;
//             if (i <= 10) expected_data = 32'hA0000000 + i;
//             else expected_data = 32'hC0000000 + i;
            
//             assert(prf_data1 == expected_data) else 
//                 $error("Final PRF data incorrect for reg %0d, expected %0h, got %0h",
//                        i, expected_data, prf_data1);
//         end
        
//         $display("All rename section tests completed successfully!");
//         $finish;
//     end

// endmodule : rename_tb