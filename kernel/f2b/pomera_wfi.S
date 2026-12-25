/* SPDX-License-Identifier: GPL-2.0-only */
/* Copied by sram_exec_copy. No stack, literal pool or external branches. */
	.arch armv7-a
	.arm
	.text
	.balign 8
	.global pomera_wfi_start, pomera_wfi_end
pomera_wfi_start:
	dsb sy
	wfi
	bx lr
pomera_wfi_end:
