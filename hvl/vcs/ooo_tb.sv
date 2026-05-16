// module ooo_tb;

//     timeunit 1ps;
//     timeprecision 1ps;

//     import rv32i_types::*;
    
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


//     logic                               enable, rs1_rdy, rs2_rdy, use_rs1, use_rs2, rstation_full;
//     instr_types_e                       rs_select;
//     decode_signals_t                    decode_signals;
//     logic   [5:0]     rob_idx_in;

//     logic                               stall;
//     cdb_signals_t                       cdb1_signals;

//     logic [31:0] prf [0:127];

//     // Read ports (combinational)
//     logic   [6:0]   prf_rd_addr1;    // Physical register to read from (port 1)
//     logic   [6:0]   prf_rd_addr2;    // Physical register to read from (port 2)
//     logic   [6:0]   prf_rd_addr3;    // Physical register to read from (port 3)
//     logic   [6:0]   prf_rd_addr4;    // Physical register to read from (port 4)
//     logic   [6:0]   prf_rd_addr5;    // Physical register to read from (port 5)
//     logic   [6:0]   prf_rd_addr6;    // Physical register to read from (port 6)

//     logic   [31:0]  prf_rd_data1;    // Data read from port 1
//     logic   [31:0]  prf_rd_data2;    // Data read from port 2
//     logic   [31:0]  prf_rd_data3;    // Data read from port 3
//     logic   [31:0]  prf_rd_data4;    // Data read from port 4
//     logic   [31:0]  prf_rd_data5;    // Data read from port 5
//     logic   [31:0]  prf_rd_data6;    // Data read from port 6

//     task reset;
//         begin
//             clk = '0;

//             enable = '0;                // high if an instruction is currently being dispatched
//             rs_select = ALU;            // selects which RS to dispatch to
//             decode_signals = '0;        // all signals from decode for an instruction
//             rs1_rdy = 'x;               // if rs1 was ready alr
//             rs2_rdy = 'x;               // if rs2 was ready alr
//             use_rs1 = 'x;               // if instruction needs rs1
//             use_rs2 = 'x;               // if instruction needs rs2
//             rob_idx_in = 'x;            // rob index of instruction

//             prf_rd_data1 = 'x;    // Data read from port 1
//             prf_rd_data2 = 'x;    // Data read from port 2
//             prf_rd_data3 = 'x;    // Data read from port 3
//             prf_rd_data4 = 'x;    // Data read from port 4
//             prf_rd_data5 = 'x;    // Data read from port 5
//             prf_rd_data6 = 'x;    // Data read from port 6


//             rst = 1'b1;
//             repeat (2) @ (posedge clk);
//             rst <= 1'b0;
//             repeat(1)@(posedge clk);
//         end
//     endtask;

//     ooo dut (.*);


// task dispatch_instr (   input instr_types_e instr_type,
//                         input logic rs1_rdy_in,
//                         input logic rs2_rdy_in,
//                         input logic use_rs1_in,
//                         input logic use_rs2_in,
//                         input logic [5:0] rob_idx );
//     begin

//         enable = '1;                            // high if an instruction is currently being dispatched
//         rs_select = instr_type;                 // selects which RS to dispatch to
//         rs1_rdy = rs1_rdy_in;                   // if rs1 was ready alr
//         rs2_rdy = rs2_rdy_in;                   // if rs2 was ready alr
//         use_rs1 = use_rs1_in;                   // if instruction needs rs1
//         use_rs2 = use_rs2_in;                   // if instruction needs rs2
//         rob_idx_in = rob_idx;                   // rob index of instruction

//         prf_rd_data1 = 'x;    // Data read from port 1
//         prf_rd_data2 = 'x;    // Data read from port 2
//         prf_rd_data3 = 'x;    // Data read from port 3
//         prf_rd_data4 = 'x;    // Data read from port 4
//         prf_rd_data5 = 'x;    // Data read from port 5
//         prf_rd_data6 = 'x;    // Data read from port 6

//         @ (posedge clk);
//         enable = '0;
//     end
// endtask

