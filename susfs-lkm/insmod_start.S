/* Minimal entry point for susfs_insmod built -nostdlib with the kernel tree's
 * Android clang (no NDK / bionic crt). The program uses only raw syscalls, so
 * all the C runtime must do is hand argc/argv to main() and exit() the result. */
	.section .text
	.globl _start
	.type _start, %function
_start:
	mov	x29, #0
	mov	x30, #0
	ldr	x0, [sp]		/* argc */
	add	x1, sp, #8		/* argv */
	bl	main
	mov	x8, #93			/* __NR_exit */
	svc	#0
	.size _start, .-_start
