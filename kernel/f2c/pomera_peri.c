// SPDX-License-Identifier: GPL-2.0-only
/* One short PERI request at the next s2idle noirq phase on DM250. */
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <linux/stop_machine.h>
#include <linux/suspend.h>
#include "peri_cycle.h"

static void __iomem *grf, *cru;
static struct platform_device *pdev;
static struct peri_result result;
static bool arm, attempted;
static int outcome = -EINPROGRESS;
static unsigned int gates;

module_param(arm, bool, 0444);
MODULE_PARM_DESC(arm, "Explicit opt-in at load time for a single PERI pulse");
module_param(attempted, bool, 0444);
module_param(outcome, int, 0444);
module_param(gates, uint, 0444);
#define REPORT(v) module_param_named(v, result.v, uint, 0444)
REPORT(initial);
REPORT(requested);
REPORT(active);
REPORT(released);
REPORT(final);
REPORT(polls);
REPORT(release_polls);
REPORT(clears);

#define GATE(n) (cru + 0xd0 + 4 * (n))

static int run_cycle(void *unused)
{
	if (raw_smp_processor_id() || !irqs_disabled())
		return -EPERM;

	/* Never force clocks on. Check PERI, AXI, NIU and CPU-side GRF. */
	gates = !!(readl(GATE(2)) & BIT(1));
	gates |= !!(readl(GATE(4)) & BIT(3)) << 1;
	gates |= !!(readl(GATE(9)) & BIT(15)) << 2;
	gates |= !!(readl(GATE(5)) & BIT(4)) << 3;
	if (gates)
		return -EAGAIN;

	return peri_cycle(grf, &result);
}

static int peri_suspend(struct device *dev)
{
	if (pm_suspend_target_state != PM_SUSPEND_TO_IDLE || attempted)
		return 0;
	attempted = true;
	outcome = stop_machine(run_cycle, NULL, cpumask_of(0));
	return outcome;
}

static const struct dev_pm_ops peri_pm = {
	.suspend_noirq = peri_suspend,
};

static int peri_probe(struct platform_device *dev)
{
	return 0;
}

#define NAME "pomera-peri-test"
static struct platform_driver peri_driver = {
	.driver = {
		.name = NAME,
		.pm = &peri_pm,
		.suppress_bind_attrs = true,
	},
	.probe = peri_probe,
};

static int __init peri_init(void)
{
	int ret;

	if (!arm || !of_machine_is_compatible("kingjim,pomera-dm250") ||
	    !of_machine_is_compatible("rockchip,rk3128"))
		return -ENODEV;
	grf = ioremap(0x20008000, SZ_4K);
	if (!grf)
		return -ENOMEM;
	cru = ioremap(0x20000000, SZ_4K);
	if (!cru) {
		ret = -ENOMEM;
		goto unmap_grf;
	}
	ret = platform_driver_register(&peri_driver);
	if (ret)
		goto unmap_cru;
	pdev = platform_device_register_simple(NAME, PLATFORM_DEVID_NONE, NULL, 0);
	if (!IS_ERR(pdev))
		return 0;
	ret = PTR_ERR(pdev);
	platform_driver_unregister(&peri_driver);
unmap_cru:
	iounmap(cru);
unmap_grf:
	iounmap(grf);
	return ret;
}

static void __exit peri_exit(void)
{
	platform_device_unregister(pdev);
	platform_driver_unregister(&peri_driver);
	iounmap(cru);
	iounmap(grf);
}
module_init(peri_init);
module_exit(peri_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("DM250 one-shot peripheral interconnect idle handshake");