// task set_decode_signals (
//         input logic   [31:0]  instr,
//         input logic   [31:0]  PC,
//         input logic   [31:0]  imm,
//         input logic   [4:0]   shamt,
//         input logic   [6:0]   rs1_s,//physical rename
//         input logic   [6:0]   rs2_s,//physical rename
//         input logic   [6:0]   rd_s, // decode -> arch rename -> phy
//         input logic   [6:0]   rd_s_old, 
//         input logic           reg_writeback,
//         input logic   [2:0]   aluop,
//         input logic   [2:0]   cmpop,
//         input logic   [2:0]   multdivop,
//         input logic           jump,
//         input logic           branch,
//         input logic           jalr,
//         input logic           mem_read,
//         input logic           mem_write,
//         input logic           cmp_in_mux_sel,
//         input logic   [1:0]   alu1_mux_sel,
//         input logic   [1:0]   alu2_mux_sel,
//         input logic   [1:0]   rd_v_mux_sel,
//         input logic   [3:0]   mem_rmask,
//         input logic   [3:0]   mem_wmask,
//         input logic   [2:0]   load_op,
//         input instr_types_e   instruction_type,       //instruction type
//         input logic           use_rs1,              //indicates the instruction uses rs1 operand
//         input logic           use_rs2,              // indicates the instruction uses rs2 operand
//         input logic           use_rd,
//         input rvfi_t          rvfi,
//         input logic           valid ) ;
//     begin
//         decode_signals.instr = instr;
//         decode_signals.PC = PC;
//         decode_signals.imm = imm; 
//         decode_signals.shamt = shamt; 
//         decode_signals.rs1_s = rs1_s; 
//         decode_signals.rs2_s = rs2_s; 
//         decode_signals.rd_s = rd_s; 
//         decode_signals.rd_s_old = rd_s_old;  
//         decode_signals.reg_writeback = reg_writeback; 
//         decode_signals.aluop = aluop; 
//         decode_signals.cmpop = cmpop; 
//         decode_signals.multdivop = multdivop; 
//         decode_signals.jump = jump; 
//         decode_signals.branch = branch; 
//         decode_signals.jalr = jalr; 
//         decode_signals.mem_read = mem_read; 
//         decode_signals.mem_write = mem_write; 
//         decode_signals.cmp_in_mux_sel = cmp_in_mux_sel; 
//         decode_signals.alu1_mux_sel = alu1_mux_sel; 
//         decode_signals.alu2_mux_sel = alu2_mux_sel; 
//         decode_signals.rd_v_mux_sel = rd_v_mux_sel; 
//         decode_signals.mem_rmask = mem_rmask; 
//         decode_signals.mem_wmask = mem_wmask; 
//         decode_signals.load_op = load_op;
//         decode_signals.instruction_type = instruction_type;
//         decode_signals.use_rs1 = use_rs1;
//         decode_signals.use_rs2 = use_rs2;
//         decode_signals.use_rd = use_rd;
//         decode_signals.rvfi = rvfi;
//         decode_signals.valid = valid;
//     end
// endtask

// // task add (  input   logic   [6:0]   rs1_s,
// //             input   logic   [6:0]   rs2_s,
// //             input   logic   [6:0]   rd_s,
// //             input   logic   [31:0]  PC)
// //     begin
// //         set_decode_signals (
// //             '0,
// //             PC,
// //             32'd5,
// //             '0,
// //             7'd3,               //physical rename
// //             7'd4,               //physical rename
// //             7'd5,               // decode -> arch rename -> phy
// //             7'd120, 
// //             '1,
// //             alu_op_add,
// //             '0,
// //             '0,
// //             '0,
// //             '0,
// //             '0,
// //             '0,
// //             '0,
// //             '0,
// //             rs1_out,
// //             rs2_out,
// //             alu_out,
// //             '0,
// //             '0,
// //             '0,
// //             ALU,       //instruction type
// //             '1,              //indicates the instruction uses rs1 operand
// //             '1,              // indicates the instruction uses rs2 operand
// //             '1,
// //             '0
// //             '1 ) ;

// //     end
// // endtask

// task addi (     input   logic   [6:0]   rs1_s,
//                 input   logic   [6:0]   rd_s,
//                 input   logic   [32:0]  imm,
//                 input   logic           rs1_rdy_in,
    
//                 input   logic   [31:0]  PC,
//                 input   logic   [5:0]   rob_idx);
//     begin
//         set_decode_signals (
//             '0,
//             PC,
//             imm,
//             '0,
//             rs1_s,               //physical rename
//             '0,               //physical rename
//             rd_s,               // decode -> arch rename -> phy
//             7'd120, 
//             '1,
//             alu_op_add,
//             '0,
//             '0,
//             '0,
//             '0,
//             '0,
//             '0,
//             '0,
//             '0,
//             rs1_out,
//             imm_out,
//             alu_out,
//             '0,
//             '0,
//             '0,
//             ALU,       //instruction type
//             rs1_rdy_in,              //indicates the instruction uses rs1 operand
//             '0,              // indicates the instruction uses rs2 operand
//             '1,
//             '0,
//             '1 ) ;
        

//             dispatch_instr (    ALU,
//                                 '1,
//                                 '1,
//                                 '1,
//                                 '0,
//                                 rob_idx );
//         end
// endtask

// task clear_prf;
//     begin
//           for (integer i = 0; i < 128; i++) begin
//             prf[i] = '0;
//         end
//     end
// endtask

// initial
// begin
//     reset;
//     clear_prf;

//     addi (     7'd4,
//                7'd3,
//                32'd20,
//                '1,
//                 32'haaaa0000,
//                 '0);
//     $finish;
// end

// endmodule