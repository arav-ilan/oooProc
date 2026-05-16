module cache_arbiter
import cache_types::*;
(
    input                     clk,
    input                     rst,

    output                    ready,
    
    input   o_cache_dfp_t     o_icache,
    output  i_cache_dfp_t     i_icache,
    input   o_cache_dfp_t     o_dcache,
    output  i_cache_dfp_t     i_dcache,

    input   i_cache_dfp_t     o_adapter,
    output  o_cache_dfp_t     i_adapter
);

    logic waiting, waiting_line, request;

    // mem fetch takes priority!
    logic   icache_request, dcache_request;

    logic prefetch_valid;
    logic [31:0] prefetch_addr;  
    logic [31:0] last_icache_addr;
    logic prefetch_pending;
    logic prefetch_active;

    logic [31:0] prefetch_buf_addr;
    logic [255:0] prefetch_buf_data;
    logic        prefetch_buf_valid;

    logic [31:0] prefetch_issue_addr;

    logic icache_buf_hit;
    assign icache_buf_hit = prefetch_buf_valid && (o_icache.addr == prefetch_buf_addr);

    always_ff @(posedge clk) begin
        if (rst | (o_adapter.resp && !prefetch_active)) begin
            waiting <= '0;
            waiting_line <= '0;
        end else begin
            if (request & ~waiting) begin
                waiting <= '1;
                if (icache_request)
                    waiting_line <= '1;
                if (dcache_request)
                    waiting_line <= '0;
            end

            // Check if it's an icache read and there is a direct hit in the line buffer
            if (o_icache.read && icache_buf_hit && waiting) begin
                // Clear waiting if there's a hit in the buffer
                waiting <= 1'b0;
            end
        end
    end


    always_ff @(posedge clk) begin
        if (rst) begin
            prefetch_valid <= '0;
            prefetch_pending <= '0;
            prefetch_active <= '0;
            prefetch_buf_valid <= '0;
            prefetch_buf_addr <= '0;
        end else begin
            // Capture icache access and mark prefetch as pending
            if (o_icache.read && ~waiting && ~prefetch_pending && ~prefetch_active) begin
                last_icache_addr <= o_icache.addr;
                prefetch_addr <= o_icache.addr + 32; // next line
                prefetch_pending <= '1;
            end
            if (o_icache.read && icache_buf_hit && prefetch_active) begin
                prefetch_valid <= '0;
                prefetch_active <= '0;
            end
            // Prefetch starts only when pending, and both caches idle
            if (prefetch_pending && ~dcache_request && ~icache_request && ~waiting) begin
                prefetch_valid <= '1;
                prefetch_pending <= '0;
                prefetch_active <= '1;
                prefetch_issue_addr <= prefetch_addr; 
            end

            // Prefetch completes on adapter response
            if (prefetch_active && o_adapter.resp) begin
                prefetch_valid <= '0;
                prefetch_active <= '0;

                prefetch_buf_data <= o_adapter.rdata;
                prefetch_buf_addr <= prefetch_issue_addr;
                prefetch_buf_valid <= '1;
            end
        end
    end




    assign icache_request = o_icache.read || o_icache.write; // technically it should never write but still
    assign dcache_request = o_dcache.read || o_dcache.write;
    assign request = (dcache_request || icache_request) && !icache_buf_hit;
    assign ready = ~waiting;


    always_comb begin
        // Default values for the outputs
        i_adapter.addr = 'x;
        i_adapter.wdata = 'x;
        i_adapter.read = '0;
        i_adapter.write = '0;

        i_icache.rdata = 'x;
        i_icache.resp = '0;

        i_dcache.rdata = 'x;
        i_dcache.resp = '0;

        if (!prefetch_active) begin
            if(dcache_request & (~waiting | ~waiting_line)) begin
                i_dcache = o_adapter;
                i_adapter = o_dcache;
                i_icache = 'x;
                i_icache.resp = '0;
            end else if(icache_request & (~waiting | waiting_line)) begin
                if (icache_buf_hit) begin
                    // Serve directly from buffer
                    i_icache.rdata = prefetch_buf_data;
                    i_icache.resp = 1'b1;  // Respond with valid data
                    i_adapter = '0;
                end else begin
                    // Go to adapter if there's no hit
                    i_icache = o_adapter;
                    i_adapter = o_icache;
                end
                i_dcache = 'x;
                i_dcache.resp = '0;
            end
        end else if(prefetch_valid && ~waiting) begin
            // Issue prefetch request
            i_adapter.addr = prefetch_addr;
            i_adapter.read = 1'b1;
            i_adapter.write = 1'b0;

            i_icache = '0;
            i_dcache = '0;
        end

    end

endmodule