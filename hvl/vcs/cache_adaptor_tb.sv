// module cache_adaptor_tb;

//     timeunit 1ps;
//     timeprecision 1ps;
// import cache_types::*;    
//     //---------------------------------------------------------------------------------
//     // Waveform generation.
//     //---------------------------------------------------------------------------------
//     initial begin
//         $fsdbDumpfile("dump.fsdb");
//         $fsdbDumpvars(0, "+all");
//     end

//     //---------------------------------------------------------------------------------
//     // Declare cache port signals:
//     //---------------------------------------------------------------------------------
//     // Clock and reset
//     bit clk;
//     bit rst;

//     bit transaction_complete;
    
//     // CPU side signals (UFP)
//     logic [31:0] ufp_addr;
//     logic [3:0] ufp_rmask;
//     logic [3:0] ufp_wmask;
//     logic [31:0] ufp_rdata;
//     logic [31:0] ufp_wdata;
//     logic ufp_resp;
    
//     // Memory side signals (DFP)
//     logic [31:0] dfp_addr;
//     logic dfp_read;
//     logic dfp_write;
//     logic [255:0] dfp_rdata;
//     logic [255:0] dfp_wdata;
//     logic dfp_resp;
//     i_cache_dfp_t i_dfp;
//     o_cache_dfp_t o_dfp;

//     // out from cpu
//     logic   [31:0]      bmem_addr;
//     logic               bmem_read;
//     logic               bmem_write;
//     logic   [63:0]      bmem_wdata;

//     // goes to cpu
//     logic               bmem_ready;
//     logic   [31:0]      bmem_raddr;
//     logic   [63:0]      bmem_rdata;
//     logic               bmem_rvalid;
    
//     //---------------------------------------------------------------------------------
//     // Instantiate the DUT:
//     //---------------------------------------------------------------------------------
//     cache dut (
//         .clk(clk),
//         .rst(rst),
//         // UFP signals
//         .ufp_addr(ufp_addr),
//         .ufp_rmask(ufp_rmask),
//         .ufp_wmask(ufp_wmask),
//         .ufp_rdata(ufp_rdata),
//         .ufp_wdata(ufp_wdata),
//         .ufp_resp(ufp_resp),
//         // DFP signals
//         .i_dfp(i_dfp),
//         .o_dfp(o_dfp)
//     );

//     cacheline_adapter dut_adapter (
//         .clk(clk),
//         .rst(rst),

//         .i_ufp(o_dfp),
//         .o_ufp(i_dfp),

//         .dfp_addr(bmem_addr),
//         .dfp_read(bmem_read),
//         .dfp_write(bmem_write),
//         .dfp_rdata(bmem_rdata),
//         .dfp_raddr(bmem_raddr),
//         .dfp_wdata(bmem_wdata),
//         .dfp_ready(bmem_ready),
//         .dfp_resp(bmem_rvalid)
//     );

//     //---------------------------------------------------------------------------------
//     // Generate a clock:
//     //---------------------------------------------------------------------------------
//     int clock_half_period_ps;
//     initial begin
//         $value$plusargs("CLOCK_PERIOD_PS_ECE411=%d", clock_half_period_ps);
//         if (clock_half_period_ps == 0) clock_half_period_ps = 5000; // Default 10ns period if not specified
//         clock_half_period_ps = clock_half_period_ps / 2;
//     end

//     always #(clock_half_period_ps) clk = ~clk;

//     //---------------------------------------------------------------------------------
//     // Cache parameters (must match DUT)
//     //---------------------------------------------------------------------------------
//     localparam NUM_WAYS     = 4;
//     localparam NUM_SETS     = 16;
//     localparam INDEX_WIDTH  = 4;
//     localparam TAG_WIDTH    = 23;
//     localparam OFFSET_WIDTH = 5;
//     localparam LINE_SIZE    = 32; // bytes per cacheline
    
//     // State definition (for reference)
//     typedef enum logic [1:0] {
//         IDLE        = 2'b00,
//         COMPARE     = 2'b01,
//         ALLOCATE    = 2'b10,
//         WRITEBACK   = 2'b11
//     } cache_state_t;

//     //---------------------------------------------------------------------------------
//     // Verification constructs
//     //---------------------------------------------------------------------------------
//     // Transaction type enum
//     typedef enum bit {
//         READ  = 1'b0,
//         WRITE = 1'b1
//     } transaction_type_t;
    
