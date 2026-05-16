module freelist 
// import rv32i_types::*;
#(
   parameter               DATA_WIDTH     = 6,
   parameter               NUM_PHYS_REGS  = 64,
   parameter               NUM_BRANCHES   = 16    // Support for tracking up to 8 in-flight branches
)
(
    input   logic                       clk,
    input   logic                       rst,

    input   logic                       free_en,     // signal to enqueue into the FIFO
    input   logic                       alloc_en,    // signal to dequeue from FIFO

    input   logic [DATA_WIDTH - 1 : 0]  free_reg,    // data to be enqueued into the FIFO
    output  logic [DATA_WIDTH - 1 : 0]  alloc_reg,   // data to be dequeued from the FIFO

    output  logic                       alloc_valid, // Whether allocation was successful

    // For handling branch instructions
    input   logic                       branch_en,    // Signal when a branch is in rename stage
    output  logic   [3:0]               branch_id,    // ID of the branch (can track up to 8 branches)
    
    // For handling branch mispredictions
    input   logic                       mispredict_en, // Signal when a mispredicted branch commits
    input   logic   [3:0]               mispredict_id  // ID of the mispredicted branch
);
   localparam     PTR_WIDTH   =  $clog2(NUM_PHYS_REGS); // the pointer width needs to be 1 higher than the queue depth to indicate overflow

   logic   [PTR_WIDTH:0]         head, head_next;
   logic   [PTR_WIDTH:0]         tail;
   logic   [PTR_WIDTH:0]         branch_heads[NUM_BRANCHES]; // Store head pointers for branches
   logic   [3:0]                 next_branch_id;
   logic                         full;
   logic                         empty;
   logic   [DATA_WIDTH-1:0]      free_list[NUM_PHYS_REGS]; // here is our queue yay!

   always_ff @(posedge clk) begin
      if(rst) begin
         head <= '0;
         tail <= 7'd32;
         for (integer i = 0; i < NUM_PHYS_REGS - 32; i++) begin
            free_list[i] <= $unsigned(6'(i)) + 6'd32; // will have to make this 
         end
         // Initialize branch head storage
         for (integer i = 0; i < NUM_BRANCHES; i++) begin
            branch_heads[i] <= '0;
         end
         next_branch_id <= '0;
      end
      else begin
         // Save head pointer when a branch is in rename stage
         if (branch_en) begin
            branch_heads[next_branch_id] <= head_next;
            next_branch_id <= next_branch_id + 3'd1;
            // Wrap around
            if (next_branch_id == 4'b1111)
               next_branch_id <= '0;
         end
         
         // Handle mispredict rollback - restore head pointer
         head <= head_next;
         
         // Adding a free register to free list (enqueue)
         if (!full && free_en && (free_reg != 6'd0)) begin
            free_list[tail[PTR_WIDTH-1:0]] <= free_reg; // tail pointer indicates where to write in the queue
            tail <= tail + 1'b1; // increment tail
         end
      end
   end

   always_comb begin
      if (mispredict_en) begin
         head_next = branch_heads[mispredict_id];
         alloc_reg = '0;        // allocate was not valid bc there were no free registers
         alloc_valid = 1'b0;
      end else if (!empty && alloc_en && !mispredict_en) begin
         head_next = head + 7'd1; 
         alloc_reg = free_list[head[PTR_WIDTH-1:0]];
         alloc_valid = 1'b1;
      end else begin
         head_next = head;
         alloc_reg = '0;        // allocate was not valid bc there were no free registers
         alloc_valid = 1'b0;
      end
   end

   assign branch_id = next_branch_id;
   assign full = ((head[PTR_WIDTH] != tail[PTR_WIDTH]) && (head[PTR_WIDTH-1:0] == tail[PTR_WIDTH-1:0])); //MSB does not match
   assign empty = (head == tail); //everything matches!

endmodule : freelist