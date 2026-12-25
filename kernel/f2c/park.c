// SPDX-License-Identifier: GPL-2.0-only
/* One four-core SRAM rendezvous, optionally with a PERI handshake. */
#include <dt-bindings/power/rk3128-power.h>
#include <linux/genalloc.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/sram.h>
#include <linux/stop_machine.h>
#include <linux/suspend.h>
#include <trace/events/power.h>
#include "rendezvous.h"

#define NAME "pomera-park-test"
#define MAIL_BYTES 64

struct meeting {
	int (*run)(void __iomem *box, unsigned int cpu,
		   unsigned int budget, void __iomem *grf);
	void __iomem *mail;
	int rc[4];
};

static struct platform_device *pdev;
static bool ready;
static bool arm, attempted, peri, config_cycle;
static void __iomem *grf, *cru, *pctl, *pmu;
static unsigned int before, config_seen, after, cfg_before, cfg_after;
static unsigned int requested, active, released, final, leader;

static int outcome = -EINPROGRESS;
static unsigned int completed, code_bytes, mail_offset;

static bool sr_probe;
static unsigned int probe_state;
module_param(sr_probe, bool, 0444);
MODULE_PARM_DESC(sr_probe, "Test SR_IDLE readback and restore before GO");
module_param(probe_state, uint, 0444);
module_param(config_cycle, bool, 0444);
MODULE_PARM_DESC(config_cycle, "Request a single Config to Access round trip");
module_param(before, uint, 0444);
module_param(config_seen, uint, 0444);
module_param(after, uint, 0444);
module_param(cfg_before, uint, 0444);
module_param(cfg_after, uint, 0444);
module_param(peri, bool, 0444);
MODULE_PARM_DESC(peri, "Include PERI at noirq instead of CPU-only late suspend");
module_param(requested, uint, 0444);
module_param(active, uint, 0444);
module_param(released, uint, 0444);
module_param(final, uint, 0444);
module_param(leader, uint, 0444);

module_param(arm, bool, 0444);
MODULE_PARM_DESC(arm, "Run once at the next s2idle suspend");
module_param(attempted, bool, 0444);
module_param(outcome, int, 0444);
module_param(completed, uint, 0444);
module_param(code_bytes, uint, 0444);
module_param(mail_offset, uint, 0444);

static bool observe, sampled;
static unsigned int early_pd, early_gate, late_pd, late_gate;
module_param(observe, bool, 0444);
MODULE_PARM_DESC(observe, "Read only at noirq and first s2idle entry");
module_param(sampled, bool, 0444);
module_param(early_pd, uint, 0444);
module_param(early_gate, uint, 0444);
module_param(late_pd, uint, 0444);
module_param(late_gate, uint, 0444);

static void observe_entry(void *unused, const char *action, int val, bool start)
{
	if (!start || val != PM_SUSPEND_TO_IDLE ||
	    strcmp(action, "machine_suspend") || !attempted || sampled)
		return;
	late_pd = readl(pmu + 8) & 14;
	late_gate = readl(grf + 0x148) & 7;
	after = readl(pctl + 8);
	cfg_after = readl(pctl + 0x7c);
	outcome = 0;
	sampled = true;
}

static int join_meeting(void *data)
{
	struct meeting *m = data;
	unsigned int cpu = raw_smp_processor_id();
	unsigned long flags;

	if (cpu >= 4 || !irqs_disabled() || num_online_cpus() != 4)
		return -EINVAL;
	if (peri && !cpu) {
		/* Same clock prerequisites as the standalone PERI test. */
		if ((readl(cru + 0xd8) & BIT(1)) ||
		    (readl(cru + 0xe0) & BIT(3)) ||
		    (readl(cru + 0xf4) & BIT(15)) ||
		    (readl(cru + 0xe4) & BIT(4)) ||
		    (config_cycle && (readl(cru + 0xe4) & BIT(7)))) {
			writel(8, m->mail);
			return -EAGAIN;
		}
	}
	/* Keep FIQ out of the SRAM window and preserve entry flags. */
	local_save_flags(flags);
	local_fiq_disable();
	m->rc[cpu] = m->run(m->mail, cpu, cpu && peri ? 524288 : 65536, grf);
	local_irq_restore(flags);
	return m->rc[cpu] ? -ETIMEDOUT : 0;
}

