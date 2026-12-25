# ⑲-F2-C DDR自己リフレッシュの事前確認

2026-12-26。F2-BでCPU0がSRAMのWFIから戻っても、ほかのCPUとDMAは
外部RAMを使用できる。F2-Bの呼び出し元も通常のスタックを使用する。
このまま手動でRAMのクロックを止めると、動作を継続できないおそれがある。
まずコントローラーの自動待機設定を確認する。

## 読み取り

試験用SDで `sudo python3 -I ddr-status.py` を実行する。
ファイルが手元にない場合は、DM250（日本版）で次の1行でも同じ2値を確認できる。

```sh
sudo python3 -c 'import mmap; f=open("/dev/mem","rb"); r=memoryview(mmap.mmap(f.fileno(),4096,access=mmap.ACCESS_READ,offset=0x20004000)).cast("I"); print(hex(r[31]),hex(r[2]))'
```

表示された2値はPC上でも `kernel/f2c/ddr-status.py MCFG1の値 STATの値` で解釈できる。
引数ありでは機器にアクセスしない。MCFG1の下位8ビットがSR_IDLE。
旧版では0が自動自己リフレッシュ無効、1が32 DDRクロック分のアイドル設定。
STATの下位3ビットが3ならアクセス状態、5なら低電力状態。
lp_trig はビット6〜4。通常起動時の瞬間値だけではサスペンド中の滞在状態は判定できない。

## 根拠と制約

- [旧版の物理アドレス定義](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/include/linux/rockchip/iomap.h)でRK312XのDDR PCTLはRK3036と共通の0x20004000。
  [レジスター構造体](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/ddr_rk3126.c#L275-L319)でSTATは+0x08、MCFG1は+0x7c。
- [旧実装](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/ddr_rk3126.c#L895-L928)はAccessへの遷移時に設定を反映する。
  [Rockchip 4.4版](https://github.com/rockchip-linux/kernel/blob/develop-4.4/drivers/devfreq/rockchip_dmc.c#L2209-L2245)はファームウェアとの共有メモリとSMCを使う。F2-Bでの利用可否は未確認。
- [今回のARMカーネル](https://github.com/ichinomoto/linux/blob/949ac8dac477f27f4ce4c8b85981f7296f12f64b/arch/arm/mm/mmap.c#L158-L175)の通常のreadはRAM先頭より下を拒否する。
  実機でもodは不正なアドレスで失敗した。読み取り専用のmmapで32ビット単位の値を読む。
