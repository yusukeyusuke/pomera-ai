# サスペンド後の NetworkManager 復帰

[参考記事](https://zenn.dev/kay1974/articles/41efcd0c579bff) の Wi-Fi 復帰問題のうち、サスペンド後も NetworkManager が asleep に残る症状を対象にする。端末で logind と journald の watchdog は各3分だった。サービスの監視設定は維持する。

systemd-suspend.service が戻った後に Type=exec のサービスを起動する。通常の復帰通知を待つため6秒後に D-Bus で状態を読み、State が 10 かつ NetworkingEnabled が true のときだけ Sleep(false) を1回送る。3秒後も asleep の場合は失敗を記録する。無線の電源、保存済み接続の設定、PAN は変更しない。圏外、認証エラー、ドライバ障害は対象外。休止状態への移行（hibernate）は対象外。

## ポメラでの導入と確認

リポジトリのルートで以下を実行する。既に同名の独自設定がある場合は事前に退避する。

```sh
sudo sh resume/install.sh
systemctl is-enabled pomera-resume.service
```

再起動は不要。Wi-Fi 接続中にふたを閉じ、4分以上経ってから開く。10秒程度待ってから確認する。

```sh
nmcli general status
bt
sudo journalctl -b -u pomera-resume.service --no-pager -n 12
```

通常の復帰では起床要求は出ない。処理終了後の inactive (dead) は正常。手動復旧が必要なら本体で `net home` を使う。PAN を維持したい場合はこのコマンドでの切り替えを避ける。

解除は `sudo sh resume/install.sh remove`。模擬試験は `sh resume/test.sh`。ポメラのユーザー領域に配置した場合は resume/ を ~/.local/share/pomera-resume/ に読み替える。
