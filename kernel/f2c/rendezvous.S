/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * r0: SRAM mailbox (sixteen words), r1: CPU, r2: budget, r3: GRF or NULL.
 * No stack, literals, external calls or exclusive operations.
 * CPU0 publishes 1 (release) or 16 (commit); peers publish 1 (ready),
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
	cmp r3, #16
	bne .Lfinish
	/* No peer timeout after commit: DDR may be unavailable. */
	mov r3, #4
	str r3, [r0, r1, lsl #2]
	dsb sy
.Lparked:
	ldr r3, [r0]
	cmp r3, #16
	beq .Lparked
	dsb sy
.Lfinish:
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
	/* Nonzero PCTL address selects the configuration round trip. */
	ldr r1, [r0, #32]
	cmp r1, #0
	moveq r3, #1
	beq .Lclear

	/* Only proceed with VIO, VPU, GPU off and normal DDR access. */
	ldr r2, [r0, #36]
	ldr r3, [r2, #8]
	and r3, r3, #14
	cmp r3, #14
	bne .Lunsafe
	ldr r3, [r12, #0x148]
	and r3, r3, #7
	cmp r3, #4
	bne .Lunsafe
	ldr r3, [r1, #8]
	str r3, [r0, #40]
	cmp r3, #3
	bne .Lunsafe
	ldr r3, [r1, #0x7c]
	str r3, [r0, #52]
	cmp r3, #0
	bne .Lunsafe

	/* Commit: require three positive acknowledgements before CFG. */
	mov r3, #16
	str r3, [r0]
	dsb sy
	mov r2, #65536
.Lcommit:
	ldr r3, [r0, #4]
	cmp r3, #4
	ldreq r3, [r0, #8]
	cmpeq r3, #4
	ldreq r3, [r0, #12]
	cmpeq r3, #4
	beq .Lhold
	subs r2, r2, #1
	bne .Lcommit
	mov r3, #10
	b .Lclear

.Lhold:
	/* Deny hardware low-power entry, touching only SOC_CON2 bit 0. */
	mov r3, #0x10000
	orr r3, r3, #1
	str r3, [r12, #0x148]
	dsb sy
	ldr r3, [r12, #0x148]
	tst r3, #1
	beq .Lguard_failed
	ldr r3, [r1, #8]
	cmp r3, #3
	bne .Lguard_failed
	/* Tag the aligned mailbox pointer until Access, without using RAM. */
	ldr r3, [r0, #60]
	cmp r3, #1
	orreq r0, r0, #1
	/* Pre-touch SCTL/STAT translation. No stack or mailbox during CFG. */
	mov r2, #4096
	mov r3, #1
	dsb sy
	str r3, [r1, #4]
	dsb sy
.Lcfg_wait:
	ldr r3, [r1, #8]
	and r3, r3, #7
	cmp r3, #1
	beq .Lprobe
	subs r2, r2, #1
	bne .Lcfg_wait

	/* Late transition: wait for a stable state, never return in Config. */
.Lrecover_cfg:
	ldr r3, [r1, #8]
	and r3, r3, #7
	cmp r3, #3
	beq .Llate
	cmp r3, #1
	bne .Lrecover_cfg
	b .Lretry_go
.Lprobe:
	tst r0, #1
	beq .Lgo
	/* Only test bit 0 in Config. Never issue GO with a nonzero MCFG1. */
	ldr r3, [r1, #0x7c]
	cmp r3, #0
	bne .Lprobe_failed
	mov r3, #1
	str r3, [r1, #0x7c]
	dsb sy
	ldr r3, [r1, #0x7c]
	cmp r3, #1
	addeq r0, r0, #1
	beq .Lundo
.Lprobe_failed:
	orr r0, r0, #3
.Lundo:
	mov r3, #0
	str r3, [r1, #0x7c]
	dsb sy
	ldr r3, [r1, #0x7c]
	cmp r3, #0
	bne .Lprobe_failed
.Lgo:
	mov r3, #2
	str r3, [r1, #4]
	dsb sy
	mov r2, #4096
.Laccess_wait:
	ldr r3, [r1, #8]
	and r3, r3, #7
	cmp r3, #3
	beq .Laccess
	subs r2, r2, #1
	bne .Laccess_wait
	cmp r3, #1
	bne .Lrecover_access
.Lretry_go:
	mov r3, #2
	str r3, [r1, #4]
	dsb sy
.Lrecover_access:
	ldr r3, [r1, #8]
	and r3, r3, #7
	cmp r3, #3
	bne .Lrecover_access
.Llate:
	mov r2, #12
	b .Lrestore_gate
.Laccess:
	dsb sy
	bic r2, r0, #3
	mov r3, #1
	str r3, [r2, #44]
	mov r2, #1
	b .Lrestore_gate
.Lguard_failed:
	mov r2, #11
.Lrestore_gate:
	and r3, r0, #3
	bic r0, r0, #3
	str r3, [r0, #60]
	mov r3, #0x10000
	str r3, [r12, #0x148]
	dsb sy
	ldr r3, [r12, #0x148]
	tst r3, #1
	movne r2, #13
	ldr r3, [r1, #8]
	str r3, [r0, #48]
	ldr r3, [r1, #0x7c]
	str r3, [r0, #56]
	mov r3, r2
	b .Lclear
.Lunsafe:
	mov r3, #9
.Lclear:
	mov r1, #0x8000
	orr r1, r1, #0x800000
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
