module PCSB
import rv32i_types::*;
import lsq_types::*;
#(
    parameter                ROB_DEPTH = 64,
    parameter                PCSB_DEPTH = 2
)
(
    input   logic           clk,
    input   logic           rst,

    input   logic           us_valid,

    output  logic           valid,
    input   logic           ds_ready,

    // input/output to store
    input   logic   [31:0]  store_addr,
    input   logic   [3:0]   store_wmask,
    input   logic   [31:0]  store_wdata,
    output  logic           store_resp,

    // input/output to load
    input   logic           load_valid,
    input   logic   [31:0]  load_addr,
    input   logic   [3:0]   load_rmask,
    output  logic           pcsb_hit,

    // input/output to memory
    output  logic           load_request,
    output  logic   [31:0]  load_rdata,
    output  logic   [31:0]  dmem_addr,
    output  logic   [3:0]   dmem_wmask,
    output  logic   [31:0]  dmem_wdata,
    input   logic           dmem_resp

);

    localparam      PTR_WIDTH           =  $clog2(PCSB_DEPTH);      // the pointer width is needs to be 1 higher than the buffer depth to indicate overflow
    localparam      PCSB_DEPTH_BITS     =  $clog2(PCSB_DEPTH) - 1;

    logic   [PTR_WIDTH:0]        head;
    logic   [PTR_WIDTH:0]        tail;
    pcsb_entry_t                 fifo_queue[PCSB_DEPTH]; // here is our buffer yay!

    logic       [PTR_WIDTH:0]       coalesce_index, waiting_index, num_entries;
    logic                           full, empty, enqueue, dequeue;
    logic                           coalesce, issue;
    pcsb_entry_t                    wdata, rdata;

    logic [31:0] wmask_expanded, coalesced_data;

    always_ff @(posedge clk) begin
        if(rst) begin
            head <= '0;
            tail <= '0;
            for (integer i = 0; i < PCSB_DEPTH; i++)
                fifo_queue[i] <= '0;
        end else begin

            casez ({enqueue, dequeue, full, empty})
                // dequeue
                4'b01?0: begin
                    head <= head + 1'b1;
                end

                // enqueue
                4'b100?: begin
                    fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
                    tail <= tail + 1'b1;
                end

                // enqueue+dequeue from a non-empty queue that may or may not be full
                4'b11?0: begin
                    fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
                    head <= head + 1'b1;
                    tail <= tail + 1'b1;
                end

                // all other cases will not be reached/we should do nothing
                default: ;
            endcase

            if(coalesce) begin
                fifo_queue[coalesce_index].mem_wmask <= fifo_queue[coalesce_index].mem_wmask | store_wmask;
                fifo_queue[coalesce_index].mem_wdata <= coalesced_data;
            end
        end
    end

    always_ff @( posedge clk ) begin
        if(rst | dmem_resp) begin
            waiting_index <= { 1'b1, {(PTR_WIDTH){1'b0}} };
        end else begin
            if (issue) begin
                waiting_index <= head;
            end
        end
    end

    always_comb begin
        wdata.mem_addr  = store_addr;
        wdata.mem_wmask = store_wmask;
        wdata.mem_wdata = store_wdata;

        dmem_addr   = rdata.mem_addr;
        dmem_wmask  = rdata.mem_wmask;
        dmem_wdata  = rdata.mem_wdata;
    end

    // load forwarding logic
    always_comb begin
        pcsb_hit = '0;
        load_request = '0;
        load_rdata = 'x;

        for (integer j = 0; j < PCSB_DEPTH; j++) begin
            // load will need to get the youngest store's data
            integer i;
            i = $signed((head[PTR_WIDTH-1:0] + $unsigned(j)) & ($unsigned(PCSB_DEPTH - 1)));
            if(load_valid) begin
                if( load_addr == fifo_queue[i].mem_addr & ((load_rmask & fifo_queue[i].mem_wmask) == load_rmask) & $unsigned((PTR_WIDTH+1)'(j)) < num_entries) begin
                    load_rdata = fifo_queue[i].mem_wdata;
                    pcsb_hit = '1;
                end
            end
        end

        // however, load cannot be forwarded if mask doesn't match both but both stores are still in the pcsb
        if(load_valid & ~pcsb_hit) begin
            load_request = '1;
            for (integer j = 0; j < PCSB_DEPTH; j++) begin
                integer i;
                i = $signed((head[PTR_WIDTH-1:0] + $unsigned(j)) & ($unsigned(PCSB_DEPTH - 1)));
                if(load_addr == fifo_queue[i].mem_addr & ($unsigned((PTR_WIDTH+1)'(j)) < num_entries)) load_request = '0;
            end
        end
    end


    // store coalescing combinational logic
    always_comb begin
        coalesce = '0;
        coalesce_index = 'x;

        for (integer j = 0; j < PCSB_DEPTH; j++) begin
            if($unsigned((PTR_WIDTH+1)'(j)) < num_entries) begin
                integer i;
                i = $signed((head[PTR_WIDTH-1:0] + $unsigned(j)) & ($unsigned(PCSB_DEPTH - 1)));
                // if a request comes in, check first if it needs to be coalesced
                if(~full & us_valid & store_addr == fifo_queue[i].mem_addr) begin
                    if($unsigned((PTR_WIDTH)'(i)) != (PTR_WIDTH)'(waiting_index)) begin
                        coalesce = '1;
                        coalesce_index = $unsigned((PTR_WIDTH+1)'(i));
                    end
                end
            end
        end
    end

    assign  wmask_expanded =    {8{store_wmask[3]}} << 24 |
                                {8{store_wmask[2]}} << 16 |
                                {8{store_wmask[1]}} << 8  |
                                {8{store_wmask[0]}};
    assign  coalesced_data = (fifo_queue[coalesce_index].mem_wdata & ~wmask_expanded) |
                            (store_wdata & wmask_expanded);

    assign  rdata = fifo_queue[head[PTR_WIDTH-1:0]];

    assign  enqueue = ~full & us_valid & ~coalesce;
    assign  num_entries = (tail >= head) ? (tail - head) : ($unsigned((PTR_WIDTH)'(PCSB_DEPTH)) - (head - tail));
    assign  store_resp = enqueue | coalesce;
    assign  issue = valid & ds_ready;

    assign  dequeue = dmem_resp;

    assign  full  = ((head[PTR_WIDTH] != tail[PTR_WIDTH]) && (head[PTR_WIDTH-1:0] == tail[PTR_WIDTH-1:0])); //MSB does not match
    assign  empty = (head == tail); //everything matches!

    assign  valid = ~empty & (coalesce ? coalesce_index[PTR_WIDTH-1:0] != head[PTR_WIDTH-1:0] : '1);

endmodule