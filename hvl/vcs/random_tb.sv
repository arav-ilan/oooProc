//-----------------------------------------------------------------------------
// Title                 : random_tb
// Project               : ECE 411 mp_verif for OoO Processor
//-----------------------------------------------------------------------------
// File                  : random_tb.sv
// Author                : ECE 411 Course Staff (Modified)
//-----------------------------------------------------------------------------
// Modified for an out-of-order processor with banked burst memory support
//------------------------------------------------------------------------------
module random_tb
import rv32i_types::*;
(
    mem_itf_banked.mem itf
);

    // Instruction and data bank definitions
    localparam INST_BANK = 0;
    localparam DATA_BANK = 1;
    
    // Burst parameters
    localparam BURSTS_PER_ACCESS = 4;
    localparam BITS_PER_BURST = 64;
    localparam TOTAL_BITS = 256;

    // Termination parameters
    localparam MAX_INSTRUCTIONS = 5000;  // Stop after 5000 instructions
    localparam MAX_CYCLES = 1000000;       // Or stop after 10000 cycles, whichever comes first
    
    int instruction_count;               // Track number of instructions processed
    int cycle_count;                     // Track number of cycles

    `include "randinst.svh"

    RandInst gen = new();
    
    // Tracking variables for instruction and data memory
    typedef struct {
        logic [31:0] addr;
        logic read;
        logic write;
        logic [TOTAL_BITS-1:0] wdata;
        int burst_count;
        logic active;
    } mem_request_t;
    
    mem_request_t instr_req;
    mem_request_t data_req;
    
    // Memory arrays to store/cache data
    logic [TOTAL_BITS-1:0] instr_cache [logic [31:0]];
    logic [TOTAL_BITS-1:0] data_cache [logic [31:0]];

    
    // Queue to track pending requests
    mem_request_t request_queue[$];
    int active_request_index;

    // Initialize tracking variables
    initial begin
        instr_req.active = 1'b0;
        data_req.active = 1'b0;
        active_request_index = -1;
        instruction_count = 0;
        cycle_count = 0;
    end

    // Generate a cacheline containing valid instructions
    // Generate a cacheline containing valid instructions
    function logic [TOTAL_BITS-1:0] generate_instruction_cacheline(logic [31:0] addr);
        logic [TOTAL_BITS-1:0] cacheline;
        logic [31:0] instruction;
        logic [31:0] temp;
        temp = addr;
        
        // Generate 8 random instructions (256 bits / 32 bits = 8 instructions)
        for (int i = 0; i < TOTAL_BITS/32; i++) begin
            // Make sure randomization succeeds
            if (!gen.randomize()) begin
                $display("Error: Randomization failed!");
                instruction = 32'h00000013; // Use ADDI x0, x0, 0 (NOP) as fallback
            end else begin
                instruction = gen.instr.word;
                
                //Debug output - uncomment to see instruction details
                $display("Generated instruction 0x%8h - opcode: 0x%2h", 
                        instruction, instruction[6:0]);
            end
            
            cacheline[i*32 +: 32] = instruction;
            instruction_count++; // Increment instruction count
        end
        
        return cacheline;
    endfunction
    
    // Generate random data for data reads (not really used for now)
    function logic [TOTAL_BITS-1:0] generate_data_cacheline();
        logic [TOTAL_BITS-1:0] cacheline;
        
        // Generate random data
        for (int i = 0; i < TOTAL_BITS/32; i++) begin
            cacheline[i*32 +: 32] = $urandom();
        end
        
        return cacheline;
    endfunction

    // Task to handle memory responses with bursts
    task handle_burst_response(ref mem_request_t req);
        // Only handle read requests for now
        if (req.read) begin
            logic [TOTAL_BITS-1:0] cacheline;
            
            // Get or generate the appropriate cacheline
            if (req.addr == INST_BANK) begin
                cacheline = generate_instruction_cacheline(req.addr);
            end else begin
                cacheline = generate_instruction_cacheline(req.addr);
            end
            
            // Add a small random delay before responding
            repeat ($urandom_range(1, 3)) @(posedge itf.clk);
            
            // Send data in bursts over 4 cycles
            itf.raddr <= req.addr;
            itf.rvalid <= 1'b1;
            
            // First burst
            itf.rdata <= cacheline[0 +: BITS_PER_BURST];
            @(posedge itf.clk);
            
            // Second burst
            itf.rdata <= cacheline[BITS_PER_BURST +: BITS_PER_BURST];
            @(posedge itf.clk);
            
            // Third burst
            itf.rdata <= cacheline[2*BITS_PER_BURST +: BITS_PER_BURST];
            @(posedge itf.clk);
            
            // Fourth burst
            itf.rdata <= cacheline[3*BITS_PER_BURST +: BITS_PER_BURST];
            @(posedge itf.clk);
            
            // Reset signals
            itf.rvalid <= 1'b0;
            itf.raddr <= '0;
            
            // Mark request as completed
            req.active = 1'b0;
        end
        else if (req.write) begin
            // For write requests, just mark as complete (no handling needed for now)
            req.active = 1'b0;
        end
    endtask

    // Initialize register state with LUI instructions
    task init_register_state();
        logic [TOTAL_BITS-1:0] cacheline;
        for (int i = 0; i < 32; ++i) begin
            @(posedge itf.clk iff itf.read && itf.addr == INST_BANK);
            
            // Create a new instruction request
            instr_req.addr = itf.addr;
            instr_req.read = itf.read;
            instr_req.write = 1'b0;
            instr_req.burst_count = 0;
            instr_req.active = 1'b1;
            
            // Generate cacheline with LUI instructions to initialize registers
            for (int j = 0; j < TOTAL_BITS/32; j++) begin
                if (j == 0) begin
                    gen.randomize() with {
                        instr.j_type.opcode == op_b_lui;
                        instr.j_type.rd == i[4:0];
                    };
                end else begin
                    // Fill remaining slots with random instructions
                    gen.randomize();
                end
                cacheline[j*32 +: 32] = gen.instr.word;
            end
            
            // Handle the response
            handle_burst_response(instr_req);
        end
    endtask : init_register_state

    // Track cycle count
    always @(posedge itf.clk) begin
        if (!itf.rst) begin
            cycle_count <= cycle_count + 1;
            
            // Check if we've reached our termination conditions
            if (cycle_count >= MAX_CYCLES) begin
                $display("Random testbench finished after %0d cycles!", cycle_count);
                $finish;
            end
            
            if (instruction_count >= MAX_INSTRUCTIONS) begin
                $display("Random testbench finished after %0d instructions!", instruction_count);
                $finish;
            end
        end
    end

    // Main process to monitor and respond to memory requests
    always begin
        // Wait for a memory request
        @(posedge itf.clk iff (itf.read || itf.write) && !itf.rst);
        
        // Process the request
        if (itf.read) begin
            if (itf.addr == INST_BANK) begin
                // Instruction memory request
                instr_req.addr = itf.addr;
                instr_req.read = 1'b1;
                instr_req.write = 1'b0;
                instr_req.active = 1'b1;
                
                // Handle the instruction memory request
                handle_burst_response(instr_req);
            end
            else begin
                // Data memory request
                data_req.addr = itf.addr;
                data_req.read = 1'b1;
                data_req.write = 1'b0;
                data_req.active = 1'b1;
                
                // Handle the data memory request
                handle_burst_response(data_req);
            end
        end
        else if (itf.write) begin
            // We're not expecting data memory writes for now, but handle them
            data_req.addr = itf.addr;
            data_req.read = 1'b0;
            data_req.write = 1'b1;
            data_req.active = 1'b1;
            
            // For writes, just acknowledge the request immediately
            itf.ready <= 1'b1;
            @(posedge itf.clk);
            itf.ready <= 1'b0;
            
            data_req.active = 1'b0;
        end
    end

    // Monitor for errors
    always @(posedge itf.clk iff !itf.rst) begin
        if ($isunknown(itf.read) || $isunknown(itf.write)) begin
            $error("Memory Error: read/write contains 1'bx");
            itf.error <= 1'b1;
        end
        if (itf.read && itf.write) begin
            $error("Memory Error: Simultaneous memory read and write");
            itf.error <= 1'b1;
        end
        if (itf.read || itf.write) begin
            if ($isunknown(itf.addr)) begin
                $error("Memory Error: Address contained 'x");
                itf.error <= 1'b1;
            end
        end
    end

    // Main initial block
    initial begin
        // Initialize signals
        itf.rvalid <= 1'b0;
        itf.ready <= 1'b1;
        itf.raddr <= '0;
        itf.rdata <= '0;
        itf.error <= 1'b0;

        // Wait for reset
        @(posedge itf.clk iff itf.rst == 1'b0);

        // Initialize register state
        init_register_state();

        // Run random instructions until termination conditions are met
        // The always blocks will handle this
    end

endmodule : random_tb