static int try_meeting(struct gen_pool *code, struct gen_pool *data)
{
	struct meeting m = { .rc = { -1, -1, -1, -1 } };
	unsigned long page, mail;
	phys_addr_t phys;
	int ret = -EINVAL;
	unsigned int i;

	code_bytes = rendezvous_end - rendezvous_start;
	if (!code_bytes || code_bytes > PAGE_SIZE ||
	    gen_pool_size(code) != PAGE_SIZE)
		return -EINVAL;
	page = gen_pool_alloc(code, PAGE_SIZE);
	if (!page)
		return -EBUSY;
	mail = gen_pool_alloc(data, MAIL_BYTES);
	if (!mail) {
		ret = -ENOMEM;
		goto free_code;
	}
	phys = gen_pool_virt_to_phys(data, mail);
	if (phys < 0x10080010 || phys > 0x10081000 - MAIL_BYTES ||
	    !IS_ALIGNED(mail, 4) || !IS_ALIGNED(page, PAGE_SIZE) ||
	    gen_pool_virt_to_phys(code, page) != 0x10081000)
		goto free_mail;
	mail_offset = phys - 0x10080000;
	m.mail = (void __iomem *)mail;
	for (i = 0; i < MAIL_BYTES / 4; i++)
		writel(0, m.mail + 4 * i);
	for (i = 0; i < MAIL_BYTES / 4; i++)
		if (readl(m.mail + 4 * i))
			goto free_mail;
	if (config_cycle) {
		writel(sr_probe, m.mail + 60);
		writel((unsigned long)pctl, m.mail + 32);
		writel((unsigned long)pmu, m.mail + 36);
		if (readl(m.mail + 60) != sr_probe ||
		    readl(m.mail + 32) != (unsigned long)pctl ||
		    readl(m.mail + 36) != (unsigned long)pmu)
			goto free_mail;
	}
	m.run = sram_exec_copy(code, (void *)page, rendezvous_start, code_bytes);
	if (!m.run)
		goto free_mail;
	ret = stop_machine(join_meeting, &m, cpu_online_mask);
	writel(0, m.mail + 32);
	writel(0, m.mail + 36);
	leader = readl(m.mail);
	before = readl(m.mail + 40);
	config_seen = readl(m.mail + 44);
	after = readl(m.mail + 48);
	cfg_before = readl(m.mail + 52);
	cfg_after = readl(m.mail + 56);
	probe_state = readl(m.mail + 60);
	if (sr_probe && !ret && probe_state != 2)
		ret = -EIO;
	if (config_cycle && !ret &&
	    (before != 3 || config_seen != 1 || after != 3 ||
	     cfg_before || cfg_after || leader != 1))
		ret = -EIO;
	requested = readl(m.mail + 16);
	active = readl(m.mail + 20);
	released = readl(m.mail + 24);
	final = readl(m.mail + 28);
	for (i = 0; i < 4; i++)
		if (!m.rc[i] && readl(m.mail + 4 * i) == (i ? 2 : 1))
			completed |= BIT(i);
	if (peri && !ret &&
	    (!(requested & BIT(12)) || active != (BIT(23) | BIT(15)) ||
	     (released & BIT(12)) || (final & (BIT(23) | BIT(15)))))
		ret = -EIO;
	if (!ret && completed != 15)
		ret = -EIO;
free_mail:
	gen_pool_free(data, mail, MAIL_BYTES);
free_code:
	gen_pool_free(code, page, PAGE_SIZE);
	return ret;
}

static int meet(void)
{
	struct device_node *part, *parent;
	struct platform_device *sram;
	struct gen_pool *data, *code;
	int ret = -ENODEV;

	part = of_parse_phandle(of_root, "pomera,wfi-sram", 0);
	if (!part)
		return -ENODEV;
	parent = of_get_parent(part);
	of_node_put(part);
	if (!parent)
		return -ENODEV;
	sram = of_find_device_by_node(parent);
	of_node_put(parent);
	if (!sram)
		return -ENODEV;
	data = gen_pool_get(&sram->dev, NULL);
	code = gen_pool_get(&sram->dev, "pomera-wfi");
	if (data && code && data != code)
		ret = try_meeting(code, data);
	put_device(&sram->dev);
	return ret;
}

static int park_suspend(struct device *dev)
{
	/* Wait for all device links to be published by park_init. */
	if (!smp_load_acquire(&ready) || attempted ||
	    pm_suspend_target_state != PM_SUSPEND_TO_IDLE)
		return 0;
	attempted = true;
	outcome = meet();
	return outcome;
}

static int park_late(struct device *dev)
{
	return peri || observe ? 0 : park_suspend(dev);
}

