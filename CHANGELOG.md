# 変更履歴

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
