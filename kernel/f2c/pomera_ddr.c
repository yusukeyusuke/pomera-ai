// SPDX-License-Identifier: GPL-2.0-only
/* Observe CPU0 idle boundaries in the DM250 s2idle loop. No MMIO writes. */
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/suspend.h>
#include <trace/events/power.h>

static void __iomem *pctl, *grf;
static bool sampling;
static unsigned int windows, entries, exits, sr_nonzero, low_power, denied;
static unsigned int first_cfg, last_cfg, first_stat, last_stat, first_grf;

#define REPORT(v) module_param(v, uint, 0444)
REPORT(windows);
REPORT(entries);
REPORT(exits);
REPORT(sr_nonzero);
REPORT(low_power);
REPORT(denied);
REPORT(first_cfg);
REPORT(last_cfg);
REPORT(first_stat);
REPORT(last_stat);
REPORT(first_grf);

static void on_suspend(void *unused, const char *action, int val, bool start)
{
	if (val != PM_SUSPEND_TO_IDLE || strcmp(action, "machine_suspend"))
		return;
	if (start)
		windows++;
	WRITE_ONCE(sampling, start);
}

static void on_idle(void *unused, unsigned int state, unsigned int cpu)
{
	u32 stat, cfg, gate;

	if (cpu || !READ_ONCE(sampling))
		return;
	stat = readl(pctl + 0x08);
	cfg = readl(pctl + 0x7c);
	gate = readl(grf + 0x148);
	if (!entries && !exits) {
		first_cfg = cfg;
		first_stat = stat;
		first_grf = gate;
	}
	last_cfg = cfg;
	last_stat = stat;
	if (state == PWR_EVENT_EXIT)
		exits++;
	else
		entries++;
	if (cfg & 0xff)
		sr_nonzero++;
	if ((stat & 7) == 5)
		low_power++;
	if (gate & BIT(0))
		denied++;
}

static void unmap_regs(void)
{
	iounmap(grf);
	iounmap(pctl);
}

static int __init pomera_ddr_init(void)
{
	int ret;

	if (!of_machine_is_compatible("kingjim,pomera-dm250") ||
	    !of_machine_is_compatible("rockchip,rk3128"))
		return -ENODEV;
	pctl = ioremap(0x20004000, SZ_4K);
	if (!pctl)
		return -ENOMEM;
	grf = ioremap(0x20008000, SZ_4K);
	if (!grf) {
		iounmap(pctl);
		return -ENOMEM;
	}
	ret = register_trace_cpu_idle(on_idle, NULL);
	if (ret)
		goto fail;
	ret = register_trace_suspend_resume(on_suspend, NULL);
	if (!ret)
		return 0;
	unregister_trace_cpu_idle(on_idle, NULL);
	tracepoint_synchronize_unregister();
fail:
	unmap_regs();
	return ret;
}

static void __exit pomera_ddr_exit(void)
{
	unregister_trace_suspend_resume(on_suspend, NULL);
	unregister_trace_cpu_idle(on_idle, NULL);
	tracepoint_synchronize_unregister();
	unmap_regs();
}
module_init(pomera_ddr_init);
module_exit(pomera_ddr_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("DM250 read-only s2idle DDR observations");
