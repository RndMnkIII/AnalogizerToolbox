// Arranque: pila, puntero global, variables a cero y main
.section .init
.globl _start
_start:
    la   sp, _stack
.option push
.option norelax             // sin esto el enlazador convierte la carga de gp en "gp = gp"
    la   gp, __global_pointer$
.option pop
    la   t0, _sbss
    la   t1, _ebss
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:  call main
3:  j    3b
