module prf
#(
   parameter                  NUM_READ_PORTS        = 6,
   parameter                  NUM_WRITE_PORTS       = 3
)
(
    input   logic           clk,
    input   logic           rst,
    
    // Write port
    input   logic           prf_we[NUM_WRITE_PORTS],             // Write enable
    input   logic   [5:0]   prf_wr_addr[NUM_WRITE_PORTS],        // Physical register to write to
    input   logic   [31:0]  prf_wr_data[NUM_WRITE_PORTS],        // Data to write
    input   logic           prf_wr_valid[NUM_WRITE_PORTS],       // Is the data valid?

    input logic [5:0] prf_temp_addr,
    input logic prf_temp_we,
    
    // Read ports (combinational)
    input   logic   [5:0]   prf_rd_data_addr[NUM_READ_PORTS-1:0],    // Physical register to read from for data
    output  logic   [31:0]  prf_rd_data     [NUM_READ_PORTS-1:0],    // Data read from ports

    input   logic   [5:0]   prf_rd_valid_addr[1:0],             // Physical register to read from for validity
    output  logic           prf_rd_valid    [1:0]               // Is the data from port valid?
);

    // Register storage: 64 registers of 32 bts each
    logic [31:0] data [63:0];
    // Valid bts for each register
    logic        valid [63:0];

    // Write logic: Synchronous write to register file
    always_ff @(posedge clk) begin
        if (rst) begin
            for(integer j = 0;j<NUM_WRITE_PORTS;j++) begin
                for (integer i = 0; i < 64; i++) begin
                    data[i] <= '0;
                    valid[i] <= (i < 32) ? 1'b1 : 1'b0;  // Initial architectural registers are valid
                end
            end
        end 
        else begin
            for(integer j = 0;j<NUM_WRITE_PORTS;j++) begin
                if (prf_we[j] && (prf_wr_addr[j] != 6'd0)) begin  // Register 0 is always 0 and always valid
                    data[prf_wr_addr[j]] <= prf_wr_data[j];
                    valid[prf_wr_addr[j]] <= prf_wr_valid[j];
                end
            end
            if (prf_temp_we && prf_temp_addr != 6'd0)
                valid[prf_temp_addr] <= 1'b0;
        end              
    end

    // Combinational read logic
    always_comb begin
        foreach( prf_rd_data_addr[i] )
            prf_rd_data[i] = (prf_rd_data_addr[i] == 6'd0) ? 32'd0 : data[prf_rd_data_addr[i]];

        foreach( prf_rd_valid_addr[i] ) begin
            prf_rd_valid[i] = (prf_rd_valid_addr[i] == 6'd0) ? 1'b1 : valid[prf_rd_valid_addr[i]];

            foreach(prf_we[j]) begin
                if(prf_we[j] && prf_wr_addr[j] == prf_rd_valid_addr[i])
                    prf_rd_valid[i] = '1;
            end
        end
    end


endmodule