#!/bin/bash
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/test"; rmdir "$tmp"' EXIT
{
cat <<'C'
#include <assert.h>
#include <stdbool.h>
#include <string.h>
#include <stdint.h>
typedef uint32_t u32;
#define __iomem
#define module_param(...)
#define BIT(n) (1u << (n))
#define READ_ONCE(v) (v)
#define WRITE_ONCE(v,x) ((v)=(x))
#define set_bit(n,p) (*(p)|=BIT(n))
#define clear_bit(n,p) (*(p)&=~BIT(n))
#define cpumask_bits(x) ((unsigned long[]){15})
#define PWR_EVENT_EXIT -1U
#define PM_SUSPEND_TO_IDLE 1
#define readl(p) (*(u32 *)(p))
C
sed -n '/^static void __iomem/,/^static void unmap_regs/{ /^static void unmap_regs/!p; }' pomera_ddr.c
cat <<'C'
int main(void) {
    u32 d[128]={0},g[128]={0},p[128]={0};
    pctl=d;grf=g;pmu=p;
    for (unsigned off=0;off<16;off+=2)
        for (unsigned idle=0;idle<16;idle++)
            for (unsigned ack=0;ack<16;ack++) {
                unsigned need=15;
                if(off&8) need-=2;
                if(off&4) need-=4;
                if(off&2) need-=8;
                assert(missing_ports(off,(idle<<23)|(ack<<15))==(need&~(idle&ack)));
            }
    on_suspend(NULL,"machine_suspend",3,true);
    on_idle(NULL,1,0);
    assert(!entries);
    on_suspend(NULL,"machine_suspend",1,true);
    for(int i=3;i>=0;i--) on_idle(NULL,1,i);
    assert(all_idle==1 && !coincident && missing==15 && entries==1);
    on_idle(NULL,PWR_EVENT_EXIT,0);
    p[2]=14;g[0x14c/4]=BIT(23)|BIT(15);
    on_idle(NULL,1,0);
    assert(coincident==1 && all_idle==2 && bus_idle==1);
    on_idle(NULL,PWR_EVENT_EXIT,2);
    on_idle(NULL,PWR_EVENT_EXIT,0);
    on_idle(NULL,1,0);
    assert(coincident==1 && entries==3 && exits==2);
    on_suspend(NULL,"machine_suspend",1,false);
    on_idle(NULL,1,0);
    assert(entries==3);
}
C
} | cc -Wall -Werror -x c - -o "$tmp/test"
"$tmp/test"
echo 'DDR preflight tests passed'
cc -O2 -Wall -Werror test_peri.c -o "$tmp/test"
"$tmp/test"
