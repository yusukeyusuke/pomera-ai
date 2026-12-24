# ⑮ サスペンド時の画面ロック

Debian の [physlock](https://github.com/xyb3rt/physlock) を使って、スリープ前に本体の仮想端末をロックする。既存の fbterm と tmux のセッションを終了せず、アクティブな端末の Linux ユーザーのパスワードで解除する。SSH やネットワークを遮断する機能はない。

**⑪の自動ログインが有効だと、再起動した人がそのままログインできる。** 持ち出し時の盗難対策には自動ログインの解除も検討する。SDカードの取り外しやデータの読み出しに対する保護には暗号化が別途必要。

## 導入

ポメラのローカルシェルで作業を保存し、Wi-Fi と別端末からの SSH 接続を維持しておく。キー配列は `kb` で確認する。日本語入力は解除画面に引き継がれない。パスワードが不明な場合は開始しない。

リポジトリの lock ディレクトリ、または配置済みの ~/.local/share/pomera-lock で、一般ユーザーとして実行する。

```sh
sh install.sh
```

必要なら apt で physlock を導入する。まず手動でロックし、パスワードで解除して元の画面に戻れることを確認する。確認に成功した場合だけ yes と答える。再起動は不要。既に有効な設定を再テストする場合は先に解除する。

## 仕組みと確認

physlock -d はロックの準備後に親が終了する。Type=forking、Before=sleep.target、RequiredBy=sleep.target を組み合わせ、ロックの起動に失敗した場合はスリープ開始を止める。ふたを閉じたのにサスペンドしない場合は、本体を収納せず設定とログを確認する。systemd の sleep.target を通る休止操作も対象になる。

- 手動でロックするには本体で `sudo systemctl start pomera-lock.service`。
- 自動ロックのテストはふたを閉じて開き、ロック画面が出ること、解除後に元の作業とキー入力が戻ることを確認する。電源ボタンの短押しも同じ経路を使う。
- 確認は `systemctl is-enabled pomera-lock.service`。解除後に inactive になるのは正常。ログは `sudo journalctl -b -u pomera-lock.service --no-pager -n 15`。
- 解除後に自動ロックを外すには同じディレクトリで `sh install.sh remove`。physlock パッケージ自体は残す。
