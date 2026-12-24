# ㉙ DM250 の通常起動の計測と短縮

対象は Debian 13 の DM250。㉗の pomera-cpu.service が有効で初回ユーザー設定済みの環境を想定する。SD の起動領域、内蔵ストレージ、ログイン認証、Wi-Fi 設定は変更しない。

## 起動時間の比較

2026-12-24 に確認した各構成一回分。カーネル開始からの累積時間を示す。㉗は変更前の計測後に導入されたので、起動途中から216MHzに制限した場合との比較には使えない。

| 到達点 | 変更前 | 第1回 | 第2回 | ㉙-F |
|---|---:|---:|---:|---:|
| カーネル処理終了 | 2.075秒 | 2.119秒 | 2.122秒 | 2.132秒 |
| sysinit.target | 11.282秒 | 11.005秒 | 10.915秒 | 10.958秒 |
| systemd-user-sessions.service | 14.856秒 | 14.645秒 | 14.504秒 | 11.434秒 |
| getty.target | 14.911秒 | 14.886秒 | 14.716秒 | 11.787秒 |
| multi-user.target | 17.404秒 | 20.383秒 | 18.421秒 | 18.389秒 |
| systemd-analyze time の合計 | 17.417秒 | 20.393秒 | 18.439秒 | 18.409秒 |

getty.target はログイン端末の準備の目安。プロンプトが液晶に描画された瞬間とは異なる。電源ボタンからカーネル開始まで、ログイン操作、fbterm 起動は別途計測する。NetworkManager-wait-online.service は変更前の起動で動いていない。

第1回は起動用サービスが4.425秒、216MHz制限が16.174秒で終了した。tailscaled は19.710秒、blueman-mechanism は20.362秒で準備が完了した。getty.target はほぼ変わらず、全体は2.976秒延びた。変更前の起動後にTailscaleも追加されており、差の原因は切り分けられていない。

第2回は blueman-mechanism が17.639秒、tailscaled が18.109秒で起動し、CPU制限の処理が18.215秒に始まり18.392秒に完了した。再試行はなく、起動後は ondemand で上限216MHz。第1回より合計は1.954秒、getty.target は0.170秒短かった。変更前との比較では合計は1.022秒長く、getty.target は0.195秒短い。各1回のため、差の再現性は未確認。

## 適用した変更

- systemd の初期化中、CPU のガバナーを performance にする。周波数の上限や電圧を引き上げる処理はない。
- tty1 の getty は Type=idle から simple にする。既存の初期化処理やログイン認証を保ち、端末の起動を他のジョブの実行待ちから外す。起動メッセージが重なる場合はコンソール用の変更を外す。
- getty.target 到達後、㉗の起動処理で ondemand に戻し、上限を216MHzにする。第2回用の 91-pomera-radio.conf は、blueman-mechanism と tailscaled が起動対象ならその起動処理も待つ。外部ネットワークへの接続完了は待たない。通常起動後の cpu normal / cpu eco は引き続き使用できる。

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

## ㉙-F ログイン準備とネットワーク初期化の並列化

第2回は NetworkManager の起動完了が14.288秒、その後にログインが許可され、getty.target は14.716秒だった。起動順を変えた後は boot-time でこの3点を比べる。ログイン直後にはネットワークが準備中の場合がある。

DM250 のローカルアカウント環境向け。systemd のジェネレーターが起動時と daemon-reload 時に配布版の systemd-user-sessions.service を読み、既知の After 行から network.target だけを外した一時ユニットを生成する。配布ファイルは変更しない。passwd と group の検索元が files だけでない場合や既知の定義と違う場合には生成しない。ログイン許可はシステム共通なので、ネットワーク認証が必要な環境では利用しない。認証自体や NetworkManager、SSH の起動設定は変更しない。

boot ディレクトリから実行する。

```sh
sudo sh parallel/install.sh
```

Installed の表示後に作業を保存して再起動する。元に戻すには `sudo sh parallel/install.sh remove` を実行し、再起動する。㉙-F は上記の CPU 設定とは独立しているため、すべて解除する場合は両方の remove を実行する。

㉙-F 適用後は getty.target が11.787秒、NetworkManager は14.342秒で、ログイン準備が先に完了した。第2回より2.929秒早い。起動合計は18.409秒でほぼ同じ。216MHzでの導入処理の単独測定では、定義生成0.210秒、systemd-analyze verify 3.913秒。これらは sudo の認証時間を含まない。