//     // Access type enum
//     typedef enum bit {
//         MISS = 1'b0,
//         HIT  = 1'b1
//     } access_type_t;

//     // Struct that defines an "input transaction"
//     typedef struct packed {
//         logic [31:0]  address;           // Address to access
//         transaction_type_t trans_type;   // READ or WRITE
//         logic [3:0]   rmask;             // Read mask
//         logic [3:0]   wmask;             // Write mask
//         logic [31:0]  wdata;             // Write data
//         logic [255:0] dfp_rdata;         // DFP read data (for misses)
//         access_type_t expected_access;   // Expected hit or miss (for verification)
//     } input_transaction_t;

//     // The output transaction
//     typedef struct packed {
//         bit           hit;                 // Was this a hit or miss?
//         bit           caused_writeback;    // Did this cause a writeback?
//         bit           caused_allocate;     // Did this cause an allocate?
//         bit [31:0]    returned_data;       // Data returned for read
//         bit [31:0]    dfp_read_address;    // Address read from memory
//         bit [31:0]    dfp_write_address;   // Address written to memory
//         bit [255:0]   dfp_writeback_data;  // Data written back to memory
//         bit           ufp_response;        // Did the cache respond?
//     } output_transaction_t;

//     // Golden model internal state
//     logic [255:0] data_golden_arrays[NUM_SETS][NUM_WAYS];
//     logic [TAG_WIDTH-1:0] tag_golden_arrays[NUM_SETS][NUM_WAYS];
//     logic valid_golden_arrays[NUM_SETS][NUM_WAYS];
//     logic dirty_golden_arrays[NUM_SETS][NUM_WAYS];
//     logic [2:0] lru_golden_arrays[NUM_SETS]; // 3 bits for 4-way Tree-PLRU

//     int num_tests, pass_count;

//     // Function to extract tag, index, offset from address
//     function void get_address_parts(
//         input logic [31:0] address,
//         output logic [TAG_WIDTH-1:0] tag,
//         output logic [INDEX_WIDTH-1:0] index,
//         output logic [OFFSET_WIDTH-1:0] offset
//     );
//         tag = address[31:9];
//         index = address[8:5];
//         offset = address[4:0];
//     endfunction : get_address_parts

//     // Array to store addresses that are currently in the cache
//     logic [31:0] cached_addresses[$];
    
//     // Function to get a list of addresses currently in the cache
//     function void get_cached_addresses();
//         logic [31:0] addr;
//         int i, j;
        
//         cached_addresses.delete();
//         for (i = 0; i < NUM_SETS; i++) begin
//             for (j = 0; j < NUM_WAYS; j++) begin
//                 if (valid_golden_arrays[i][j]) begin
//                     // Reconstruct the address: tag + index + offset(0)
//                     addr = {tag_golden_arrays[i][j], i[INDEX_WIDTH-1:0], 5'b0};
//                     cached_addresses.push_back(addr);
//                 end
//             end
//         end
//     endfunction : get_cached_addresses

//     // Generate an input transaction - either a hit or miss
//     function input_transaction_t generate_input_transaction();
//         input_transaction_t inp;
//         logic [TAG_WIDTH-1:0] tag;
//         logic [INDEX_WIDTH-1:0] index;
//         logic [OFFSET_WIDTH-1:0] offset;
//         logic [31:0] chosen_addr;
//         bit do_hit;
//         bit is_read;
//         bit [2:0] word_offset;
//         logic [3:0] trmask, twmask;
//         logic [31:0] rand_data;
        
//         // Decide if we want to generate a hit or miss
//         std::randomize(do_hit);
//         std::randomize(is_read);
        
//         // Get list of cached addresses
//         get_cached_addresses();
        
//         if (do_hit && cached_addresses.size() > 0) begin
//             // Generate a hit by picking a cached address
//             int rand_idx;
//             std::randomize(rand_idx) with { rand_idx >= 0; rand_idx < cached_addresses.size(); };
//             chosen_addr = cached_addresses[rand_idx];
            
//             // Update with random offset
//             std::randomize(word_offset) with { word_offset < 8; }; // 8 words per cache line
//             chosen_addr[4:2] = word_offset;
//             chosen_addr[1:0] = 2'b00; // Always word-aligned
            
//             inp.expected_access = HIT;
//         end
//         else begin
//             // Generate a miss with random address
//             std::randomize(chosen_addr);
//             chosen_addr[1:0] = 2'b00; // Always word-aligned
//             inp.expected_access = MISS;
            
