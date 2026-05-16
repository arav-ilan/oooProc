ooo_test.s:
.align 4
.section .text
.globl _start
_start:

# initialize
li x1, 10
li x2, 20
li x5, 50
li x6, 60
li x8, 21
li x9, 28
li x11, 8
li x12, 4
li x14, 3
li x15, 1

nop
nop
nop
nop
nop
nop

# this should take many cycles
# if this writes back to the ROB after the following instructions, you get credit for CP2
mul x3, x1, x2

# these instructions should  resolve before the multiply
add x4, x5, x6
xor x7, x8, x9
sll x10, x11, x12
and x13, x14, x15

# memory section
lui x1, 0xCCCCC         # x1 = 0xccccc000 loads lowest valid mem address into x1
addi x1, x1, 0x100      # x1 = 0xCCCCC100 adds 0x100 to x1

li x2, 0xFF             # put random byte into x2
li x3, 0x7FFF           # put random hw into x3
li x4, 0x89ABCDEF       # put random word into x4

# store to memory w/ only first store being a cache miss
addi x20, x1, 3
sb x2, 0(x1)            # store 0xFF into 0xCCCCC100
sh x3, 4(x1)            # store 0x7FFF into 0xCCCCC100 + 4
sw x4, 8(x1)            # store 0x89ABCDEF into 0xCCCCC100 + 8

# --- test store true dependency --- #
addi x5, x1, 16          # x5 = x1 + 16
li x6, 123
sb x6, 0(x5)             # store 123 (in x6) to x1 + 16 (0xCCCCC110)

# --- test load true dependency --- #
addi x8, x1, 16
lb   x9, 0(x8)           # should load 123 (after store commits)

# --- some adds --- #
addi x11, x0, 1
addi x12, x0, 2

# --- Normal loads --- #
lb  x13, 0(x1)           # should return -1
lh  x14, 4(x1)           # should return 32767
lbu x15, 0(x1)           # should return 255
lhu x16, 4(x1)           # should return 32767

# --- Store → load test --- #
li   x17, 55
sb   x17, 20(x1)
addi x18, x0, 99
lb   x19, 20(x1)         # must get 55

# reset memory address
lui x1, 0xDDDDD         # x1 = 0xDDDDD000 loads lowest valid mem address into x1
addi x1, x1, 0x10      # x1 = 0xDDDDD010 adds 0x10 to x1

# --- stores of different sizes to the same address, then load from address --- #
li   x2, 0xAA           # byte to store
li   x3, 0x1234         # hw to store
li   x4, 0x89ABCDEF     # w to store

sw   x4, 0(x1)          # 40a023
sb   x2, 1(x1)          # 2080a3
sh   x3, 2(x1)

lw   x5, 0(x1)
lb   x6, 1(x1)
lh   x7, 2(x1)

# --- store load store load store to the same address --- #
li   x2, 0x11
li   x3, 0x2222
li   x4, 0x33333333

sb   x2, 0(x1)
lw   x5, 0(x1)
sh   x3, 0(x1)
lb   x6, 1(x1)          # should return 0x22
sw   x4, 0(x1)
lh   x7, 2(x1)

# --- fill up store queue then load then store more --- #
lui x7, 0xEEEEE
addi x7, x7, 0x10

li x2, 0x1111
li x3, 0x2222
li x4, 0x3333
li x5, 0x4444
li x6, 0x5555
li x8, 0x6666
li x9, 0x7777

sw x2, 0(x1)  # store 0x1111 into 0xDDDDD010
sw x3, 4(x7)  # store 0x2222 into 0xEEEEE014
sw x4, 8(x1)  # store 0x3333 into 0xDDDDD018
sw x5, 12(x7) # store 0x4444 into 0xEEEEE01C
sw x6, 16(x1) # store 0x5555 into 0xDDDDD020
sw x8, 16(x1) # store 0x6666 into 0xDDDDD020
sw x9, 16(x7) # store 0x7777 into 0xEEEEE020

addi x3, x1, 4 # put 0xDDDDD014 into x3
lw x8, 0(x3)   # load M[0xDDDDD014] into x8

li x9, 0x6666  # put 0x6666 into x9
sw x9, 20(x1)  # store 0x7777 into 0xDDDDD024

addi x10, x1, 16 # put 0xDDDDD020 into x10
lw x11, 0(x10)   # load M[0xDDDDD020] into x11
lb x11, 4(x10)

li x12, 0x7777
sw x12, 24(x1)

li x13, 0x8888
sw x13, 28(x1)

halt:
    slti x0, x0, -256