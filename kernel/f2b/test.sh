#!/bin/bash
# Exercise the same control flow on the host, without executing ARM code.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/test"; rmdir "$tmp"' EXIT
{
    cat <<'HEAD'
#include <assert.h>
#include <stdbool.h>
#include <errno.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#define module_param(...)
#define MODULE_PARM_DESC(...)
#define __init
#define late_initcall(...)
#define PAGE_SIZE 4096
#define READ_ONCE(x) (x)
#define WRITE_ONCE(x, y) ((x) = (y))
#define IS_ALIGNED(x, a) (((x) % (a)) == 0)
#define unlikely(x) (x)
#define WARN_ON(x) (x)
struct gen_pool { int spare; };
struct platform_s2idle_ops { int (*prepare)(void); void (*restore)(void); };
static const struct platform_s2idle_ops *ops;
static void (*arm_pm_idle)(void);
static struct gen_pool fake;
static char code[12];
static int cpu, waits, regular, allocated, failed, suspended, board;
static void fake_wait(void) { assert(allocated); waits++; }
static void cpu_do_idle(void) { regular++; }
static int idle_should_enter_s2idle(void) { return suspended; }
static int raw_smp_processor_id(void) { return cpu; }
static void s2idle_set_ops(const struct platform_s2idle_ops *o) { ops = o; }
#define of_machine_is_compatible(x) board
#define of_property_present(a,b) board
#define of_gen_pool_get(a,b,c) (failed == 1 ? NULL : &fake)
#define gen_pool_size(p) (failed == 2 ? 2048 : PAGE_SIZE)
#define gen_pool_virt_to_phys(p,v) (failed == 4 ? 0x10080000 : 0x10081000)
#define sram_exec_copy(p,v,s,n) (failed == 5 ? NULL : fake_wait)
static unsigned long gen_pool_alloc(struct gen_pool *p, size_t n) {
    assert(p == &fake && n == PAGE_SIZE && !allocated);
    if (failed == 3) return 0;
    allocated = 1;
    return 0x2000;
}
static void gen_pool_free(struct gen_pool *p, unsigned long v, size_t n) {
    assert(p == &fake && allocated && v == 0x2000 && n == PAGE_SIZE);
    allocated = 0;
}
static int smp_call_function_single(int id, void (*f)(void *), void *v, int sync) {
    assert(id == 0 && sync);
    if (failed == 6) return -ENXIO;
    f(v);
    return 0;
}
#define pomera_wfi_start code
#define pomera_wfi_end (code + sizeof(code))
HEAD
    sed '/^#include/d' pomera_sram.c
    cat <<'TAIL'
int main(void) {
    pomera_sram_init();
    assert(!ops && !arm_pm_idle);
    board = 1;
    pomera_sram_init();
    assert(ops && arm_pm_idle);
    suspended = 1;
    assert(!ops->prepare() && !allocated);
    arm_pm_idle();
    ops->restore();
    assert(regular == 1 && !returns);
    enabled = true;
    for (failed = 1; failed <= 6; failed++) {
        assert(ops->prepare() < 0 && !allocated && !cpu0_wait);
    }
    failed = 0;
    for (int i = 0; i < 3; i++) {
        assert(!ops->prepare() && allocated);
        assert(ops->prepare() == -EBUSY);
        suspended = 0; arm_pm_idle();
        suspended = 1; cpu = 1; arm_pm_idle();
        cpu = 0; arm_pm_idle();
        ops->restore();
        assert(!cpu0_wait && !allocated);
    }
    assert(regular == 7 && returns == 3 && waits == 3);
    assert(!ops->prepare());
    failed = 6;
    ops->restore();
    assert(allocated && cpu0_wait && ops->prepare() == -EBUSY);
    failed = 0;
    ops->restore();
    assert(!allocated && !cpu0_wait);
    puts("F2-B host control-flow tests passed");
}
TAIL
} | cc -Wall -Werror -x c - -o "$tmp/test"
"$tmp/test"
