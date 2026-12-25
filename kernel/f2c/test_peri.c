// SPDX-License-Identifier: GPL-2.0-only
/* Host simulation, no device access. */
#include <assert.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>

#define BIT(n) (1U << (n))
#define __iomem
#define dsb(x) ((void)0)
typedef uint32_t u32;
static u32 readl(void *reg);
static void writel_relaxed(u32 bits, void *reg);
#include "peri_cycle.h"

static unsigned char regs[4096];
static u32 ctrl, ack;
static int writes, delay, mode;
enum { OK, LATE, BUSY, NO_ECHO, IDLE_ONLY, ACK_ONLY, NO_REPLY, RETRY, STUCK };

static u32 readl(void *reg)
{
	if (reg == regs + SOC_CON2)
		return ctrl;
	assert(reg == regs + SOC_STATUS0);
	if (delay && !--delay)
		ack = ctrl & PERI_REQUEST ? PERI_READY : 0;
	return ack;
}

static void writel_relaxed(u32 bits, void *reg)
{
	assert(reg == regs + SOC_CON2);
	assert(bits == (writes ? 0x10000000 : 0x10001000));
	writes++;
	if ((mode == NO_ECHO && writes == 1) ||
	    (mode == RETRY && writes == 2) || (mode == STUCK && writes > 1))
		return;
	ctrl = (ctrl & ~(bits >> 16)) | (bits & (bits >> 16));
	if (mode == LATE)
		delay = POLLS;
	else if (writes > 1 || mode == NO_REPLY)
		ack = 0;
	else if (mode == IDLE_ONLY)
		ack = BIT(23);
	else if (mode == ACK_ONLY)
		ack = BIT(15);
	else
		ack = PERI_READY;
}

int main(void)
{
	int expected[] = {0, 0, -EBUSY, -EIO, -ETIMEDOUT, -ETIMEDOUT,
			  -ETIMEDOUT, 0, -EUCLEAN};

	for (mode = OK; mode <= STUCK; mode++) {
		struct peri_result r = {0};

		ctrl = 0x84;
		writes = delay = 0;
		ack = mode == BUSY ? BIT(15) : 0;
		assert(peri_cycle(regs, &r) == expected[mode]);
		assert(writes == (mode == BUSY ? 0 : mode >= RETRY ? 3 : 2));
		assert(r.polls <= POLLS && r.release_polls <= 2 * POLLS);
		if (mode != STUCK)
			assert(ctrl == 0x84);
		if (mode == LATE)
			assert(r.polls == POLLS && r.release_polls == POLLS);
	}
	struct peri_result r = {0};

	ctrl = PERI_REQUEST;
	writes = 0;
	assert(peri_cycle(regs, &r) == -EBUSY && !writes);
	puts("10 PERI scenarios passed");
}