static int park_noirq(struct device *dev)
{
	/* Pair with park_init after trace registration. */
	if (observe && smp_load_acquire(&ready) && !attempted &&
	    pm_suspend_target_state == PM_SUSPEND_TO_IDLE) {
		early_pd = readl(pmu + 8) & 14;
		early_gate = readl(grf + 0x148) & 7;
		before = readl(pctl + 8);
		cfg_before = readl(pctl + 0x7c);
		attempted = true;
	}
	return peri ? park_suspend(dev) : 0;
}

static const struct dev_pm_ops park_pm = {
	.suspend_late = park_late,
	.suspend_noirq = park_noirq,
};

static int park_probe(struct platform_device *dev)
{
	return 0;
}

static struct platform_driver park_driver = {
	.driver = {
		.name = NAME,
		.pm = &park_pm,
		.suppress_bind_attrs = true,
	},
	.probe = park_probe,
};

static void unmap_regs(void)
{
	if (pctl)
		iounmap(pctl);
	if (pmu)
		iounmap(pmu);
	if (cru)
		iounmap(cru);
	if (grf)
		iounmap(grf);
}

/* Fixed platform devices on the F2-B test board. */
static bool after_vio;
static struct device_link *links[4];
static unsigned int vio_links;
module_param(after_vio, bool, 0444);
MODULE_PARM_DESC(after_vio, "Order test after VIO consumers suspend");
module_param(vio_links, uint, 0444);

static int link_vio(struct device *dev, void *unused)
{
	struct of_phandle_args pd;
	struct device_link *link;
	bool vio;

	if (!dev->of_node ||
	    of_parse_phandle_with_args(dev->of_node, "power-domains",
				       "#power-domain-cells", 0, &pd))
		return 0;
	vio = of_device_is_compatible(pd.np, "rockchip,rk3128-power-controller") &&
	      pd.args_count == 1 && pd.args[0] == RK3128_PD_VIO;
	of_node_put(pd.np);
	if (!vio)
		return 0;
	if (vio_links == ARRAY_SIZE(links))
		return -E2BIG;
	link = device_link_add(dev, &pdev->dev, DL_FLAG_STATELESS);
	if (!link)
		return -EINVAL;
	links[vio_links++] = link;
	return 0;
}

static void unlink_vio(void)
{
	while (vio_links)
		device_link_del(links[--vio_links]);
}

static int __init park_init(void)
{
	int ret;

	if ((sr_probe && !config_cycle) ||
	    (after_vio && !observe && !config_cycle) ||
	    (config_cycle && !after_vio))
		return -EINVAL;
	if (arm == observe || (observe && peri) || (config_cycle && !peri) ||
	    !of_machine_is_compatible("kingjim,pomera-dm250") ||
	    !of_machine_is_compatible("rockchip,rk3128"))
		return -ENODEV;
	if (peri || observe) {
		grf = ioremap(0x20008000, SZ_4K);
		cru = ioremap(0x20000000, SZ_4K);
		if (!grf || !cru) {
			unmap_regs();
			return -ENOMEM;
		}
	}
	if (config_cycle || observe) {
		pctl = ioremap(0x20004000, SZ_4K);
		pmu = ioremap(0x100a0000, SZ_4K);
		if (!pctl || !pmu) {
			unmap_regs();
			return -ENOMEM;
		}
	}
	ret = platform_driver_register(&park_driver);
	if (ret) {
		unmap_regs();
		return ret;
	}
	pdev = platform_device_register_simple(NAME, PLATFORM_DEVID_NONE, NULL, 0);
	if (!IS_ERR(pdev)) {
		if (after_vio) {
			ret = bus_for_each_dev(&platform_bus_type, NULL, NULL, link_vio);
			if (!ret && (!vio_links || (config_cycle && vio_links != 2)))
				ret = -ENODEV;
		}
		if (!ret && observe)
			ret = register_trace_suspend_resume(observe_entry, NULL);
		if (!ret) {
			/* Publish completed setup to both suspend callbacks. */
			smp_store_release(&ready, true);
			return 0;
		}
		unlink_vio();
		platform_device_unregister(pdev);
	} else {
		ret = PTR_ERR(pdev);
	}
	platform_driver_unregister(&park_driver);
	unmap_regs();
	return ret;
}

static void __exit park_exit(void)
{
	if (observe) {
		unregister_trace_suspend_resume(observe_entry, NULL);
		tracepoint_synchronize_unregister();
	}
	unlink_vio();
	platform_device_unregister(pdev);
	platform_driver_unregister(&park_driver);
	unmap_regs();
}
module_init(park_init);
module_exit(park_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("DM250 one-shot four-core SRAM rendezvous test");
