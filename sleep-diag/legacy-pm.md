# ⑲-F1 旧DM250カーネルの省電力処理（2026-12-25）

旧版にはRK312x向けの処理がある。DM250でCPU電源断とRAM保持を併用して
復帰できた実績は確認できなかった。現行カードの設定は変更していない。

## 旧版で有効だった範囲

[公開された純正DM250の起動例](https://steward-fu.github.io/website/umpc/dm250_stock_dmesg.htm)
には `rk312x_suspend_init dev node err` がある。これは第三者の純正機の一例。
旧Debian SDで同じ設定だったかは不明。

旧Debianの [rk312x.c](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/rk312x.c#L391-L407) は共通のサスペンド処理を先に登録し、
次に [SoC固有の初期化](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-rk312x.c#L1035-L1074) を呼ぶ。
上記エラーは rockchip_suspend ノードが見つからず、rockchip,ctrbits を読む前に戻る場合に出る。
この場合、PLLやDDRの処理は登録されない。他のコードが値を設定しなければ
[初期値は0](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/rockchip_pm.c#L60) で、共通処理は割り込み待ち（WFI）に進む。
mem が利用できることだけではCPU電源断の証拠にならない。

## モードの選択

[ビット定義](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/include/dt-bindings/suspend/rockchip-pm.h) と [共通処理](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/rockchip_pm.c#L442-L513) を照合した。
以下はソースの分岐で、実機への推奨設定値ではない。

| 条件（優先順） | 処理 |
|---|---|
| bit 18〜22 のいずれか | cpu_suspend に入り、登録済みならSoC固有処理を呼ぶ |
| bit 16（IDLESRAM）かつSRAMコールバックあり | SRAM上のスタックに切り替えて待機する |
| その他 | バリア命令に続いてWFI。bit 17だけでもこの分岐 |

- [PMU設定](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-rk312x.c#L413-L506) と [状態保存](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-rk312x.c#L613-L635) は bit 19（ARMOFF）がないと戻る。
  bit 18 単独ではCPU電源断に進まない。ARMOFFの同一条件が連続し、後段のDDR用分岐には到達しない。
- [SRAM処理](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-pie.c#L87-L122) は bit 5 とDDRコールバックが揃うと
  [DDRの自己リフレッシュとPLL停止](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/ddr_rk3126.c#L2485-L2552) を行う。
  WFIから戻る経路ではPLLを戻し、自己リフレッシュを解除する。
- CPU電源断後は別経路となる。[保存側](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-rk312x.c#L509-L522) はDDR復帰フラグを0にし、
  [復帰アセンブリ](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/rk312x_sleep.S#L68-L105) は専用DDRコールの条件を1としている。
  その後にも直接PLLを操作するコードがある。フラグだけから復帰の成否は判定できない。

## 移植の判断

旧版を一括移植する根拠は不足。旧Debian環境を入手できたら、起動時の
デバイスツリーで rockchip_suspend と rockchip,ctrbits の有無を確認し、
初期化ログと照合する。現行6.18のツリーから旧版の値は復元できない。

F2に進む場合は、まず現行のSRAM予約領域と割り込み復帰経路を確認する。
試験用SDでCPU通電を維持したSRAM待機から検証し、DDR制御を分離して試す。
CPU電源断はRAMにアクセスする前のクロック復旧と復帰先を検証するまで保留。
旧版の動作、電流削減量ともに未実測。
