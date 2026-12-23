# ㉗ DM250 の CPU 周波数切り替え

Debian 13 の DM250 実機では policy0 が4コアをまとめて制御し、最小216MHz、上限1200MHz、ガバナーは ondemand。初回の上限を /etc/pomera-cpu-max-khz に保存し、変更するのは scaling_max_freq だけ。再インストール時は保存済みの値を維持する。

## 導入

ポメラでリポジトリのルートから `sudo sh cpu/install.sh` を実行する。実機のユーザー領域に配置した場合は `sudo sh ~/.local/share/pomera-cpu/install.sh`。その場で eco になり、以後は Linux が multi-user.target に到達する段階で毎回 eco を適用する。ブートローダーやカーネル初期化中の周波数は変更しない。

| 操作 | 結果 |
|---|---|
| `cpu` | 現在値、最小値、上限、ガバナーを表示 |
| `cpu normal` | 初回保存した上限に戻し、負荷に応じて自動調整 |
| `cpu eco` | 上限を216MHzに制限 |
| `cpu toggle` | eco と normal を切り替え |

変更時は必要に応じて sudo のパスワードを求められる。現在値が216MHzでも通常運用の可能性があるため、モードは max で判断する。サスペンド復帰は起動時のサービスを再実行しない。消費電力の改善量は未測定。

## 確認と解除

起動設定は `systemctl is-enabled pomera-cpu.service`、直近の結果は `systemctl show -p Result pomera-cpu.service` で確認する。処理が完了すると inactive になる。次回起動時の制限を解除して、現在の上限も元に戻すには以下を実行する。

```sh
sudo systemctl disable pomera-cpu.service
cpu normal
```

再度有効にするには `sudo systemctl enable --now pomera-cpu.service`。切り替えの模擬試験は `sh cpu/test.sh` で実行する。

## CPU 上限の反映待ち

旧版で `CPU limit differs from requested value` が出たときは、まず `cpu` の max を確認する。更新版では上限を一度だけ書き、0.1秒間隔で最大20回再確認する。タイムアウト時は要求値と観測値を kHz で表示する。更新は初回と同じ導入コマンドで行う。

## 起動時にエラーが出た場合

サービスは失敗時に2秒後に再試行する。初回のエラーが表示されても、まず次のコマンドで最終結果を確認する。

```sh
systemctl show pomera-cpu.service -p NRestarts -p Result -p UnitFileState
cpu
```

Result=success、UnitFileState=enabled、max 216 MHz なら適用済み。失敗の詳細は `sudo journalctl -b -u pomera-cpu.service --no-pager -n 30` で確認できる。
