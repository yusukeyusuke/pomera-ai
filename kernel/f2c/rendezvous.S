/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * r0: SRAM mailbox (four words), r1: CPU number, r2: poll budget.
 * No stack, literals, external calls or exclusive operations.
 * CPU0 publishes 1 (release) or 3 (abort); peers publish 1 (ready),
 * then 2 (released) or 3 (timeout/abort).
 */
	.arch armv7-a
	.arm
	.text
	.balign 8
	.global rendezvous_start, rendezvous_end
rendezvous_start:
	dsb sy
	cmp r1, #0
	beq .Lleader
	mov r3, #1
	str r3, [r0, r1, lsl #2]
	dsb sy
.Lwait:
	ldr r3, [r0]
	cmp r3, #0
	bne .Lanswer
	subs r2, r2, #1
	bne .Lwait
.Lanswer:
	cmp r3, #1
	moveq r3, #2
	movne r3, #3
	str r3, [r0, r1, lsl #2]
	dsb sy
	sub r0, r3, #2
	bx lr

.Lleader:
	ldr r3, [r0, #4]
	cmp r3, #1
	ldreq r3, [r0, #8]
	cmpeq r3, #1
	ldreq r3, [r0, #12]
	cmpeq r3, #1
	beq .Lrelease
	subs r2, r2, #1
	bne .Lleader
	mov r3, #3
.Lrelease:
	dsb sy
	str r3, [r0]
	dsb sy
	sub r0, r3, #1
	bx lr
rendezvous_end:
