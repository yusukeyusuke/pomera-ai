# ⑲-D〜F サスペンド診断

2026-12-25、DM250 の Debian、Linux 6.18.63 で調査。

## 導入と確認

このディレクトリで `sudo sh install.sh`。再起動は不要。
USBを外してふたを閉じ、1〜2分後に開いて `sleep-diag` を実行する。
電池消費は長時間の放電後に `sleep-log` と比較する。

systemd の suspend 前後だけ読み取り、直近の一組を
`/run/pomera-sleep-diag/latest` に保存する。再起動で消える。
無線設定や復帰条件は変更しない。撤去は起きている間に行う。

```sh
sudo rm -f /usr/lib/systemd/system-sleep/pomera-sleep-diag /usr/local/bin/sleep-diag
```

## D USB給電

実機の VBUS 出力は off。既存の pomera-vbus.service は sleep.target と競合し、
スリープ前に停止して pomera-vbus-watch stop で出力を止める構成。
追加の停止処理や復帰時の自動給電は行わない。
表示は制御状態であり、端子の電圧やUSB回路全体の消費電流は未測定。

## E 復帰要因

成功カウンターが1増えた区間だけを集計する。events はイベント数、
wakes はカーネルの wakeup_count、IRQ は全CPUの割り込み数の差。
同じ番号・同じ名前で比較できる増加分だけ表示する。
停止処理や復帰直後の動作も含むため、数の多さだけで原因は特定できない。
実機では pm_wakeup_irq がなく、過去の gpio-keys のイベントは復帰時刻に近かった。
ふたや電源キーを含めて復帰源の無効化は保留。

## F 深いスリープ

実機の /sys/power/state は freeze mem disk、mem_sleep は [s2idle] のみ。
CPUIdle ドライバーは none。[Linux の仕様](https://docs.kernel.org/admin-guide/pm/sleep-states.html)
では mem の動作は mem_sleep で選ぶ。現状は deep を指定できない。
[上流 Linux 6.18 の Rockchip PM 実装](https://github.com/torvalds/linux/blob/v6.18/arch/arm/mach-rockchip/pm.c)
の対応表には RK3288 PMU のみ掲載。実機の独自カーネルとの差分は未確認。
RK3128 用の電源管理実装、RAM保持と復帰経路の確認が次の調査点。
カーネル、ブート設定、休止状態の設定は変更していない。

## 2026-12-25 実機試験

再起動後の直近1回は131秒。VBUSは前後ともオフ、Wi-FiとBluetoothは停止後にオンへ復帰。
gpio-keys のイベントと Power Button の割り込みが各2増加。Lid Switch の増加は表示されず、
wakeup_count の増加も観測されなかった。復帰原因とWi-Fiの自動接続成否は特定できない。
消費量4mAhは短時間のため比較対象外。再起動前の診断記録は残っていない。

## ⑲-F 実機カーネルの調査（2026-12-25）

実機の Linux 6.18.63-g949ac8dac477 と一致する公開コミットを確認した。
実機のルート compatible は kingjim,pomera-dm250 と rockchip,rk3128。
PMU は rockchip,rk3128-pmu。mem_sleep は [s2idle] のみ。

- [現行 pm.c](https://github.com/ichinomoto/linux/blob/949ac8dac477f27f4ce4c8b85981f7296f12f64b/arch/arm/mach-rockchip/pm.c#L277-L338)
  の rockchip_suspend_init() は RK3128 で明示的に return し、suspend_set_ops() に到達しない。
  この分岐を削っても対応表にあるのは RK3288 PMU だけ。RK3288 の復帰コードやレジスター設定の流用は避ける。
  systemd の設定や起動引数だけでは deep を追加できない。
- [現行ボード定義](https://github.com/ichinomoto/linux/blob/949ac8dac477f27f4ce4c8b85981f7296f12f64b/arch/arm/boot/dts/rockchip/rk3128-pomera-dm250.dts)
  には電源ボタンとふたの wakeup-source がある。deep での復帰可否は未確認。
  Wi-Fi 用 SDIO の keep-power-in-suspend は電源保持を許可する設定で、実際の通電の証拠にはならない。
- [旧 dm250_dev の RK312x 実装](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/pm-rk312x.c#L1038-L1074)
  は rockchip,ctrbits を読み、PLL、レジスター、SRAM 上で動く DDR・バス・電圧制御の処理を登録する。
  [旧設定](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/configs/dm250_defconfig)
  は CONFIG_SUSPEND と CONFIG_PIE が有効。旧 DM250 実機の ctrbits 値と到達した低電力状態は未確認。

次の検証では旧版の起動時デバイスツリーから ctrbits と電源制御の設定を取得し、
旧版の分岐と照合する。移植試験は起動用SDの複製で行い、復帰失敗時に元のカードで起動できるようにする。
RAM保持、電源ボタン・ふたでの復帰、SD読み書きと無線復旧を確認してから同条件の長時間放電で比較する。
今回はソース調査のみ。deep の動作や電流削減は未検証。

[⑲-F1 旧カーネルの分岐と移植時の注意点](legacy-pm.md)
