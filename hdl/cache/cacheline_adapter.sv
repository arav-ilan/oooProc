module cacheline_adapter
import cache_types::*;
(
    input   logic           clk,
    input   logic           rst,

    // // cpu(cache) side signals, ufp -> upward facing port, interfaces with cache
    // input   logic   [31:0]  ufp_addr,
    // input   logic           ufp_read,
    // input   logic           ufp_write,
    // output  logic   [255:0] ufp_rdata,
    // input   logic   [255:0] ufp_wdata,
    // // output  logic           ufp_ready,
    // output  logic           ufp_resp

    input   o_cache_dfp_t   i_ufp,
    output  i_cache_dfp_t   o_ufp,

    // memory side signals, dfp -> downward facing port
    output  logic   [31:0]  dfp_addr,
    output  logic           dfp_read,
    output  logic           dfp_write,
    input   logic   [63:0]  dfp_rdata,
    input   logic   [31:0]  dfp_raddr,
    output  logic   [63:0]  dfp_wdata,
    input   logic           dfp_ready,
    input   logic           dfp_resp
);

    // get rid of sim warnings
    wire   unused;
    assign unused = |dfp_raddr;

    // initialize variables
    logic   [1:0]   writeCounter; // counts up from 0 to 3 every t*me
    logic   [1:0]   readCounter;// , readCounterNext; 
    logic           writeReq;
    logic           readResp;
    logic   [63:0]  ufp_rdata_reg [2:0];

    cacheline_adapter_state_e state, next_state;

    // state update
    always_ff @(posedge clk) begin
        if (rst)
            state <= REQUEST;
        else
            state <= next_state;
    end

    // counter updates
    always_ff @(posedge clk) begin
        if (rst || !writeReq)
            writeCounter <= '0;
        else
            writeCounter <= writeCounter+1'b1;

        if (rst || !readResp)
            readCounter <= '0;
        else begin
            readCounter <= readCounter+1'b1;
        end
        ufp_rdata_reg[readCounter] <= dfp_rdata;
    end

    // wire cache data requests directly through to dfp
    // this should be ok because the read/write signals in my cache don't stay high
    always_comb begin
        dfp_addr = i_ufp.addr;
        // readCounterNext = '0;
        // ufp_ready = dfp_ready;

        // if(dfp_resp)
            // readCounterNext = readCounter+2'b01;
    end

    // next state update
    always_comb begin
        // defaults
        dfp_read = '0;
        dfp_write = '0;
        o_ufp.rdata = 'x;
        o_ufp.resp = '0;

        dfp_wdata = 'x;
        
        next_state = REQUEST;

        writeReq = '0;
        readResp = '0;
        
        // TODO: will a memory request ever come in DURING a memory response? or while waiting for a mem response?
        case (state)
            REQUEST: begin
                // this state handles the full write requests, and makes read requests.

                if(dfp_ready) begin // requests are only accepted if dfp_ready (i guess dfp is always ready if no multiple requests are made)
                    if(i_ufp.write) begin
                        dfp_write = i_ufp.write;
                        writeReq = '1;

                        unique case (writeCounter)
                            2'b00: dfp_wdata = i_ufp.wdata[63:0];
                            2'b01: dfp_wdata = i_ufp.wdata[127:64];
                            2'b10: dfp_wdata = i_ufp.wdata[191:128];
                            2'b11: dfp_wdata = i_ufp.wdata[255:192];
                        endcase

                        if (writeCounter == 3) begin
                            o_ufp.resp = '1;
                            writeReq = '0;
                        end

                        next_state = REQUEST;
                    end

                    if(i_ufp.read) begin
                        dfp_read = i_ufp.read;
                        next_state = RESPONSE;
                    end
                end

            end

            RESPONSE: begin
                // this state waits for and includes the four response cycles during a mem read
                if(dfp_resp) begin
                    readResp = '1;
                    o_ufp.rdata = {dfp_rdata, ufp_rdata_reg[2], ufp_rdata_reg[1], ufp_rdata_reg[0]};

                    if (readCounter == 3) begin
                        o_ufp.resp = '1;
                        next_state = REQUEST;
                    end else next_state = RESPONSE;
                end else next_state = RESPONSE;
            end

            default: begin
            end
        endcase

    end

endmodule