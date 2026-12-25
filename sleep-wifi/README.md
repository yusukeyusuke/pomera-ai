# ⑲-B サスペンド中の Wi-Fi 電源制御

DM250 の配布イメージの wifi_power を使用する。Bluetooth、USB、CPU、認証設定は変更しない。Wi-Fi と Bluetooth は電源を共有するため、Wi-Fi の制御停止だけで電源回路全体がオフになるとは限らない。

## 導入

ポメラの本体で `sudo sh ~/.local/share/pomera-sleep-wifi/install.sh` を実行する。リポジトリからは `sudo sh sleep-wifi/install.sh`。再起動は不要。実機をサスペンドしない模擬試験は `sh sleep-wifi/test.sh`。

systemd-suspend.service の ExecStartPre で、Wi-Fi のハードウェアと NetworkManager の無線設定が両方オンのときだけ復旧用の目印を /run に置き、wifi_power off を実行する。既に無効なときはそのままにする。通常のサスペンドに限り、⑲-A の開始記録より前に停止し、終了記録の後に ExecStopPost で wifi_power on を実行する。サスペンドの失敗時にも復旧を試みる。接続先は NetworkManager の自動接続設定に従う。SSH は途切れることがある。

## 確認と比較

1. Wi-Fi がオンの状態で短くふたを閉じて開く。解除後、少し待って `bt` と `wifi_power status` で接続と電源を確認する。
2. `sudo journalctl -b -u systemd-suspend.service -n 30 --no-pager` で Wi-Fi off for suspend と Wi-Fi restored を確認する。Skip や復旧エラーがある回は比較から除く。
3. 充電ケーブルを外し、Bluetooth など他の条件はできるだけ変えずに一晩測る。`sleep-log 5` で平均消費電流を比較する。初回の目安は約102mA。履歴自体には Wi-Fi のオン・オフは記録されない。

## 復旧と解除

復帰時に Wi-Fi が戻らない場合は本体から `sudo wifi_power on`、必要に応じて `sudo nmcli device connect wlan0`。自動制御の解除は `sudo sh ~/.local/share/pomera-sleep-wifi/install.sh remove`。⑲-A と⑨は維持される。
