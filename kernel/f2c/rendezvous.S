/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * r0: SRAM mailbox (eight words), r1: CPU, r2: budget, r3: GRF or NULL.
 * No stack, literals, external calls or exclusive operations.
 * CPU0 publishes 1 (release) or >=3 (abort); peers publish 1 (ready),
 * then 2 (released) or 3 (timeout/abort).
 */
	.arch armv7-a
	.arm
	.text
	.balign 8
	.global rendezvous_start, rendezvous_end
rendezvous_start:
	mov r12, r3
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
	beq .Lready
	subs r2, r2, #1
	bne .Lleader
	mov r3, #3
	b .Lrelease
.Lready:
	cmp r12, #0
	beq .Lrelease
	/* r12 is CPU-side GRF. r1 holds the two PERI status bits. */
	mov r1, #0x8000
	orr r1, r1, #0x800000
	ldr r3, [r12, #0x148]
	tst r3, #0x1000
	bne .Lbusy
	ldr r3, [r12, #0x14c]
	tst r3, r1
	bne .Lbusy
	/* Only SOC_CON2 bit 12 is writable under this mask. */
	mov r3, #0x10000000
	orr r3, r3, #0x1000
	dsb sy
	str r3, [r12, #0x148]
	dsb sy
	ldr r3, [r12, #0x148]
	str r3, [r0, #16]
	tst r3, #0x1000
	moveq r3, #5
	beq .Lclear
	mov r2, #4096
.Lpoll:
	ldr r3, [r12, #0x14c]
	and r3, r3, r1
	cmp r3, r1
	beq .Lacked
	subs r2, r2, #1
	bne .Lpoll
	str r3, [r0, #20]
	mov r3, #6
	b .Lclear
.Lacked:
	str r3, [r0, #20]
	mov r3, #1
.Lclear:
	/* Use the mailbox for the pending result, never publish it early. */
	str r3, [r0, #28]
	mov r2, #8192
.Ldeassert:
	mov r3, #0x10000000
	dsb sy
	str r3, [r12, #0x148]
	dsb sy
.Lcheck:
	ldr r3, [r12, #0x148]
	str r3, [r0, #24]
	tst r3, #0x1000
	bne .Lretry
	ldr r3, [r12, #0x14c]
	tst r3, r1
	beq .Lrestored
.Lretry:
	subs r2, r2, #1
	beq .Lstuck
	cmp r2, #4096
	beq .Ldeassert
	b .Lcheck
.Lstuck:
	ldr r3, [r12, #0x14c]
	str r3, [r0, #28]
	mov r3, #7
	b .Lrelease
.Lrestored:
	ldr r2, [r0, #28]
	str r3, [r0, #28]
	mov r3, r2
	b .Lrelease
.Lbusy:
	mov r3, #4
.Lrelease:
	dsb sy
	str r3, [r0]
	dsb sy
	sub r0, r3, #1
	bx lr
rendezvous_end:
