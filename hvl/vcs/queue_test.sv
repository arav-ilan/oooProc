// module queue_tb;

//     timeunit 1ps;
//     timeprecision 1ps;

//     int clock_half_period_ps;
//     initial begin
//         $value$plusargs("CLOCK_PERIOD_PS_ECE411=%d", clock_half_period_ps);
//         clock_half_period_ps = clock_half_period_ps / 2;
//     end

//     bit clk;
//     always #(clock_half_period_ps) clk = ~clk;
//     bit rst;

//     initial begin
//         $fsdbDumpfile("dump.fsdb");
//         if ($test$plusargs("NO_DUMP_ALL_ECE411")) begin
//             $fsdbDumpvars(0, dut, "+all");
//             $fsdbDumpoff();
//         end else begin
//             $fsdbDumpvars(0, "+all");
//         end
//         rst = 1'b1;
//         repeat (2) @(posedge clk);
//         rst <= 1'b0;
//     end

//     logic [31:0] wdata_in;
//     logic [31:0] rdata_out;
//     logic enqueue_in;
//     logic dequeue_in;
//     logic full_out;
//     logic empty_out;


//     task reset;
//         begin
//             clk = '0;
//             wdata_in = 'x;
//             enqueue_in = 1'b0;
//             dequeue_in = 1'b0;           
//             rst = 1'b1;
//             repeat (2) @ (posedge clk);
//             rst <= 1'b0;
//             repeat(1)@(posedge clk);
//         end
//     endtask;

// queue #(.DATA_WIDTH(32), .QUEUE_DEPTH(4)) dut(
//         .clk(clk),
//         .rst(rst), 
//         .enqueue(enqueue_in), // for now just push wha is coming from cache
//         .dequeue(dequeue_in),
//         .wdata(wdata_in),
//         .rdata(rdata_out),
//         .full(full_out), // if full then stall fetch
//         .empty(empty_out) // cannot give decode
// );


// task queue_task( input logic [31:0] write_data1, input logic enqueue, input logic dequeue);
//     begin
//         wdata_in = write_data1;
//         enqueue_in = enqueue;
//         dequeue_in = dequeue;
//         @ (posedge clk);
//         wdata_in = 'x;
//         enqueue_in = 1'b0;
//         dequeue_in = 1'b0;
//     end
// endtask

// task enqueue_test;
//     begin
//         queue_task( 32'hdeadbeef, 1'b1,  1'b0);
//         queue_task( 32'hecebeceb, 1'b1,  1'b0);
//         queue_task( 32'hbabebebe, 1'b1,  1'b0);
//     end
// endtask
// task dequeue_test;
//     begin
//         queue_task( 32'hdeadbeef, 1'b1,  1'b0);
//         queue_task( 32'hecebeceb, 1'b1,  1'b0);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//     end
// endtask
// task overflow_queue;
//     begin
//         queue_task( 32'haaaaaaaa, 1'b1,  1'b0);
//         queue_task( 32'hbbbbbbbb, 1'b1,  1'b0);   
//         queue_task( 32'hcccccccc, 1'b1,  1'b0);   
//         queue_task( 32'hdddddddd, 1'b1,  1'b0);   
//         queue_task( 32'heeeeeeee, 1'b1,  1'b0); 
//     end
// endtask
// task underflow_queue;
//     begin
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//     end
// endtask

// task  overflow_dequeue_overflow_queue;
//     begin
//         overflow_queue;
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task( 32'hffffffff, 1'b1,  1'b0);   
//         queue_task( 32'h11111111, 1'b1,  1'b0);   
//         queue_task( 32'h22222222, 1'b1,  1'b0); 
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);
//         queue_task('x, 1'b0,1'b1);           
//     end
// endtask 

// task  full_overflow_queue;
//     begin
//         overflow_queue;
//         underflow_queue;
//         overflow_queue;
//         underflow_queue;
//         overflow_queue;
//     end
// endtask 

// initial
// begin
//     reset;
//     // enqueue_test;
//     // dequeue_test;
//     // overflow_queue;
//     // underflow_queue;
//     //overflow_dequeue_overflow_queue;
//     full_overflow_queue;
//     $finish;
// end

// endmodule