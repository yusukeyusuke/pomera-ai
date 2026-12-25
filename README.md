# pomera-ai

[機能・検証項目一覧（①〜㉛）](ROADMAP.md)
ポメラ DM250（日本版）を Debian 13 の日本語ターミナルとして使うための設定と[変更履歴](CHANGELOG.md)。AI CLI は接続先のPCで使う想定。

## SDカードと入力設定

[配布元](https://www.ekesete.net/log/?p=9565) の DM250用 20261113版を128GBカードで使用。[導入記事](https://zenn.dev/kay1974/articles/41efcd0c579bff)も参照。ZIPのSHA256は以下のとおり。

```
8f8e2461d818e90b20c3346ecb156204fe6cd0a19ae1a70b48eaa2324483a27f
```

配布元の手順でSD全体に書き込むと既存データは消える。初回起動時に領域が拡張される。本体の内蔵ストレージへのインストールは不要。

- [keyboard](keyboard) は /etc/default/keyboard 用。US-Dvorak、Shift+2 で @、Caps Lock は Ctrl。初回作成時はSDイメージ内のコンソール用キーマップも ckbcomp で再生成した。
- [uim.scm](uim.scm) は ~/.uim 用。Ctrl+Space、Ctrl+O、全角/半角で Mozc を切り替える。Ctrl+O は端末アプリの同じショートカットと競合し得る。

既存設定を退避した上で、起動済みのポメラで反映する例。

```sh
sudo cp -n /etc/default/keyboard /etc/default/keyboard.before-pomera
sudo install -m 644 keyboard /etc/default/keyboard
sudo setupcon --save-only
[ ! -f ~/.uim ] || cp -n ~/.uim ~/.uim.before-pomera
install -m 600 uim.scm ~/.uim
```

キー配列は再起動後に確認する。日本語入力だけの変更なら fbterm の再起動で反映される。

## fbterm のステータスバー

SSH公開鍵とホスト鍵の確認を済ませたPCから実行する。接続先のホスト名は pomera を想定。

```sh
bash battery-bar/deploy.sh user@host
```

ポメラ上で直接導入する場合は `sh battery-bar/install.sh` を実行する。既存の fbterm を終了し、本体のコンソールで `source ~/.bashrc`、続けて `fbterm` を実行する。

ステータスバー左側は IPv4 の既定経路を30秒ごとに表示する。WiFi と BT（Bluetooth PAN）が両方ある場合はメトリックの小さい方を先頭に表示する。例は `WiFi +BT`。その他の経路は Other、既定経路なしは OFFLINE。インターネットの疎通や Bluetooth 本体の電源は判定しない。表示テストは `sh battery-bar/test.sh`。

専用の tmux サーバー（pomera-battery）内で uim-fep を起動する。ローカルのプレフィックスを無効にして接続先に Ctrl+B を渡す。表示例は `23:33  CHG 45% ~1h21m`。30秒ごとに本体時刻と battery --details の値を表示する。

- BAT は放電中の残り使用時間、CHG は満充電までの時間を示す。残容量または満充電までの不足分を瞬間電流の絶対値で割った概算で、負荷や充電速度に左右される。
- FULL は満充電。推定できない場合は時間を省略するか -- を表示する。

元に戻すには ~/.bashrc の「# pomera-battery」から「# end pomera-battery」までを削除してログインし直す。導入前の控えは ~/.config/pomera-battery/bashrc.before にある。

## ライセンス

本リポジトリで作成したスクリプト、設定、ドキュメントには [MIT License](LICENSE) を適用します。リンク先の記事、SDカードイメージ、同梱ソフトウェアにはそれぞれの権利者の利用条件が適用されます。

## 関連手順

- [スマホ経由の通信試験（Bluetooth PAN）](pan/README.md)

- [サスペンド復帰時の NetworkManager 対策](resume/README.md)

- [Tailscale で別の端末に接続する準備](tailscale/README.md)

- [CPUの216MHz制限と通常モードの切り替え](cpu/README.md)

- [通常起動の計測と短縮](boot/README.md)

- [本体の自動ログインとfbterm自動起動](autologin/README.md)

## 一時的なキー配列の切り替え

DM250 の本体で一般ユーザーとして `sh kb/install.sh` を実行すると、両配列を事前生成し ~/.local/bin/kb を導入する。配布イメージの ISO-8859-15 用コンソール設定を使用する。再起動時の設定は変更しない。

| コマンド | 動作 |
|---|---|
| `kb` | 本体の Q・S キーの割り当てから現在の配列を判定 |
| `kb qwerty` | US-QWERTY に変更 |
| `kb dvorak` | US-Dvorak に変更 |
| `kb toggle` | 両者を切り替え。不明な配列では中止 |

両配列とも Caps は Ctrl、Shift+2 は @。変更には sudo を使う。Linux 仮想コンソール全体に反映されるため、ポメラ側の fbterm から実行する。リモート接続先のシェルでは実行しない。戻すには `kb dvorak` または再起動。模擬試験は `sh kb/test.sh`。

- [サスペンド時の画面ロック](lock/README.md)

- [サスペンド中の電池消費を記録する sleep-log](sleep-log/README.md)

- [サスペンド中のWi-Fi電源制御](sleep-wifi/README.md)

- [サスペンド中のBluetooth電源制御](sleep-bt/README.md)
- [USB給電・復帰要因・スリープ方式の診断](sleep-diag/README.md)
- [DM250用カーネルのクロスビルド](kernel/README.md)