//             // For misses, create random dfp_rdata
//             for (int i = 0; i < 8; i++) begin
//                 logic [31:0] random_word;
//                 std::randomize(random_word);
//                 inp.dfp_rdata[i*32 +: 32] = random_word;
//             end
//         end
        
//         // Set address
//         inp.address = chosen_addr;
        
//         // Set transaction type and masks
//         inp.trans_type = is_read ? READ : WRITE;
        
//         if (is_read) begin
//             std::randomize(trmask) with { trmask != 4'b0000; }; // Non-zero rmask
//             inp.rmask = trmask;
//             inp.wmask = 4'b0000;
//             inp.wdata = 32'h0; // Don't care for reads
//         end
//         else begin
//             inp.rmask = 4'b0000;
//             std::randomize(twmask) with { twmask != 4'b0000; }; // Non-zero wmask
//             std::randomize(rand_data);
//             inp.wmask = twmask;
//             inp.wdata = rand_data;
//         end
        
//         return inp;
//     endfunction : generate_input_transaction

//     // Specialized transaction generator for testing multiple read hits and total capacity
//     function input_transaction_t generate_read_transaction(int test_num);
//         input_transaction_t inp;
//         logic [TAG_WIDTH-1:0] tag;
//         logic [INDEX_WIDTH-1:0] index;
//         logic [OFFSET_WIDTH-1:0] offset;
//         bit [2:0] word_offset;
//         int cacheline_num;
        
//         // Always perform reads
//         inp.trans_type = READ;
//         inp.rmask = 4'b1111;  // Read all bytes
//         inp.wmask = 4'b0000;  // No writes
//         inp.wdata = 32'h0;    // No write data
        
//         if (test_num < 64) begin
//             // Phase 1: Fill the cache with 64 unique cachelines (16 sets x 4 ways)
//             // Each read should be a miss that fills a cacheline
            
//             // Calculate which set and way we want to fill
//             // Distribute across all sets first, then move to next way
//             index = test_num[3:0];               // Sets 0-15 (4 bits)
            
//             // Use different tags for different ways to ensure no conflicts
//             // This creates a unique address for each cacheline 
//             tag = {21'b0, test_num[5:4]} + 23'd1;  // Tag 1-4 based on way number
            
//             // Random word offset
//             std::randomize(word_offset) with { word_offset < 8; };
//             offset = {word_offset, 2'b00};  // Align to word boundary
            
//             // Construct address: tag + index + offset
//             inp.address = {tag, index, offset};
            
//             // This should be a miss since we're filling new locations
//             inp.expected_access = MISS;
            
//             // Generate random data for the memory response
//             for (int i = 0; i < 8; i++) begin
//                 logic [31:0] random_word;
//                 std::randomize(random_word);
//                 inp.dfp_rdata[i*32 +: 32] = random_word;
//             end
//         end
//         else begin
//             // Phase 2: Perform read hits by accessing cachelines we've already loaded
//             // Randomly select one of the 64 cachelines we've filled
            
//             // Randomly select a cacheline
//             std::randomize(cacheline_num) with { cacheline_num >= 0; cacheline_num < 64; };
            
//             // Calculate tag, index based on how we filled the cache
//             index = cacheline_num[3:0];        // Sets 0-15
//             tag = {21'b0, cacheline_num[5:4]} + 23'd1;         // Tag 1-4 based on way number
            
//             // Random word offset
//             std::randomize(word_offset) with { word_offset < 8; };
//             offset = {word_offset, 2'b00};  // Align to word boundary
            
//             // Construct address: tag + index + offset
//             inp.address = {tag, index, offset};
            
//             // This should be a hit since we're accessing previously filled locations
//             inp.expected_access = HIT;
            
//             // Not needed for hits, but still initialize for completeness
//             for (int i = 0; i < 8; i++) begin
//                 inp.dfp_rdata[i*32 +: 32] = 32'h0;
//             end
//         end
        
//         return inp;
//     endfunction : generate_read_transaction

//     // Specialized transaction generator for testing writes, dirty misses, and read hits
// function input_transaction_t generate_comprehensive_transaction(int test_num);
//     input_transaction_t inp;
//     logic [TAG_WIDTH-1:0] tag;
//     logic [INDEX_WIDTH-1:0] index;
//     logic [OFFSET_WIDTH-1:0] offset;
//     logic [31:0] rand_data;
//     bit [2:0] word_offset;
//     int cacheline_num;
    
