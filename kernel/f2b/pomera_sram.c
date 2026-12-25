// SPDX-License-Identifier: GPL-2.0-only
/* Experimental DM250 s2idle probe. Keep DRAM, clocks and all CPUs powered. */
#include <linux/genalloc.h>
#include <linux/init.h>
#include <linux/moduleparam.h>
#include <linux/of.h>
#include <linux/smp.h>
#include <linux/sram.h>
#include <linux/suspend.h>
#include <asm/proc-fns.h>
#include <asm/system_misc.h>
#include "pomera_wfi.h"

static bool enabled;
module_param(enabled, bool, 0600);
MODULE_PARM_DESC(enabled, "Run CPU0 WFI from internal SRAM during s2idle");

static unsigned long returns;
module_param(returns, ulong, 0444);
MODULE_PARM_DESC(returns, "Completed SRAM WFI calls since boot");

static struct gen_pool *pool;
static unsigned long page;
static void (*cpu0_wait)(void);

/* CPU0 changes the pointer with IRQs disabled, outside its idle path. */
static void set_wait(void *fn)
{
	cpu0_wait = fn;
}

static void pomera_idle(void)
{
	if (unlikely(idle_should_enter_s2idle()) &&
	    raw_smp_processor_id() == 0 && cpu0_wait) {
		cpu0_wait();
		WRITE_ONCE(returns, returns + 1);
	} else {
		cpu_do_idle();
	}
}

static int prepare_wait(void)
{
	size_t size = pomera_wfi_end - pomera_wfi_start;
	void *fn;
	int ret = -EINVAL;

	if (!READ_ONCE(enabled))
		return 0;
	if (page || arm_pm_idle != pomera_idle)
		return -EBUSY;
	pool = of_gen_pool_get(of_root, "pomera,wfi-sram", 0);
	if (!pool || gen_pool_size(pool) != PAGE_SIZE)
		return -ENODEV;
	page = gen_pool_alloc(pool, PAGE_SIZE);
	if (!page)
		return -ENOMEM;
	if (gen_pool_virt_to_phys(pool, page) != 0x10081000 ||
	    !IS_ALIGNED(page, PAGE_SIZE) || !size || size > PAGE_SIZE)
		goto fail;
	fn = sram_exec_copy(pool, (void *)page, pomera_wfi_start, size);
	if (!fn)
		goto fail;
	ret = smp_call_function_single(0, set_wait, fn, 1);
	if (!ret)
		return 0;
fail:
	gen_pool_free(pool, page, PAGE_SIZE);
	page = 0;
	return ret;
}

static void restore_wait(void)
{
	if (!page)
		return;
	/* Never release code that CPU0 could still execute. */
	if (WARN_ON(smp_call_function_single(0, set_wait, NULL, 1)))
		return;
	gen_pool_free(pool, page, PAGE_SIZE);
	page = 0;
}

static const struct platform_s2idle_ops pomera_ops = {
	.prepare = prepare_wait,
	.restore = restore_wait,
};

static int __init pomera_sram_init(void)
{
	if (!of_machine_is_compatible("kingjim,pomera-dm250") ||
	    !of_machine_is_compatible("rockchip,rk3128") ||
	    !of_property_present(of_root, "pomera,wfi-sram") || arm_pm_idle)
		return 0;
	arm_pm_idle = pomera_idle;
	s2idle_set_ops(&pomera_ops);
	return 0;
}
late_initcall(pomera_sram_init);
