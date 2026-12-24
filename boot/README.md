# ㉙ DM250 の通常起動の計測と短縮

対象は Debian 13 の DM250。㉗の pomera-cpu.service が有効で初回ユーザー設定済みの環境を想定する。SD の起動領域、内蔵ストレージ、ログイン認証、Wi-Fi 設定は変更しない。

## 最初の計測

2026-12-24 に確認した変更前の一回分。カーネル開始からの累積時間を示す。㉗はこの起動後に導入されたので、起動途中から216MHzに制限した場合との比較には使えない。

| 到達点 | 変更前 |
|---|---:|
| カーネル処理終了 | 2.075秒 |
| sysinit.target | 11.282秒 |
| systemd-user-sessions.service | 14.856秒 |
| getty.target | 14.911秒 |
| multi-user.target | 17.404秒 |
| systemd-analyze time の合計 | 17.417秒 |

getty.target はログイン端末の準備の目安。プロンプトが液晶に描画された瞬間とは異なる。電源ボタンからカーネル開始まで、ログイン操作、fbterm 起動は別途計測する。NetworkManager-wait-online.service はこの起動で動いていない。

## 試す変更

- systemd の初期化中、CPU のガバナーを performance にする。周波数の上限や電圧を引き上げる処理はない。
- tty1 の getty は Type=idle から simple にする。既存の初期化処理やログイン認証を保ち、端末の起動を他のジョブの実行待ちから外す。起動メッセージが重なる場合はコンソール用の変更を外す。
- getty.target 到達後、㉗の起動処理で ondemand に戻し、上限を216MHzにする。通常起動後の cpu normal / cpu eco は引き続き使用できる。

## 適用と計測

リポジトリの boot ディレクトリ、または配置済みの ~/.local/share/pomera-boot で実行する。

```sh
./boot-time
sudo sh install.sh
```

作業を保存して再起動し、起動完了後に `~/.local/bin/boot-time`（リポジトリからの場合は `./boot-time`）を実行する。CPU が max 216 MHz、ondemand に戻ることを確認する。サービスの終了時刻は起動中の記録に近いものだけを表示する。実際の体感時間は、同じ条件で電源投入からログイン入力が可能になるまで複数回測る。

```sh
systemctl show pomera-boot-boost.service pomera-cpu.service -p Id -p Result
```

## 解除

同じディレクトリで `sudo sh install.sh remove` を実行し、次回起動から元の㉗の設定に戻す。㉗を無効にする場合も先にこの変更を外す。現在の起動で CPU 制限への復帰に失敗していた場合は、解除前に `sudo systemctl restart pomera-cpu.service` を実行して `cpu` で状態を確認する。