//     // Initialize common fields
//     inp.rmask = '0;
//     inp.wmask = '0;
//     inp.wdata = 32'h0;
    
//     // Randomize a word offset for all transactions
//     std::randomize(word_offset) with { word_offset < 8; };
//     offset = {word_offset, 2'b00};  // Align to word boundary
    
//     // Phase 1: Fill cache with writes (0-63)
//     // Phase 2: Write hits to same addresses (64-127)
//     // Phase 3: Writes causing dirty misses (128-191)
//     // Phase 4: Read hits to all cachelines (192-255)
    
//     if (test_num < 64) begin
//         // Phase 1: Fill cache with writes (all misses)
//         inp.trans_type = WRITE;
//         inp.wmask = 4'b1111;  // Write all bytes
//         std::randomize(rand_data);
//         inp.wdata = rand_data;
        
//         // Calculate set and way to fill systematically
//         index = test_num[3:0];        // Sets 0-15
//         tag = {21'b0, test_num[5:4]} + 23'd1;  // Tag 1-4 based on way number
        
//         // Construct address
//         inp.address = {tag, index, offset};
//         inp.expected_access = MISS;
        
//         // Generate random data for memory response
//         for (int i = 0; i < 8; i++) begin
//             logic [31:0] random_word;
//             std::randomize(random_word);
//             inp.dfp_rdata[i*32 +: 32] = random_word;
//         end
//     end
//     else if (test_num < 128) begin
//         // Phase 2: Write hits to same addresses
//         inp.trans_type = WRITE;
//         inp.wmask = 4'b1111;  // Write all bytes
//         std::randomize(rand_data);
//         inp.wdata = rand_data;
        
//         // Access same addresses as in Phase 1
//         cacheline_num = test_num - 64;  // 0-63
//         index = cacheline_num[3:0];     // Sets 0-15
//         tag = {21'b0, cacheline_num[5:4]} + 23'd1;         // Tag 1-4 based on way number
        
//         // Construct address
//         inp.address = {tag, index, offset};
//         inp.expected_access = HIT;
        
//         // Not needed for hits but initialize
//         for (int i = 0; i < 8; i++) begin
//             inp.dfp_rdata[i*32 +: 32] = 32'h0;
//         end
//     end
//     else if (test_num < 192) begin
//         // Phase 3: Writes causing dirty misses (new addresses)
//         inp.trans_type = WRITE;
//         inp.wmask = 4'b1111;  // Write all bytes
//         std::randomize(rand_data);
//         inp.wdata = rand_data;
        
//         // Use different tags than Phase 1/2 to force misses
//         cacheline_num = test_num - 128;  // 0-63
//         index = cacheline_num[3:0];      // Sets 0-15
//         tag = {21'b0, cacheline_num[5:4]} + 23'd10;         // Tag 1-4 based on way number
        
//         // Construct address
//         inp.address = {tag, index, offset};
//         inp.expected_access = MISS;
        
//         // Generate random data for memory response
//         for (int i = 0; i < 8; i++) begin
//             logic [31:0] random_word;
//             std::randomize(random_word);
//             inp.dfp_rdata[i*32 +: 32] = random_word;
//         end
//     end
//     else if (test_num < 256) begin
//         // Phase 4: Read hits to cachelines from Phase 3
//         inp.trans_type = READ;
//         inp.rmask = 4'b1111;  // Read all bytes
        
//         // Access addresses from Phase 3
//         cacheline_num = test_num - 192;  // 0-63
//         index = cacheline_num[3:0];      // Sets 0-15
//         tag = {21'b0, cacheline_num[5:4]} + 23'd10;         // Tag 1-4 based on way number
        
//         // Construct address
//         inp.address = {tag, index, offset};
//         inp.expected_access = HIT;
        
//         // Not needed for hits
//         for (int i = 0; i < 8; i++) begin
//             inp.dfp_rdata[i*32 +: 32] = 32'h0;
//         end
//     end
    
//     return inp;
//     endfunction : generate_comprehensive_transaction

