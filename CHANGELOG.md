# 変更履歴

## 2026-12-24 Bluetooth の短縮コマンド

- net home でデバイスと保存済み接続先の検出を待ち、接続要求を5秒以上空けて最大3回まで再試行。Wi-Fi 接続済みの実機で net home の疎通を確認。デバイス出現遅延、初回要求失敗、圏外は模擬試験で確認。修正後、実機で `net mobile` → `net home` の切り替えに成功。復帰後は PAN が切断され、wlan0 が優先経路になり、Wi-Fi 経由の外部 TCP 接続も成功。

- net home は wlan0 が未接続なら NetworkManager に接続を要求。自動接続が始まらない場合の復旧を模擬試験で確認。

- bt と net を追加。登録、接続、状態表示、回線切り替えの使い方は [PAN 手順](pan/README.md) に記載。
- 模擬環境で Android 登録と接続、両方向の切り替え、疎通失敗時に元の回線を切らないことを確認。一時ホームでインストールを2回実行し、PATH 設定が重複しないことを確認。実機へ導入済み。新しい Bash で bt、net、bt list の実行を確認。Wi-Fi 優先のまま bt test と pomera-pan wifi-test で各回線から TCP 443 番への接続に成功。bt add による新規ペアリングは実機未確認。
## 2026-12-23 スマホ経由の通信試験（⑤）

- iPhone と Android 用の Bluetooth PAN 接続補助コマンドを追加。実機で BNEP、BlueZ、NetworkManager のプラグイン、状態表示とオフラインでのプロファイル生成を確認。
- iPhone 側からペアリングし、既存の PAN 設定を再利用。Wi-Fi を維持したまま GENERAL.IP-IFACE で取得した bnep0 に限定して外部 TCP 443 番への疎通を確認。Android、Wi-Fi 停止時の DNS、SSH・mosh、消費電力の比較は未確認。
## 2026-12-23 公開準備

- MIT ライセンスを追加し、適用範囲を明記。公開前に全コミットの収録ファイルとリモートの参照を確認。
## 2026-12-23

- [⑬ バッテリー表示](battery-bar/) を導入。fbterm の右下に残量と充電状態が表示されることを実機で確認。
- 時刻と残り時間の概算を追加。実機の疑似端末で充電中の描画を確認。放電と満充電は模擬データで確認。実際の持続時間との比較は未実施。
- uim-fep の Mozc 切り替えに Ctrl+O を追加。Ctrl+Space とともに uim-sh でオン・オフ判定を確認。

## 2026-12-20〜22

- Debian 13、Linux 6.18 の起動SDを作成。US-Dvorak と Caps→Ctrl を反映し、書き込み後の読み戻しで SHA256 一致を確認。
- 本体で fbterm 起動、Wi-Fi 疎通、PCからのSSH公開鍵ログインを確認。
