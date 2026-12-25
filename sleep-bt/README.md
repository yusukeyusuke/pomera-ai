# ⑲-C サスペンド中の Bluetooth 電源制御

DM250 の内蔵 Bluetooth がハードウェアと BlueZ の両方でオンの場合、通常のサスペンドに合わせて配布元の bluetooth_power で停止する。停止した場合だけ電源を復旧する。ペアリング情報は削除しない。Bluetooth キーボードや音声、PAN は一度切断される。PAN を再接続する場合は `bt up` または `bt up android` を使う。

## 導入

本体から `sudo sh ~/.local/share/pomera-sleep-bt/install.sh` を実行する。リポジトリからは `sudo sh sleep-bt/install.sh`。再起動は不要。⑲-B との併用時は systemd のドロップイン順で Wi-Fi、Bluetooth の順に停止し、復帰時も Wi-Fi、Bluetooth の順に電源を戻す。⑲-A の測定は両者の停止後から再投入前まで。設定の確認は `systemctl show systemd-suspend.service -p ExecStartPre -p ExecStopPost`。

## 比較

1. 両無線がオンで Wi-Fi に接続した状態でふたを閉じ、短時間で開いて復帰を確認する。
2. `cat /run/pomera-sleep-bt.last` で直近の処理を確認する。再起動や次のサスペンドで失われる。pre が `wifi=off bt=off stopped` で post が `wifi=on bt=on restored` なら両方のドライバが停止・復帰した。ネットワークの再接続は `bt` で別途確認する。ドライバの状態だけでは共有電源の物理的な遮断は断定できない。
3. 給電を外し、ほかの条件をそろえて長時間測定する。`sleep-log 5` の平均電流を⑲-Bと比較する。pre が skipped、restored、restore-failed の回は比較対象外。

復旧時は `sudo bluetooth_power on` を使う。⑲-C だけ外すには `sudo sh ~/.local/share/pomera-sleep-bt/install.sh remove`。⑲-A と⑲-B は残る。模擬試験は `sh sleep-bt/test.sh`。

### 復帰の判定

復帰時は内蔵ドライバと BlueZ の Powered を両方確認する。電源投入コマンドがタイムアウトしても、両方がオンであれば復帰成功とする。確認できなければ restore-failed が残る。再インストール時に既に復帰した場合の印を解除し、次のサスペンドでは直前の状態を改めて判定する。