//     // Golden model simulation
//     function output_transaction_t golden_cache_do(input input_transaction_t inp);
//         output_transaction_t out;
//         logic [TAG_WIDTH-1:0] tag;
//         logic [INDEX_WIDTH-1:0] index;
//         logic [OFFSET_WIDTH-1:0] offset;
//         bit way_hit[NUM_WAYS];
//         logic [1:0] hit_way_idx;
//         logic [1:0] victim_way_idx;
//         bit cache_hit;
//         bit [31:0] aligned_rdata;
//         bit [2:0] word_offset;
        
//         // Initialize output
//         out = '{default:0};
        
//         // Extract address components
//         get_address_parts(inp.address, tag, index, offset);
//         word_offset = offset[4:2]; // Word within cacheline
        
//         // Check for hit
//         cache_hit = 1'b0;
//         for (int i = 0; i < NUM_WAYS; i++) begin
//             way_hit[i] = valid_golden_arrays[index][i] && (tag_golden_arrays[index][i] == tag);
//             if (way_hit[i]) begin
//                 cache_hit = 1'b1;
//                 hit_way_idx = i[1:0];
//             end
//         end
        
//         out.hit = cache_hit;
        
//         if (cache_hit) begin
//             // Update LRU on hit
//             case (hit_way_idx)
//                 2'd0: begin
//                     lru_golden_arrays[index][0] = 1'b1;  // Go right at the root
//                     lru_golden_arrays[index][1] = 1'b1;  // Go right at left subtree
//                 end
//                 2'd1: begin
//                     lru_golden_arrays[index][0] = 1'b1;  // Go right at the root
//                     lru_golden_arrays[index][1] = 1'b0;  // Go left at left subtree
//                 end
//                 2'd2: begin
//                     lru_golden_arrays[index][0] = 1'b0;  // Go left at the root
//                     lru_golden_arrays[index][2] = 1'b1;  // Go right at right subtree
//                 end
//                 2'd3: begin
//                     lru_golden_arrays[index][0] = 1'b0;  // Go left at the root
//                     lru_golden_arrays[index][2] = 1'b0;  // Go left at right subtree
//                 end
//             endcase
            
//             // Handle cache hit operations
//             if (inp.trans_type == READ) begin
//                 // Read hit - return data
//                 aligned_rdata = data_golden_arrays[index][hit_way_idx][(word_offset*32) +: 32];
//                 out.returned_data = aligned_rdata;
//             end
//             else begin
//                 // Write hit - update cacheline
//                 for (int i = 0; i < 4; i++) begin
//                     if (inp.wmask[i]) begin
//                         data_golden_arrays[index][hit_way_idx][(word_offset*32)+(i*8) +: 8] = inp.wdata[(i*8) +: 8];
//                     end
//                 end
//                 dirty_golden_arrays[index][hit_way_idx] = 1'b1;
//             end
            
//             out.ufp_response = 1'b1;
//         end
//         else begin
//             // Cache miss processing
            
//             // Determine victim way based on PLRU
//             if (lru_golden_arrays[index][0] == 1'b0) begin
//                 // Choose from ways 0,1
//                 victim_way_idx = {1'b0, lru_golden_arrays[index][1]};
//             end
//             else begin
//                 // Choose from ways 2,3
//                 victim_way_idx = {1'b1, lru_golden_arrays[index][2]};
//             end
            
//             // Check if victim is dirty and valid (needs writeback)
//             if (valid_golden_arrays[index][victim_way_idx] && dirty_golden_arrays[index][victim_way_idx]) begin
//                 out.caused_writeback = 1'b1;
//                 out.dfp_writeback_data = data_golden_arrays[index][victim_way_idx];
//                 out.dfp_write_address = {tag_golden_arrays[index][victim_way_idx], index, 5'b0};
//             end
            
//             // Allocate new cacheline
//             out.caused_allocate = 1'b1;
//             out.dfp_read_address = {tag, index, 5'b0};
            
//             // Update golden model state
//             tag_golden_arrays[index][victim_way_idx] = tag;
//             valid_golden_arrays[index][victim_way_idx] = 1'b1;
//             data_golden_arrays[index][victim_way_idx] = inp.dfp_rdata;
            
//             // If this was a write, modify the data and set dirty
//             if (inp.trans_type == WRITE) begin
//                 for (int i = 0; i < 4; i++) begin
//                     if (inp.wmask[i]) begin
//                         data_golden_arrays[index][victim_way_idx][(word_offset*32)+(i*8) +: 8] = inp.wdata[(i*8) +: 8];
//                     end
//                 end
//                 dirty_golden_arrays[index][victim_way_idx] = 1'b1;
//             end
//             else begin
//                 // Clean if just read
//                 dirty_golden_arrays[index][victim_way_idx] = 1'b0;
                
