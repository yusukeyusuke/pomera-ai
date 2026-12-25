/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef POMERA_PERI_CYCLE_H
#define POMERA_PERI_CYCLE_H

#define SOC_CON2 0x148
#define SOC_STATUS0 0x14c
#define PERI_REQUEST BIT(12)
#define PERI_WRITE BIT(28)
#define PERI_READY (BIT(23) | BIT(15))
#define POLLS 4096

struct peri_result {
	u32 initial, requested, active, final, released;
	unsigned int polls, release_polls, clears;
};

/* Bound the number of reads. This cannot recover from a stalled MMIO read. */
static int peri_cycle(void __iomem *grf, struct peri_result *r)
{
	unsigned int i, retry;
	u32 status;
	int ret = -ETIMEDOUT;

	r->initial = readl(grf + SOC_CON2);
	if ((r->initial & PERI_REQUEST) ||
	    (readl(grf + SOC_STATUS0) & PERI_READY))
		return -EBUSY;

	/* The upper half is the write mask. Never touch any other request. */
	writel_relaxed(PERI_WRITE | PERI_REQUEST, grf + SOC_CON2);
	dsb(sy);
	r->requested = readl(grf + SOC_CON2);
	if (r->requested & PERI_REQUEST) {
		for (i = 0; i < POLLS; i++) {
			status = readl(grf + SOC_STATUS0);
			r->active = status;
			r->polls = i + 1;
			if ((status & PERI_READY) == PERI_READY) {
				ret = 0;
				break;
			}
		}
	} else {
		ret = -EIO;
	}

	/* All paths after assertion converge here, including timeouts. */
	for (retry = 0; retry < 2; retry++) {
		writel_relaxed(PERI_WRITE, grf + SOC_CON2);
		dsb(sy);
		r->clears++;
		for (i = 0; i < POLLS; i++) {
			r->released = readl(grf + SOC_CON2);
			r->final = readl(grf + SOC_STATUS0);
			r->release_polls++;
			if (!(r->released & PERI_REQUEST) &&
			    !(r->final & PERI_READY))
				return ret;
		}
	}
	return -EUCLEAN;
}
#endif
