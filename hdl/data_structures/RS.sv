module rs
import rv32i_types::*;
#(
   parameter                  DEPTH        = 4,
   parameter                  ROB_DEPTH    = 64,
   parameter                  NUM_CDB      = 3
)
(
   input    logic                                        clk,
   input    logic                                        rst,

   input    dispatch_signals_t                           dispatch_signals_in,
   input    logic             [$clog2(ROB_DEPTH)-1:0]    rob_idx_in,
   input    logic                                        us_valid, // is raised high when an instruction is coming in
   
   output   logic                                        valid,    // RS is currently outputting an instruction to dfp (functional unit)
   output   logic                                        ready,    // RS is ready for more instructionsfrom ufp (not full)

   input    logic                                        ds_ready, // comes from issue unit when instruction has been taken in

   output   dispatch_signals_t                           dispatch_signals_out,
   output   logic             [$clog2(ROB_DEPTH)-1:0]    rob_idx_out,
   input    logic                                        flush,

   // cdb signals
   input    cdb_signals_t                                cdb [NUM_CDB]
);

   localparam DEPTH_BITS = $clog2(DEPTH);

   //***********************************
   // reservation station entry struct
   //***********************************

   typedef struct packed {
      logic                            valid;
      logic   [$clog2(ROB_DEPTH)-1:0]  rob_idx;
      dispatch_signals_t               dispatch_signals;
   } rs_entry_t;


   rs_entry_t                       rs_entries [DEPTH];
   logic       [DEPTH_BITS:0]       tail;                // next empty slot in rs
   logic                            full;
   logic       [DEPTH_BITS-1:0]     issue_num;           // issue index number in the rs
   logic                            dispatch;
   logic                            issue;

   
   always_ff @(posedge clk) begin
      if (rst || flush) begin
         tail <= '0;
         foreach (rs_entries[i])
            rs_entries[i] <= '0;

      end else begin
         // integer i;

         // populate logic
         // TODO: will it ever try to issue when tail == 0? this will cause issue
         unique case ({dispatch, full, issue})
            3'b000: ;         // do nothing

            3'b001: begin     // issue only, just shift values 8F6E4E13
               for (integer unsigned i = 0; i < $unsigned(DEPTH - 1); i++) begin
                  if(i >= 32'(issue_num))
                     rs_entries[i] <= rs_entries[i + 1];
               end
               rs_entries[tail[DEPTH_BITS-1:0] - 1].valid <= '0;
               tail <= tail - DEPTH_BITS'(1);
            end

            3'b010: ;         // do nothing if full

            3'b011: begin     // issue while full, is the same as just issue but tail doesn't move
               for (integer unsigned i = 0; i < $unsigned(DEPTH - 1); i++)
                  if(i >= 32'(issue_num))
                     rs_entries[i] <= rs_entries[i + 1];
               rs_entries[DEPTH - 1].valid <= '0;
               tail <= tail - DEPTH_BITS'(1);
            end

            3'b100: begin     // dispatch only, just populate
               rs_entries[tail[DEPTH_BITS-1:0]].valid              <= '1;
               rs_entries[tail[DEPTH_BITS-1:0]].rob_idx            <= rob_idx_in;
               rs_entries[tail[DEPTH_BITS-1:0]].dispatch_signals   <= dispatch_signals_in;

               tail <= tail + DEPTH_BITS'(1);
            end

            3'b101: begin     // dispatch during an issue, need to populate at tail - 1 and shift everything, but tail doesn't move
               rs_entries[tail[DEPTH_BITS-1:0]-1].valid              <= '1;
               rs_entries[tail[DEPTH_BITS-1:0]-1].rob_idx            <= rob_idx_in;
               rs_entries[tail[DEPTH_BITS-1:0]-1].dispatch_signals   <= dispatch_signals_in;

               for (integer unsigned i = 0; i < $unsigned(DEPTH - 1); i++)
                  if(i >= 32'(issue_num) && i < (32'(tail) - 1))
                     rs_entries[i] <= rs_entries[i + 1];
            end

            3'b110: ;         // dispatch request during full, do nothing

            3'b111: begin     // issue and dispatch while full, insert AT tail, shift, tail doesn't move
               rs_entries[tail[DEPTH_BITS-1:0]].valid              <= '1;
               rs_entries[tail[DEPTH_BITS-1:0]].rob_idx            <= rob_idx_in;
               rs_entries[tail[DEPTH_BITS-1:0]].dispatch_signals   <= dispatch_signals_in;

               for (integer unsigned i = 0; i < $unsigned(DEPTH - 1); i++)
                  if(i >= 32'(issue_num) && i < $unsigned(DEPTH - 2))
                     rs_entries[i] <= rs_entries[i + 1];
            end
            default: begin
               
            end

         endcase

         // common data bus updating logic
         for(integer i = 0; i < NUM_CDB; i++)begin
            if (cdb[i].valid) begin
               foreach (rs_entries[j]) begin
                  if (rs_entries[j].valid) begin

                     if (!rs_entries[j].dispatch_signals.rs1_rdy && rs_entries[j].dispatch_signals.control_signals.use_rs1 &&
                           rs_entries[j].dispatch_signals.renamed_regs.rs1_s == cdb[i].rd_paddr) begin
                              if(issue && j > $signed(32'(issue_num)) && j > 0)
                                 rs_entries[j-1].dispatch_signals.rs1_rdy <= '1;
                              else
                                 rs_entries[j].dispatch_signals.rs1_rdy <= '1;
                        end

                     if (!rs_entries[j].dispatch_signals.rs2_rdy && rs_entries[j].dispatch_signals.control_signals.use_rs2 &&
                        rs_entries[j].dispatch_signals.renamed_regs.rs2_s  == cdb[i].rd_paddr) begin
                           if(issue && j > $signed(32'(issue_num)) && j > 0)
                              rs_entries[j-1].dispatch_signals.rs2_rdy <= '1;
                           else
                              rs_entries[j].dispatch_signals.rs2_rdy <= '1;
                     end
                  end
               end
            end            
         end


      end
   end

   // issue_ready logic
   logic                            issue_ready;
   logic       [DEPTH_BITS-1:0]     issue_ready_num;           // issue index number in the rs

   always_comb begin

      dispatch_signals_out = '0;
      rob_idx_out = '0;
      issue_ready = '0;

      issue_num = '0;

      foreach (rs_entries[i]) begin
         // the earliest entry that is ready to issue
         if(rs_entries[i].valid & ( ~rs_entries[i].dispatch_signals.control_signals.use_rs1 | rs_entries[i].dispatch_signals.rs1_rdy ) & ( ~rs_entries[i].dispatch_signals.control_signals.use_rs2 | rs_entries[i].dispatch_signals.rs2_rdy ) ) begin
            dispatch_signals_out = rs_entries[i].dispatch_signals;
            rob_idx_out = rs_entries[i].rob_idx;
            issue_ready = '1;

            issue_num = $unsigned(DEPTH_BITS'(i));
            break;
         end
      end

   end

   assign dispatch = us_valid & ready;
   assign full = (32'(tail) == DEPTH) & rs_entries[DEPTH-1].valid;
   assign issue = ds_ready & valid;

   assign ready = ~full;
   assign valid = issue_ready;

endmodule : rs