//                 // Extract read data from the allocated line
//                 aligned_rdata = data_golden_arrays[index][victim_way_idx][(word_offset*32) +: 32];
//                 out.returned_data = aligned_rdata;
//             end
            
//             // Update LRU after allocation
//             case (victim_way_idx)
//                 0: begin
//                     lru_golden_arrays[index][0] = 1'b1;  // Go right at the root
//                     lru_golden_arrays[index][1] = 1'b1;  // Go right at left subtree
//                 end
//                 1: begin
//                     lru_golden_arrays[index][0] = 1'b1;  // Go right at the root
//                     lru_golden_arrays[index][1] = 1'b0;  // Go left at left subtree
//                 end
//                 2: begin
//                     lru_golden_arrays[index][0] = 1'b0;  // Go left at the root
//                     lru_golden_arrays[index][2] = 1'b1;  // Go right at right subtree
//                 end
//                 3: begin
//                     lru_golden_arrays[index][0] = 1'b0;  // Go left at the root
//                     lru_golden_arrays[index][2] = 1'b0;  // Go left at right subtree
//                 end
//             endcase
//         end
        
//         return out;
//     endfunction : golden_cache_do

//     // Drive the DUT with input transaction and capture results
//     task drive_dut(input input_transaction_t inp, output output_transaction_t out);
//         // Initialize output
//         out = '{default:0};
//         transaction_complete = 1'b0;
        
//         // Drive inputs
//         ufp_addr = inp.address;
//         ufp_rmask = inp.rmask;
//         ufp_wmask = inp.wmask;
//         ufp_wdata = inp.wdata;

//         // technically wrong but doesn't matter because we don't do multiple outstanding requests
//         bmem_ready = '1;

        
//         // Wait for a clock edge
//         @(posedge clk);
        
//         // Fork to handle different possible outcomes
//         fork
//             // Handle cache hit
//             begin
//                 // Wait for a hit response
//                 @(posedge clk iff ufp_resp);
                
//                 out.hit = 1'b1;
//                 out.ufp_response = 1'b1;
                
//                 if (|inp.rmask) begin
//                     // Capture read data on hit
//                     out.returned_data = ufp_rdata;
//                 end

//                 if (!out.caused_allocate && !out.caused_writeback) begin
//                     out.hit = 1'b1;
//                 end

//                 transaction_complete = 1'b1;
//             end
            
//             // Handle cache miss - monitor for memory read
//             begin : dfp_read_branch

//                 @(posedge clk iff bmem_read);
                
//                 out.hit = 1'b0;
//                 out.caused_allocate = 1'b1;
//                 out.dfp_read_address = bmem_addr;
                
//                 // Provide memory response over four clock cycles
//                 bmem_raddr = out.dfp_read_address;
//                 bmem_rvalid = 1'b1;
//                 bmem_rdata = inp.dfp_rdata[63:0];
//                 @(posedge clk);
//                 bmem_rdata = inp.dfp_rdata[127:64];
//                 @(posedge clk);
//                 bmem_rdata = inp.dfp_rdata[191:128];
//                 @(posedge clk);
//                 bmem_rdata = inp.dfp_rdata[255:192];

                
//                 // Wait one cycle for DUT to process memory response
//                 @(posedge clk);
//                 bmem_rvalid = 1'b0;
                
//                 // Wait for UFP response
//                 //@(posedge clk iff ufp_resp);
//                 //out.ufp_response = 1'b1;
                
//                 //if (|inp.rmask) begin
//                     // Capture read data on miss+allocate
//                     //out.returned_data = ufp_rdata;
//                 //end

                
//             end
            
//             // Handle writeback before allocate
//             begin : dfp_write_branch
//                 @(posedge clk iff bmem_write);
                
//                 out.hit = 1'b0;
//                 out.caused_writeback = 1'b1;

//                 // Provide memory response
//                 // read writeback over four clock cycles
//                 out.dfp_write_address = bmem_addr;
//                 out.dfp_writeback_data[63:0] = bmem_wdata;
//                 @(posedge clk);
//                 out.dfp_writeback_data[127:64] = bmem_wdata;
//                 @(posedge clk);
//                 out.dfp_writeback_data[191:128] = bmem_wdata;
//                 @(posedge clk);
//                 out.dfp_writeback_data[255:192] = bmem_wdata;
                
