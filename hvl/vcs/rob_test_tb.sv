// module top_tb;

//   timeunit 1ps;
//   timeprecision 1ps;

//   localparam QUEUE_DEPTH = 64;

//   localparam rv32i_types::instr_types_t INT_OP_VAL  = rv32i_types::ALU;
//   localparam rv32i_types::instr_types_t MULT_OP_VAL = rv32i_types::MULTIPLIER;
//   localparam rv32i_types::instr_types_t DIV_OP_VAL  = rv32i_types::DIVIDER;
//   int clock_half_period_ps;
//   initial begin
//     $value$plusargs("CLOCK_PERIOD_PS_ECE411=%d", clock_half_period_ps);
//     clock_half_period_ps = clock_half_period_ps / 2;
//   end

//   bit clk;
//   always #(clock_half_period_ps) clk = ~clk;

//   bit rst;
//   initial begin
//     $fsdbDumpfile("dump.fsdb");
//     if ($test$plusargs("NO_DUMP_ALL_ECE411")) begin
//       $fsdbDumpvars(0, dut, "+all");
//       $fsdbDumpoff();
//     end else begin
//       $fsdbDumpvars(0, "+all");
//     end

//     rst = 1'b1;
//     repeat (2) @(posedge clk);
//     rst <= 1'b0;
//   end

//   rv32i_types::rob_data_t wdata;
//   rv32i_types::rob_data_t rdata;
//   logic enqueue;
//   logic full, empty;

//   rv32i_types::cdb_signals_t cdb;

//   logic [$clog2(QUEUE_DEPTH)-1:0] rob_id;

//   ROB #(.QUEUE_DEPTH(QUEUE_DEPTH))
//     dut (
//       .clk(clk),
//       .rst(rst),
//       .enqueue(enqueue),
//       .dequeue(), // driven internally by ROB
//       .wdata(wdata),
//       .rdata(rdata),
//       .full(full),
//       .empty(empty),
//       .cdb(cdb),
//       .rob_id(rob_id)
//     );

//   task reset_tb;
//     begin
//       clk = '0;
//       wdata   = 'x;
//       enqueue = 1'b0;
//       cdb = '{ valid: 1'b0, rob_idx: '0, rd_paddr: '0, rd_val: '0 };
//       rst = 1'b1;
//       repeat (2) @(posedge clk);
//       rst = 1'b0;
//       repeat (1) @(posedge clk);
//     end
//   endtask

//   task issue_instruction(
//     input rv32i_types::instr_types_t        instr_type,
//     input rv32i_types::rob_data_t         data_in
//   );
//     rv32i_types::rob_data_t temp;
//     begin
//       temp = data_in;
//       temp.instruction_type = instr_type;
//       temp.commit_status    = 1'b0;
//       temp.branch_pred     = 1'b0;
//       temp.branch_result   = 1'b0;

//       wdata   = temp;
//       enqueue = 1'b1;
//       @(posedge clk);
//       wdata   = 'x;
//       enqueue = 1'b0;
//     end
//   endtask
//   task simulate_cdb_commit(input int rob_index);
//     begin
//       cdb = '{ valid: 1'b1, rob_idx: rob_index, rd_paddr: '0, rd_val: '0 };
//       @(posedge clk);
//       cdb = '{ valid: 1'b0, rob_idx: '0, rd_paddr: '0, rd_val: '0 };
//     end
//   endtask

//   initial begin
//     reset_tb();

//     issue_instruction(INT_OP_VAL,
//       '{ rd_paddr: 7'd0, rd_addr: 5'd1, valid: 1'b1,
//          rob_id: 8'd0, instruction_type: rv32i_types::ALU, commit_status: 1'b0,
//          branch_pred: 1'b0, branch_result: 1'b0 } );

//     issue_instruction(MULT_OP_VAL,
//       '{ rd_paddr: 7'd0, rd_addr: 5'd2, valid: 1'b1,
//          rob_id: 8'd1, instruction_type: rv32i_types::MULTIPLIER, commit_status: 1'b0,
//          branch_pred: 1'b0, branch_result: 1'b0 } );

//     issue_instruction(DIV_OP_VAL,
//       '{ rd_paddr: 7'd0, rd_addr: 5'd3, valid: 1'b1,
//          rob_id: 8'd2, instruction_type: rv32i_types::DIVIDER, commit_status: 1'b0,
//          branch_pred: 1'b0, branch_result: 1'b0 } );

//     // Fork two processes:
//     // 1) Simulate out-of-order writebacks via the CDB.
//     // 2) Monitor when the ROB dequeues an instruction.
//     fork
//       begin : commit_thread
//         repeat (3) @(posedge clk);
//         simulate_cdb_commit(2);
//         repeat (3) @(posedge clk);
//         simulate_cdb_commit(0);
//         repeat (3) @(posedge clk);
//         simulate_cdb_commit(1);
//       end
//       begin : monitor_thread
//         forever begin
//           @(posedge clk);
//           if (dut.dequeue) begin
//             $display("Time %0t: ROB dequeued instruction with ROB-ID = %0d, data: %p",
//                      $time, rob_id, rdata);
//           end
//         end
//       end
//     join

//     repeat (5) @(posedge clk);
//     $finish;
//   end

// endmodule
