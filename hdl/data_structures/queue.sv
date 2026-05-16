module queue 
// import rv32i_types::*;
#(
   parameter               DATA_WIDTH     = 32,
   parameter               QUEUE_DEPTH    = 64
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,
    input   logic                       enqueue, // signal to enqueue into the FIFO
    input   logic                       dequeue, //signal to dequeue from FIFO
    input   logic [DATA_WIDTH - 1 : 0]  wdata, // data to be enqueued into the FIFO
    output  logic [DATA_WIDTH - 1 : 0]  rdata, // data to be dequeued from the FIFO
    output  logic                       full,
    output  logic                       empty
 );
   localparam     PTR_WIDTH   =  $clog2(QUEUE_DEPTH); // the pointer width is needs to be 1 higher than the queue depth to indicate overflow

   logic   [PTR_WIDTH:0]         head, head_next;
   logic   [PTR_WIDTH:0]         tail;
   logic   [DATA_WIDTH-1:0]      fifo_queue[QUEUE_DEPTH]; // here is our queue yay!

   always_ff @(posedge clk) begin
      if(rst | flush) begin
         tail <= '0;
         head <= '0;
         for (integer i = 0; i < QUEUE_DEPTH; i++) begin
            fifo_queue[i] <= '0; // will have to make this 
         end 
      end
      else begin
         // if enqueue signal is high and not full 
         if (!full && enqueue) begin
            fifo_queue[tail[PTR_WIDTH-1:0]] <= wdata; // tail pointer indicates where to write in the queue
            tail <= tail + 1'b1; // increment tail
         end
         if (!empty && dequeue)   begin
            head <= head + 1'b1;
      end
      end
   end


   assign   rdata = (head[PTR_WIDTH-1:0] ==0 && empty)? '0:fifo_queue[head[PTR_WIDTH-1:0]];
   assign   full = ((head[PTR_WIDTH] != tail[PTR_WIDTH]) && (head[PTR_WIDTH-1:0] == tail[PTR_WIDTH-1:0])); //MSB does not match
   assign   empty = (head == tail); //everything matches!


endmodule : queue