//                 // Wait one cycle for DUT to process memory response
//                 @(posedge clk);
//                 bmem_rvalid = 1'b0;
                
//                 // Disable dfp_read_branch only if it's not an allocate
//                 // We'll be doing an allocate after writeback, so let
//                 // that branch continue
//             end
            
//             // Timeout if nothing happens
//             begin
//                 repeat(20) @(posedge clk);
//                 $error("Timeout waiting for DUT response");
//                 disable dfp_read_branch;
//                 disable dfp_write_branch;
//             end
//         join_any

//         if (!transaction_complete) begin
//             @(posedge clk iff ufp_resp);
            
//             out.ufp_response = 1'b1;
            
//             if (|inp.rmask) begin
//                 // Capture read data
//                 out.returned_data = ufp_rdata;
//             end
//         end

//         disable fork;
//         // Ensure we're ready for the next transaction
//         //repeat(1) @(posedge clk);
        
//     endtask : drive_dut

//     // Compare outputs from golden model and DUT
//     function bit compare_outputs(input_transaction_t inp, output_transaction_t golden_out, output_transaction_t dut_out);
//         bit mismatch;
//         mismatch = 1'b0;
        
//         // Compare hit/miss status
//         if (golden_out.hit != dut_out.hit) begin
//             $error("Hit mismatch: Golden=%0d, DUT=%0d", golden_out.hit, dut_out.hit);
//             mismatch = 1'b1;
//         end
        
//         // Compare returned data (if a read)
//         if (inp.trans_type == READ) begin
//             if (golden_out.returned_data != dut_out.returned_data) begin
//                 $error("Read data mismatch: Golden=0x%8h, DUT=0x%8h", golden_out.returned_data, dut_out.returned_data);
//                 mismatch = 1'b1;
//             end
//         end
        
//         // Compare allocation behavior
//         if (golden_out.caused_allocate != dut_out.caused_allocate) begin
//             $error("Allocate behavior mismatch: Golden=%0d, DUT=%0d", golden_out.caused_allocate, dut_out.caused_allocate);
//             mismatch = 1'b1;
//         end
        
//         // Compare writeback behavior
//         if (golden_out.caused_writeback != dut_out.caused_writeback) begin
//             $error("Writeback behavior mismatch: Golden=%0d, DUT=%0d", golden_out.caused_writeback, dut_out.caused_writeback);
//             mismatch = 1'b1;
//         end
        
//         // If there was an allocate, compare read address
//         if (golden_out.caused_allocate) begin
//             if (golden_out.dfp_read_address != dut_out.dfp_read_address) begin
//                 $error("DFP read address mismatch: Golden=0x%8h, DUT=0x%8h", golden_out.dfp_read_address, dut_out.dfp_read_address);
//                 mismatch = 1'b1;
//             end
//         end
        
//         // If there was a writeback, compare write address and data
//         if (golden_out.caused_writeback) begin
//             if (golden_out.dfp_write_address != dut_out.dfp_write_address) begin
//                 $error("DFP write address mismatch: Golden=0x%8h, DUT=0x%8h", golden_out.dfp_write_address, dut_out.dfp_write_address);
//                 mismatch = 1'b1;
//             end
            
//             if (golden_out.dfp_writeback_data != dut_out.dfp_writeback_data) begin
//                 $error("DFP writeback data mismatch: Golden=0x%8h, DUT=0x%8h", golden_out.dfp_writeback_data, dut_out.dfp_writeback_data);
//                 mismatch = 1'b1;
//             end
//         end
        
//         return !mismatch;
//     endfunction : compare_outputs

//     // Reset the DUT and golden model
//     task reset_cache();
//         // Reset DUT
//         rst = 1'b1;
//         ufp_addr = '0;
//         ufp_rmask = '0;
//         ufp_wmask = '0;
//         ufp_wdata = '0;
//         bmem_rdata = '0;
//         bmem_rvalid = '0;
        
//         repeat(5) @(posedge clk);
//         rst = 1'b0;
        
//         // Reset golden model state
//         for (int i = 0; i < NUM_SETS; i++) begin
//             for (int j = 0; j < NUM_WAYS; j++) begin
//                 data_golden_arrays[i][j] = '0;
//                 tag_golden_arrays[i][j] = '0;
//                 valid_golden_arrays[i][j] = '0;
//                 dirty_golden_arrays[i][j] = '0;
//             end
//             lru_golden_arrays[i] = '0;
//         end
        
