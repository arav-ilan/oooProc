module cache
import cache_types::*;
 (
    input   logic           clk,
    input   logic           rst,

    // cpu side signals, ufp -> upward facing port
    input   logic   [31:0]  ufp_addr,
    input   logic   [3:0]   ufp_rmask,
    input   logic   [3:0]   ufp_wmask,
    output  logic   [31:0]  ufp_rdata,
    input   logic   [31:0]  ufp_wdata,
    output  logic           ufp_resp,

    // memory side signals, dfp -> downward facing port
    input i_cache_dfp_t i_dfp,
    output o_cache_dfp_t o_dfp
);

    logic   [31:0]  dfp_addr;
    logic           dfp_read;
    logic           dfp_write;
    logic   [255:0] dfp_wdata;
    logic   [255:0] dfp_rdata;
    logic           dfp_resp;

    // Line buffer logic
    logic [255:0] line_buffer;
    logic [22:0] line_buffer_tag;
    logic [3:0] line_buffer_index;
    logic line_buffer_valid;
    logic [31:0] din_offset;
    logic [31:0] dout_offset;

    assign o_dfp.addr = dfp_addr;
    assign o_dfp.read = dfp_read;
    assign o_dfp.write = dfp_write;
    assign o_dfp.wdata = dfp_wdata;

    assign dfp_rdata = i_dfp.rdata;
    assign dfp_resp = i_dfp.resp;

    // ******************************
    // Cache parameters and constants
    // ******************************
    localparam  integer         NUM_WAYS    = 4;
    localparam  integer         NUM_SETS    = 16;
    localparam  integer         INDEX_WIDTH = 4;
    localparam  integer         TAG_WIDTH   = 23;
    localparam  integer         OFFSET_WIDTH = 5;
    
    // State definition
    typedef enum logic [1:0] {
        IDLE        = 2'b00,
        COMPARE     = 2'b01,
        ALLOCATE    = 2'b10,
        WRITEBACK   = 2'b11
    } cache_state_t;
    
    // ******************************
    // Registered UFP inputs
    // ******************************
    logic [31:0]  ufp_addr_reg;
    logic [3:0]   ufp_rmask_reg;
    logic [3:0]   ufp_wmask_reg;
    logic [31:0]  ufp_wdata_reg;
    logic         ufp_read_req, ufp_read_req_direct;
    logic         ufp_write_req, ufp_write_req_direct;
    
    // ******************************
    // Address breakdowns
    // ******************************
    logic [TAG_WIDTH-1:0]    addr_tag;
    logic [INDEX_WIDTH-1:0]  addr_index;
    logic [OFFSET_WIDTH-1:0] addr_offset;
    
    // Register file signal breakdowns (from registered UFP inputs)
    logic [TAG_WIDTH-1:0]    req_tag;
    logic [INDEX_WIDTH-1:0]  req_index;
    logic [OFFSET_WIDTH-1:0] req_offset;
    
    // ******************************
    // State machine signals
    // ******************************
    cache_state_t curr_state, next_state;
    
    // ******************************
    // Way selection signals
    // ******************************
    logic [NUM_WAYS-1:0]     way_hit;
    logic [NUM_WAYS-1:0]     way_valid;
    logic [NUM_WAYS-1:0]     way_dirty;
    logic [1:0]              hit_way;
    logic [1:0]              victim_way;   // Way to evict based on PLRU
    logic                    cache_hit;
    
    // ******************************
    // Data handling signals
    // ******************************
    logic [255:0]            way_rdata [NUM_WAYS];
    logic [31:0]             aligned_rdata;
    logic [255:0]            cacheline_wdata;
    logic [31:0]             mem_addr;
    
    // ******************************
    // Arrays control signals
    // ******************************
    logic                    data_csb [NUM_WAYS];
    logic                    data_web [NUM_WAYS];
    logic [31:0]             data_wmask [NUM_WAYS];
    logic [INDEX_WIDTH-1:0]  data_addr [NUM_WAYS];
    logic [255:0]            data_din [NUM_WAYS];
    
    logic                    tag_csb [NUM_WAYS];
    logic                    tag_web [NUM_WAYS];
    logic [INDEX_WIDTH-1:0]  tag_addr [NUM_WAYS];
    logic [TAG_WIDTH-1:0]    tag_din [NUM_WAYS];
    logic [TAG_WIDTH-1:0]    tag_dout [NUM_WAYS];

    logic                    valid_csb [NUM_WAYS];
    logic                    valid_web [NUM_WAYS];
    logic [INDEX_WIDTH-1:0]  valid_addr [NUM_WAYS];
    logic                    valid_din [NUM_WAYS];
    logic                    valid_dout [NUM_WAYS];
    
    logic                    dirty_csb [NUM_WAYS];
    logic                    dirty_web [NUM_WAYS];
    logic [INDEX_WIDTH-1:0]  dirty_addr [NUM_WAYS];
    logic                    dirty_din [NUM_WAYS];
    logic                    dirty_dout [NUM_WAYS];
    
    // ******************************
    // PLRU signals
    // ******************************
    logic                    lru_csb;
    logic                    lru_web;
    logic [INDEX_WIDTH-1:0]  lru_addr;
    logic [2:0]              lru_din;
    logic [2:0]              lru_dout;
    
    // ******************************
    // Connect the arrays
    // ******************************
    generate 
        for (genvar i = 0; i < NUM_WAYS; i++) begin : arrays
            mp_cache_data_array data_array (
                .clk0       (clk),
                .csb0       (data_csb[i]),
                .web0       (data_web[i]),
                .wmask0     (data_wmask[i]),
                .addr0      (data_addr[i]),
                .din0       (data_din[i]),
                .dout0      (way_rdata[i])
            );
            
            mp_cache_tag_array tag_array (
                .clk0       (clk),
                .csb0       (tag_csb[i]),
                .web0       (tag_web[i]),
                .addr0      (tag_addr[i]),
                .din0       (tag_din[i]),
                .dout0      (tag_dout[i])
            );
            
            sp_ff_array #(
                .S_INDEX    (INDEX_WIDTH),
                .WIDTH      (1)
            ) valid_array (
                .clk0       (clk),
                .rst0       (rst),
                .csb0       (valid_csb[i]),
                .web0       (valid_web[i]),
                .addr0      (valid_addr[i]),
                .din0       (valid_din[i]),
                .dout0      (valid_dout[i])
            );
            
            sp_ff_array #(
                .S_INDEX    (INDEX_WIDTH),
                .WIDTH      (1)
            ) dirty_array (
                .clk0       (clk),
                .rst0       (rst),
                .csb0       (dirty_csb[i]),
                .web0       (dirty_web[i]),
                .addr0      (dirty_addr[i]),
                .din0       (dirty_din[i]),
                .dout0      (dirty_dout[i])
            );
        end
    endgenerate
    
    // LRU array (3 bts needed for 4-way Tree-PLRU)
    sp_ff_array #(
        .S_INDEX    (INDEX_WIDTH),
        .WIDTH      (3)
    ) lru_array (
        .clk0       (clk),
        .rst0       (rst),
        .csb0       (lru_csb),
        .web0       (lru_web),
        .addr0      (lru_addr),
        .din0       (lru_din),
        .dout0      (lru_dout)
    );
    
    // ******************************
    // Address breakdowns
    // ******************************
    assign addr_tag = ufp_addr[31:9];
    assign addr_index = ufp_addr[8:5];
    assign addr_offset = ufp_addr[4:0];
    
    assign req_tag = ufp_addr_reg[31:9];
    assign req_index = ufp_addr_reg[8:5];
    assign req_offset = ufp_addr_reg[4:0];
    
    // Request type determination
    assign ufp_read_req = |ufp_rmask_reg;
    assign ufp_write_req = |ufp_wmask_reg;

    assign ufp_read_req_direct = |ufp_rmask;
    assign ufp_write_req_direct = |ufp_wmask;

    assign din_offset = 32'(ufp_addr_reg[4:0] & ~2'b11) << 3;
    
    // ******************************
    // Register UFP inputs
    // ******************************
    always_ff @(posedge clk) begin
        if (rst) begin
            ufp_addr_reg <= '0;
            ufp_rmask_reg <= '0;
            ufp_wmask_reg <= '0;
            ufp_wdata_reg <= '0;
        end else if (curr_state == IDLE || (curr_state == COMPARE && ufp_resp)) begin
            ufp_addr_reg <= ufp_addr;
            ufp_rmask_reg <= ufp_rmask;
            ufp_wmask_reg <= ufp_wmask;
            ufp_wdata_reg <= ufp_wdata;
        end
    end

    // line buffer masking
    logic [7:0] expanded_wmask;
    logic [255:0] original_rdata_word, shifted_mask, expanded_data, new_line_buffer;
    always_comb begin
        new_line_buffer = way_rdata[hit_way];
        expanded_wmask = {
            {2{ufp_wmask_reg[3]}}, 
            {2{ufp_wmask_reg[2]}}, 
            {2{ufp_wmask_reg[1]}}, 
            {2{ufp_wmask_reg[0]}}     };

        // sorry lol
        if(expanded_wmask[0]) new_line_buffer[din_offset+:4] = ufp_wdata_reg[3:0];
        if(expanded_wmask[1]) new_line_buffer[din_offset+4+:4]  = ufp_wdata_reg[7:4];
        if(expanded_wmask[2]) new_line_buffer[din_offset+8+:4]  = ufp_wdata_reg[11:8];
        if(expanded_wmask[3]) new_line_buffer[din_offset+12+:4] = ufp_wdata_reg[15:12];
        if(expanded_wmask[4]) new_line_buffer[din_offset+16+:4] = ufp_wdata_reg[19:16];
        if(expanded_wmask[5]) new_line_buffer[din_offset+20+:4] = ufp_wdata_reg[23:20];
        if(expanded_wmask[6]) new_line_buffer[din_offset+24+:4] = ufp_wdata_reg[27:24];
        if(expanded_wmask[7]) new_line_buffer[din_offset+28+:4] = ufp_wdata_reg[31:28];
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            line_buffer <= 'x;
            line_buffer_tag <= 'x;
            line_buffer_index <= 'x;
            line_buffer_valid <= '0;
        end else if (curr_state == COMPARE && (cache_hit)) begin

            // if it's line buffer miss but a cache hit, we have to invalidate the line buffer if write hit
            // because a write hit doesn't provide us with the cache line to fill in line buffer
            if( ufp_write_req ) begin
                if (tag_dout[hit_way] != line_buffer_tag | ufp_addr_reg[8:5] != line_buffer_index) // line buffer miss
                    line_buffer_valid <= '0;
                else begin
                    // if line buffer hit, we need to get the current output then rewrite it
                    line_buffer_valid <= line_buffer_valid; // even if it's a write hit if it's invalid keep it invalid
                    line_buffer <= new_line_buffer;
                    line_buffer_tag <= tag_dout[hit_way];
                    line_buffer_index <= ufp_addr_reg[8:5];
                end
            end

            if( ufp_read_req ) begin
                line_buffer_valid <= '1; // only a cache read hit can validate the line buffer
                line_buffer <= way_rdata[hit_way];
                line_buffer_tag <= tag_dout[hit_way];
                line_buffer_index <= ufp_addr_reg[8:5];
            end

        end
    end
    
    // ******************************
    // State machine
    // ******************************
    always_ff @(posedge clk) begin
        if (rst) begin
            curr_state <= IDLE;
        end else begin
            curr_state <= next_state;
        end
    end
    
    always_comb begin
        next_state = curr_state;
        
        unique case (curr_state)
            IDLE: begin
                if (|ufp_rmask || |ufp_wmask) begin
                    if (|ufp_rmask && line_buffer_valid && (ufp_addr[31:9] == line_buffer_tag) && (line_buffer_index == ufp_addr[8:5])) begin
                    next_state = IDLE;
                    end else begin
                    next_state = COMPARE;
                    end
                end
            end
            
            COMPARE: begin
                if (cache_hit) begin
                    next_state = IDLE;
                end else if (way_dirty[victim_way]) begin
                    next_state = WRITEBACK;
                end else begin
                    next_state = ALLOCATE;
                end
            end
            
            ALLOCATE: begin
                if (dfp_resp) begin
                    next_state = IDLE;
                end
            end
            
            WRITEBACK: begin
                if (dfp_resp) begin
                    next_state = ALLOCATE;
                end
            end
            
            default: next_state = IDLE;
        endcase
    end
    
    // ******************************
    // Way selection logic
    // ******************************
    always_comb begin
        for (integer i = 0; i < NUM_WAYS; i++) begin
            way_hit[i] = valid_dout[i] && (tag_dout[i] == req_tag);
            way_valid[i] = valid_dout[i];
            way_dirty[i] = dirty_dout[i] & valid_dout[i];
        end
        
        cache_hit = |way_hit;
        
        // Convert one-hot to binary for hit_way
        hit_way = '0;
        if (way_hit[1]) hit_way[0] = 1'b1;
        if (way_hit[2]) hit_way[1] = 1'b1;
        if (way_hit[3]) begin
            hit_way[1] = 1'b1;
            hit_way[0] = 1'b1;
        end
    end
    
    // ******************************
    // PLRU victim selection 
    // Tree-PLRU for 4-way cache
    // ******************************
    always_comb begin
        // PLRU victim calculation
        // For 4-way, we use a 3-bt state:
        // bt 0: 0 = left(ways 0,1), 1 = right(ways 2,3)
        // bt 1: 0 = left of left(way 0), 1 = right of left(way 1)
        // bt 2: 0 = left of right(way 2), 1 = right of right(way 3)
        
        // Select victim way based on PLRU bts
        if (lru_dout[0] == 1'b0) begin
            // Choose from ways 0,1
            victim_way = {1'b0, lru_dout[1]};
        end else begin
            // Choose from ways 2,3
            victim_way = {1'b1, lru_dout[2]};
        end
    end
    
    // PLRU update logic
    always_comb begin
        // Default: preserve existing state
        lru_din = lru_dout;
        
        if (cache_hit) begin
            // Update PLRU tree based on accessed way
            unique case (hit_way)
                2'b00: begin  // Way 0 accessed
                    lru_din[0] = 1'b1;  // Go right at the root
                    lru_din[1] = 1'b1;  // Go right at left subtree
                end
                2'b01: begin  // Way 1 accessed
                    lru_din[0] = 1'b1;  // Go right at the root
                    lru_din[1] = 1'b0;  // Go left at left subtree
                end
                2'b10: begin  // Way 2 accessed
                    lru_din[0] = 1'b0;  // Go left at the root
                    lru_din[2] = 1'b1;  // Go right at right subtree
                end
                2'b11: begin  // Way 3 accessed
                    lru_din[0] = 1'b0;  // Go left at the root
                    lru_din[2] = 1'b0;  // Go left at right subtree
                end
            endcase
        end
    end
    
    // ******************************
    // Data alignment for reads/writes
    // ******************************
    always_comb begin
        // Extract the word from cacheline based on offset
        logic [2:0] word_offset;
        word_offset = req_offset[4:2];  // which word within cacheline
        
        unique case (hit_way)
            2'b00: aligned_rdata = way_rdata[0][(word_offset*32) +: 32];
            2'b01: aligned_rdata = way_rdata[1][(word_offset*32) +: 32];
            2'b10: aligned_rdata = way_rdata[2][(word_offset*32) +: 32];
            2'b11: aligned_rdata = way_rdata[3][(word_offset*32) +: 32];
        endcase
        
        // Prepare cacheline for write
        cacheline_wdata = '0;
        
        if (curr_state == COMPARE && cache_hit && ufp_write_req) begin
            // On hit, get the current data from the way being modified
            unique case (hit_way)
                2'b00: cacheline_wdata = way_rdata[0];
                2'b01: cacheline_wdata = way_rdata[1];
                2'b10: cacheline_wdata = way_rdata[2];
                2'b11: cacheline_wdata = way_rdata[3];
            endcase
            
            // Update only byts that need to be written
            for (integer unsigned i = 0; i < 4; i++) begin
                if (ufp_wmask_reg[i]) begin
                    cacheline_wdata[(word_offset*32)+(i*8) +: 8] = ufp_wdata_reg[(i*8) +: 8];
                end
            end
        end else if (curr_state == ALLOCATE) begin
            // On allocate, only use the data from memory without CPU modifications
            cacheline_wdata = dfp_rdata;
        end
    end
    
    // ******************************
    // Generate wmask for data array
    // ******************************
    logic [1:0] temp1;
    always_comb begin
        for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
            data_wmask[i] = '0;
            if (curr_state == COMPARE && cache_hit && ufp_write_req && ({30'b0, hit_way} == i)) begin
                // On write hit, set mask for byts to modify
                logic [2:0] word_offset;
                word_offset = req_offset[4:2];
                
                for (integer unsigned j = 0; j < 4; j++) begin
                    if (ufp_wmask_reg[j]) begin
                        data_wmask[i][word_offset*4 + j] = 1'b1;
                    end
                end
            end else if (curr_state == ALLOCATE && ({30'b0, victim_way} == i)) begin
                // On allocate, update entire cacheline
                data_wmask[i] = '1;
            end
        end
    end
    
    // ******************************
    // Memory integeregererface
    // ******************************
    always_comb begin
        // Address for memory access (always aligned to cacheline boundary)
        mem_addr = {req_tag, req_index, 5'b0};
        
        dfp_addr = '0;
        dfp_read = 1'b0;
        dfp_write = 1'b0;
        dfp_wdata = '0;
        
        if (curr_state == ALLOCATE) begin
            // Read from memory
            dfp_addr = mem_addr;
            dfp_read = 1'b1;
        end else if (curr_state == WRITEBACK) begin
            // Write dirty cacheline back to memory
            dfp_addr = {tag_dout[victim_way], req_index, 5'b0};
            dfp_write = 1'b1;
            dfp_wdata = way_rdata[victim_way];
        end
    end
    
    // ******************************
    // Array control signals
    // ******************************
    always_comb begin
        // Default values
        for (integer i = 0; i < NUM_WAYS; i++) begin
            // Data array
            data_csb[i] = 1'b1;  // Disabled by default
            data_web[i] = 1'b1;  // Read by default
            data_addr[i] = req_index;
            data_din[i] = cacheline_wdata;
            
            // Tag array
            tag_csb[i] = 1'b1;   // Disabled by default
            tag_web[i] = 1'b1;   // Read by default
            tag_addr[i] = req_index;
            tag_din[i] = req_tag;
            
            // Valid array
            valid_csb[i] = 1'b1; // Disabled by default
            valid_web[i] = 1'b1; // Read by default
            valid_addr[i] = req_index;
            valid_din[i] = 1'b1; // Always set to valid when written
            
            // Dirty array
            dirty_csb[i] = 1'b1; // Disabled by default
            dirty_web[i] = 1'b1; // Read by default
            dirty_addr[i] = req_index;
            dirty_din[i] = ufp_write_req; // Set to dirty if write
        end
        
        // LRU array
        lru_csb = 1'b1;          // Disabled by default
        lru_web = 1'b1;          // Read by default
        lru_addr = req_index;
        
        // State-specific controls
        unique case (curr_state)
            IDLE: begin
                // In IDLE, use direct UFP inputs for array access when there's a new request
                if (ufp_read_req_direct || ufp_write_req_direct) begin
                    if (!(ufp_read_req_direct && line_buffer_valid && (ufp_addr[31:9] == line_buffer_tag) && (line_buffer_index == ufp_addr[8:5]))) begin
                    // Enable tag/valid arrays using direct UFP address
                    for (integer i = 0; i < NUM_WAYS; i++) begin
                        tag_csb[i] = 1'b0;
                        tag_addr[i] = addr_index;  // Use direct ufp_addr
                        
                        valid_csb[i] = 1'b0;
                        valid_addr[i] = addr_index;  // Use direct ufp_addr
                        
                        dirty_csb[i] = 1'b0;
                        dirty_addr[i] = addr_index;  // Use direct ufp_addr
                        
                        // For read hits, pre-load the data arrays
                        if (ufp_read_req_direct) begin
                            data_csb[i] = 1'b0;
                            data_addr[i] = addr_index;  // Use direct ufp_addr
                        end
                    end
                    
                    lru_csb = 1'b0;
                    lru_addr = addr_index;  // Use direct ufp_addr

                    end
                end
            end
            
            COMPARE: begin
                // Enable data arrays for read
                for (integer i = 0; i < NUM_WAYS; i++) begin
                    data_csb[i] = 1'b0;
                end
                
                if (cache_hit) begin
                    // On hit, write data if needed
                    if (ufp_write_req) begin
                        data_web[hit_way] = 1'b0;
                        dirty_csb[hit_way] = 1'b0;
                        dirty_web[hit_way] = 1'b0;
                    end
                    
                    // Update LRU state
                    lru_csb = 1'b0;
                    lru_web = 1'b0;
                end
            end
            
            ALLOCATE: begin
                if (dfp_resp) begin
                    // Write allocate new cacheline
                    data_csb[victim_way] = 1'b0;
                    data_web[victim_way] = 1'b0;
                    
                    // Update tag and valid
                    tag_csb[victim_way] = 1'b0;
                    tag_web[victim_way] = 1'b0;
                    valid_csb[victim_way] = 1'b0;
                    valid_web[victim_way] = 1'b0;
                    
                    // Set dirty bt to 0 (clean) since we're just loading from memory
                    dirty_csb[victim_way] = 1'b0;
                    dirty_web[victim_way] = 1'b0;
                    dirty_din[victim_way] = 1'b0; // Explicitly set to clean
                end
            end
            
            WRITEBACK: begin
                // No array access needed during writeback
                // Data is read in COMPARE state and held
            end

            default: begin end
        endcase
    end
    
    // ******************************
    // Response logic
    // ******************************
    always_comb begin
        ufp_resp = 1'b0;
        ufp_rdata = '0;
        dout_offset = '0;
        if (curr_state == IDLE && |ufp_rmask && line_buffer_valid && (ufp_addr[31:9] == line_buffer_tag) && (line_buffer_index == ufp_addr[8:5])) begin
            dout_offset = 32'(ufp_addr[4:0]) << 3;
            ufp_rdata = line_buffer[dout_offset +: 32]; // dout is 32 bytes (256 bits)
            ufp_resp = '1;
        end
        else if (curr_state == COMPARE && cache_hit) begin
            ufp_resp = 1'b1;
            
            // Provide read data if needed
            if (ufp_read_req) begin
                ufp_rdata = aligned_rdata;
            end
        end
    end

endmodule
