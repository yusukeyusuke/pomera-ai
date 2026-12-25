# ⑲-F2-A DM250用カーネルのクロスビルド

日本版DM250用の変更前のカーネルをPCでビルドし、今後の比較に使う。
[実機と同じソース](https://github.com/ichinomoto/linux/tree/949ac8dac477f27f4ce4c8b85981f7296f12f64b)
と配布元の dm250_defconfig を使用。実機の全設定との一致は未確認。
実機はDebian GCC 14.2、今回のPCはUbuntu GCC 15.2。
既存モジュールとの混在を避けるため、リリース名に -f2a を付ける。
[RK3128のサスペンド処理](../sleep-diag/README.md)は変更しない。

## 再実行

Linux x86-64 上で実行する。Debian/Ubuntuの依存パッケージは
build-essential、bc、bison、flex、gcc-arm-linux-gnueabihf、
binutils-arm-linux-gnueabihf、libssl-dev、libelf-dev、curl、ca-certificates、
python3、util-linux。プロジェクトのルートで以下を実行する。

```sh
kernel/prepare.sh
JOBS=16 kernel/build.sh
kernel/verify.sh
```

prepare.sh は取得した圧縮ファイルを今回記録したSHA256で検査する。
既に展開したソースは上書きも再検査もしない。変更前の比較には新規作業ディレクトリを使う。
build.sh は毎回 dm250_defconfig を適用する。既定の並列数は12。
このPCではパッケージをシステムにインストールせず、.kernel-build/tools/usr に
展開したUbuntuのツールを優先し、ホストの libcrypto.so.3 を使用した。

## 出力

作業ディレクトリは .kernel-build/f2a/。以下のファイルを検査する。

- arch/arm/boot/zImage のARMイメージ識別子と vmlinux の32ビットARMヘッダー
- arch/arm/boot/dts/rockchip/rk3128-pomera-dm250.dtb の機種・PMU識別子
- .config のサスペンド関連項目と modules.order 内の全モジュールのリリース名

ビルド成果物はGit管理外。起動用SDの作成や実機へのインストールは行わない。
カーネル単体の差し替えでは既存モジュールが使えないため、起動試験には対応するモジュール一式も必要。

2026-12-25 に 6.18.63-g949ac8dac477-f2a の検査に成功。1,039個のモジュールに brcmfmac、hci_uart、tun が含まれることを確認した。実機起動は未検証。

[⑲-F2-B CPU0のSRAM待機試験](f2b/README.md)

[⑲-F2-C DDR自己リフレッシュの事前確認](f2c/README.md)
