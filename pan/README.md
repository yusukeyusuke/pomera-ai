# スマホ経由の通信試験（Bluetooth PAN）

Bluetooth Classic の PAN を使う。BLE 専用の通信やスマホアプリは使わない。待機時や通信時の消費電力は未測定。携帯回線のテザリング契約とデータ使用量に注意。

## 準備

- [iPhone](https://support.apple.com/ja-jp/111785) は「設定 → インターネット共有 → ほかの人の接続を許可」をオンにして「設定 → Bluetooth」を開いておく。
- [Android](https://support.google.com/android/answer/9059108?hl=ja) は Bluetooth テザリングをオンにし、新しいデバイスとのペア設定画面を開く。
- ポメラでは BlueZ、NetworkManager の Bluetooth プラグイン、BNEP、Python 3 が必要。ポメラでリポジトリのルートから `bash pan/install.sh` を実行する。

## 日常の操作

導入後は新しいシェルを開くか、`source ~/.bashrc` を実行する。標準の登録先は iphone。Android を使うときは `bt up android` のように指定する。

| 操作 | 内容 |
| --- | --- |
| `bt` または `net` | 無線の電源、接続状態、IPv4 の経路 |
| `bt on` / `bt off` | Bluetooth 本体の電源。off は他の Bluetooth 機器も切断する |
| `bt list` | ペアリング済み機器一覧 |
| `bt add` | iphone / android を選択し、ペアリング済み一覧から登録。新規なら y を入力し、スマホ側から接続して番号を確認後に承認し、quit で一覧へ戻る |
| `bt up` / `bt down` | PAN の接続 / 切断。Wi-Fi は変更しない |
| `bt test` | PAN 経由で TCP 接続を確認 |
| `net mobile` / `net mobile android` | 指定した PAN の疎通確認後に Wi-Fi 電源を切る |
| `net home` | Wi-Fi をオンにして検出された自動接続対象の保存済み設定で最大3回接続を試み、疎通後に登録した PAN を切断。Bluetooth 本体は維持する |

切り替えは本体で実行する。SSH が切れる場合がある。home は特定の SSID に固定しない。切り替え先から 1.1.1.1:443 への TCP 接続に失敗したら元の回線の切断は行わない。両方がオンのままになる場合がある。既存の SSH セッションや DNS の継続は保証しない。

模擬試験はリポジトリのルートで `bash pan/test.sh`。短縮コマンドを外す場合は ~/.local/bin の bt と net を削除し、必要なら pomera-pan.before-shortcuts を元の名前に戻す。~/.bashrc の「# pomera-ai user commands」から直後の esac までが追加分。

## 初回ペアリング

ポメラの端末で `bluetoothctl` を起動し、次を順に実行する。

```text
power on
agent DisplayYesNo
default-agent
scan bredr
```

自分のスマホが見つかったら、アドレスを控えて `scan off`、続けて `pair AA:BB:CC:DD:EE:FF` を実行する。アドレスは自分の端末のものに置き換える。双方の数字が一致した場合だけ承認する。ペアリング成功後は `quit` で戻る。

検索で見つからない場合は bluetoothctl で `scan off`、`discoverable on` とし、スマホ側からポメラを選ぶ。両方の確認番号が一致したら承認し、`discoverable off`、`quit` で終了する。アドレスは `bluetoothctl devices Paired` で確認できる。

## 接続と確認

ポメラのローカル端末で実行する。Android では iphone を android に変える。setup は各端末につき初回のみ。権限によっては sudo が必要。

```sh
~/.local/bin/pomera-pan setup iphone AA:BB:CC:DD:EE:FF
~/.local/bin/pomera-pan up iphone
~/.local/bin/pomera-pan test iphone
```

setup は同じアドレスの PAN 設定があれば再利用し、UUID を ~/.config/pomera-pan/ 以下に記録する。既存の自動接続設定や経路は変更しない。新規作成時のみ自動接続を無効にし、メトリックを 2100 にする。test は bnep インターフェースに限定して 1.1.1.1 の TCP 443 番へ接続する。DNS、SSH、mosh の確認は別途必要。

成功後に本体で `sudo wifi_power off` を実行すると Wi-Fi 経由の管理接続が切れる。携帯回線から到達可能な接続先で試すこと。自宅LANだけで使えるIPアドレスには通常アクセスできない。

## 復旧と削除

```sh
sudo wifi_power on
~/.local/bin/pomera-pan down iphone
# 新規作成したプロファイルも削除する場合のみ
sudo nmcli con delete pomera-pan-iphone
```

ペアリングの解除は別操作。必要なら bluetoothctl で対象のアドレスを確認して remove を使う。