//         repeat(2) @(posedge clk);
//     endtask : reset_cache

//     //---------------------------------------------------------------------------------
//     // Main initial block for test execution
//     //---------------------------------------------------------------------------------
//     initial begin
//         num_tests = 256;  // Number of tests to run
//         pass_count = 0;
        
//         // Get number of tests from command line if specified
//         if ($value$plusargs("NUM_TESTS=%d", num_tests)) begin
//             $display("Running %0d tests", num_tests);
//         end
        
//         // Reset everything
//         reset_cache();
        
//         // Run tests
//         for (int test_num = 0; test_num < num_tests; test_num++) begin
//             input_transaction_t inp;
//             output_transaction_t golden_out, dut_out;
            
//             // Generate input transaction
//             inp = generate_comprehensive_transaction(test_num);
            
//             // Run golden model
//             golden_out = golden_cache_do(inp);
            
//             // Drive DUT
//             drive_dut(inp, dut_out);
            
//             // Compare outputs
//             if (compare_outputs(inp, golden_out, dut_out)) begin
//                 pass_count++;
//                 $display("Test %0d: PASS", test_num);
//                 $display("Input transaction: addr=0x%8h, type=%s, acc=%s, rmask=0x%1h, wmask=0x%1h, wdata=0x%8h",
//                          inp.address,
//                          inp.trans_type.name(),
//                          inp.expected_access.name(),
//                          inp.rmask,
//                          inp.wmask,
//                          inp.wdata);
//                 $display("DUT o/p: hit=%1b, caused_dfp_write=%1b, caused_dfp_read=%1b, returned data=0x%8h, dfp_raddr=0x%8h, dfp_waddr=0x%8h",
//                          dut_out.hit,
//                          dut_out.caused_writeback,
//                          dut_out.caused_allocate,
//                          dut_out.returned_data,
//                          dut_out.dfp_read_address,
//                          dut_out.dfp_write_address);
//                 $display("Golden o/p: hit=%1b, caused_dfp_write=%1b, caused_dfp_read=%1b, returned data=0x%8h, dfp_raddr=0x%8h, dfp_waddr=0x%8h",
//                          golden_out.hit,
//                          golden_out.caused_writeback,
//                          golden_out.caused_allocate,
//                          golden_out.returned_data,
//                          golden_out.dfp_read_address,
//                          golden_out.dfp_write_address);
//                 $display("\n");
//             end else begin
//                 $display("Test %0d: FAIL", test_num);
//                 $display("Input transaction: addr=0x%8h, type=%s, acc=%s, rmask=0x%1h, wmask=0x%1h, wdata=0x%8h",
//                          inp.address,
//                          inp.trans_type.name(),
//                          inp.expected_access.name(),
//                          inp.rmask,
//                          inp.wmask,
//                          inp.wdata);
//                 $display("DUT o/p: hit=%1b, caused_dfp_write=%1b, caused_dfp_read=%1b, returned data=0x%8h, dfp_raddr=0x%8h, dfp_waddr=0x%8h",
//                          dut_out.hit,
//                          dut_out.caused_writeback,
//                          dut_out.caused_allocate,
//                          dut_out.returned_data,
//                          dut_out.dfp_read_address,
//                          dut_out.dfp_write_address);
//                 $display("Golden o/p: hit=%1b, caused_dfp_write=%1b, caused_dfp_read=%1b, returned data=0x%8h, dfp_raddr=0x%8h, dfp_waddr=0x%8h",
//                          golden_out.hit,
//                          golden_out.caused_writeback,
//                          golden_out.caused_allocate,
//                          golden_out.returned_data,
//                          golden_out.dfp_read_address,
//                          golden_out.dfp_write_address);
//                 $display("\n");
//             end
//         end
        
//         // Display final results
//         $display("\n--- Test Results ---");
//         $display("Passed: %0d / %0d tests (%.2f%%)",
//                  pass_count,
//                  num_tests,
//                  (pass_count * 100.0) / num_tests);
        
//         if (pass_count == num_tests) begin
//             $display("ALL TESTS PASSED!");
//         end else begin
//             $display("SOME TESTS FAILED!");
//         end
        
//         $finish;
//     end

// endmodule : cache_adaptor_tb