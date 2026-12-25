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
