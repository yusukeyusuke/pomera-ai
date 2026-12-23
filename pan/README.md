# スマホ経由の通信試験（Bluetooth PAN）

Bluetooth Classic の PAN を使う。BLE 専用の通信やスマホアプリは使わない。待機時や通信時の消費電力は未測定。携帯回線のテザリング契約とデータ使用量に注意。

## 準備

- [iPhone](https://support.apple.com/ja-jp/111785) は「設定 → インターネット共有 → ほかの人の接続を許可」をオンにして「設定 → Bluetooth」を開いておく。
- [Android](https://support.google.com/android/answer/9059108?hl=ja) は Bluetooth テザリングをオンにし、新しいデバイスとのペア設定画面を開く。
- ポメラでは BlueZ、NetworkManager の Bluetooth プラグイン、BNEP、Python 3 が必要。ポメラでリポジトリのルートから `install -Dm755 pan/pomera-pan ~/.local/bin/pomera-pan` を実行する。

## 初回ペアリング

ポメラの端末で `bluetoothctl` を起動し、次を順に実行する。

```text
power on
agent DisplayYesNo
default-agent
scan bredr
```

自分のスマホが見つかったら、アドレスを控えて `scan off`、続けて `pair AA:BB:CC:DD:EE:FF` を実行する。アドレスは自分の端末のものに置き換える。双方の数字が一致した場合だけ承認する。ペアリング成功後は `quit` で戻る。

## 接続と確認

ポメラのローカル端末で実行する。Android では iphone を android に変える。setup は各端末につき初回のみ。権限によっては sudo が必要。

```sh
~/.local/bin/pomera-pan setup iphone AA:BB:CC:DD:EE:FF
~/.local/bin/pomera-pan up iphone
~/.local/bin/pomera-pan test iphone
```

自動接続は無効。Wi-Fi のメトリック 600 に対し PAN は 2100。test は bnep インターフェースに限定して 1.1.1.1 の TCP 443 番へ接続する。DNS、SSH、mosh の確認は別途必要。

成功後に本体で `sudo wifi_power off` を実行すると Wi-Fi 経由の管理接続が切れる。携帯回線から到達可能な接続先で試すこと。自宅LANだけで使えるIPアドレスには通常アクセスできない。

## 復旧と削除

```sh
sudo wifi_power on
~/.local/bin/pomera-pan down iphone
# プロファイルも削除する場合
sudo nmcli con delete pomera-pan-iphone
```

ペアリングの解除は別操作。必要なら bluetoothctl で対象のアドレスを確認して remove を使う。
