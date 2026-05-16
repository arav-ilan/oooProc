module ROB //copy from the queue but need to change
import rv32i_types::*;
#(
   parameter               QUEUE_DEPTH    = 64,
   parameter               NUM_CDB        = 4
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       enqueue, // signal to enqueue into the FIFO
    output   logic                      dequeue, //signal that FIFO is dequeuing
    input   rob_data_t                  wdata, // data to be enqueued into the FIFO
    output  rob_data_t                  rdata, // data to be dequeued from the FIFO
    output  logic                       full,
    output  logic                       empty, 

   // these are the port signals
    input   cdb_signals_t               cdb[NUM_CDB],


    output  logic                                     flush,
    output  logic        [31:0]                       mispredict_addr,
    output  logic        [3:0]                        mispredict_id, // to send to free list for rollback
    output  logic [$clog2(QUEUE_DEPTH)-1:0]           rob_id, //tail of rob output for dispatch
    output  logic [$clog2(QUEUE_DEPTH)-1:0]           rob_head_idx,
    output  logic        [63:0]                       commit_order

 );
   localparam     PTR_WIDTH   =  $clog2(QUEUE_DEPTH); // the pointer width is needs to be 1 higher than the queue depth to indicate overflow
   localparam     NUM_CDB_BIT_WIDTH = $clog2(NUM_CDB);
   
   logic   [PTR_WIDTH:0]         head;
   logic   [PTR_WIDTH:0]         tail;
   logic                         cdb_head_match;
   logic   [NUM_CDB_BIT_WIDTH-1:0] cdb_head_match_idx;
   logic        [63:0]           commit_order_next;
   rob_data_t            fifo_queue[QUEUE_DEPTH]; // here is our queue yay!

   // we need to pop from the rob ourselves when it is ready put that logic in
   assign rob_id  = tail[PTR_WIDTH-1:0];

   always_ff @(posedge clk) begin
      if(rst) begin
         commit_order <= '0;
      end
      if(rst || flush) begin
         head <= '0;
         tail <= '0;
         for (integer i = 0; i < QUEUE_DEPTH; i++) begin
            fifo_queue[i] <= '0; // will have to make this 
         end 
         if(flush) 
            commit_order <= commit_order_next;
      end else begin
         // dequeue and enqueue cases
         casez ({enqueue, dequeue, full, empty})
            // dequeue
            4'b01?0: begin
               head <= head + 1'b1;
               commit_order <= commit_order_next;
            end

            // enqueue
            4'b100?: begin
               fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
               tail <= tail + 1'b1;
            end

            // enqueue+dequeue from a non-empty queue that may or may not be full
            4'b11?0: begin
               head <= head + 1'b1;
               commit_order <= commit_order_next;
               fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata;
               tail <= tail + 1'b1;
            end

            // all other cases will not be reached/we should do nothing
            default: ;
         endcase

         // cdb writeback if no immediate dequeue
         foreach(cdb[i]) begin
            if (cdb[i].valid && !(PTR_WIDTH'(head) == cdb[i].rob_idx) && fifo_queue[cdb[i].rob_idx].valid == 1'b1) begin
               fifo_queue[cdb[i].rob_idx].commit_status <= 1'b1;
               fifo_queue[cdb[i].rob_idx].rvfi <= cdb[i].rvfi;
               fifo_queue[cdb[i].rob_idx].pc_wdata <= cdb[i].pc_wdata;
               fifo_queue[cdb[i].rob_idx].branch_result <= cdb[i].branch_result;
            end
         end
      end
   end

   always_comb begin
      cdb_head_match = '0;
      cdb_head_match_idx = '0;
      rdata = '0;
      commit_order_next = commit_order;
      flush = '0;
      mispredict_addr = '0; 
      mispredict_id   = '0;
      rdata.rvfi.final_valid = '0;

      foreach(cdb[i]) begin
         if (cdb[i].valid && PTR_WIDTH'(head) == cdb[i].rob_idx && fifo_queue[cdb[i].rob_idx].valid == 1'b1) begin
            cdb_head_match = '1;
            cdb_head_match_idx = $unsigned(NUM_CDB_BIT_WIDTH'(i));
            break;   // it's never possible for more than one cdb to match!
         end
      end
      if(dequeue) begin
         rdata = fifo_queue[head[PTR_WIDTH-1:0]];
         if(cdb_head_match) begin
            rdata.rvfi = cdb[cdb_head_match_idx].rvfi;
            rdata.pc_wdata = cdb[cdb_head_match_idx].pc_wdata;
         end
         if(rdata.branch_result != rdata.branch_pred || cdb[cdb_head_match_idx].branch_result != rdata.branch_pred) begin
            flush = '1;
            mispredict_addr = rdata.pc_wdata; // need to feed this in
            mispredict_id   = rdata.branch_id;
         end
         rdata.rvfi.final_valid = '1;
         rdata.rvfi.order = commit_order;
         commit_order_next = commit_order + 1;
      end
   end

   assign   dequeue = !empty & (cdb_head_match | (fifo_queue[head[PTR_WIDTH-1:0]].commit_status & fifo_queue[head[PTR_WIDTH-1:0]].valid));
   assign   full = ((head[PTR_WIDTH] != tail[PTR_WIDTH]) && (head[PTR_WIDTH-1:0] == tail[PTR_WIDTH-1:0])); //MSB does not match
   assign   empty = (head == tail); //everything matches!
   assign   rob_head_idx = (PTR_WIDTH)'(head);


endmodule : ROB