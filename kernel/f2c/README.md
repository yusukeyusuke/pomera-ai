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

## 2026-12-26 実機の起動中の値とs2idle観測

試験用F2-Bでの報告は MCFG1=0、STAT=3。読み取り時点ではSR_IDLE=0でAccess状態。
F2-Bのボード定義に rk3128-dmc はなく、追加したSRAM待機処理にもDDR設定の変更はない。
この結果だけでは待機中に設定が変わる可能性は排除できない。

[RK3128 TRM 第5章](https://rockchip.fr/RK312X%20TRM/chapter-05-general-register-file%28grf%29.pdf)
のGRF_SOC_CON2（0x148）bit 0も確認する。1ならハードウェアの低電力要求を拒否する。
0でも低電力状態への移行を保証しない。[旧ドライバー](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/ddr_rk3126.c#L895-L963)
では設定変更前に自動待機を抑止し、コントローラーをConfig状態に移す。
通常稼働中のMCFG1の直接変更は試していない。

### 試験用モジュール

PCでF2-Bビルド後に `kernel/f2c/build.sh` を実行する。
出力の .kernel-build/f2c/pomera_ddr.ko は対応するF2-B試験機だけに転送する。
未保存の作業を保存し、端末でモジュールを置いたディレクトリから実行する。

```sh
sudo insmod ./pomera_ddr.ko
# ふたを閉じて約30秒待ち、開いて復帰する
sleep-diag
for f in /sys/module/pomera_ddr/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sudo rmmod pomera_ddr
```

標準のトレースポイントで machine_suspend のs2idle区間を検出し、CPU0のアイドル入口・出口で
PCTLとGRFを読み取る。タイマーを追加せず、ハードウェアに書き込まない。
数値は読み込み後の累計。windows は区間数、entries と exits は入口・出口の観測数。
sr_nonzero は SR_IDLE が非ゼロ、low_power は STAT下位3ビットが5、denied は
GRF_SOC_CON2 bit 0 が1だったサンプル数。first_cfg、last_cfg は最初と最後のMCFG1。
観測数がゼロなら判定不可。入口と出口の間の状態は測れず、読み取り自体も動作に影響する。
低電力状態の滞在時間や自己リフレッシュの成立はこの測定だけでは判定できない。
外部モジュールのためロードするとカーネルに外部モジュール使用フラグが残る。再起動で解除される。

## 2026-12-26 開閉試験

直近のサスペンドは28.5秒で成功。ふたの割り込みは1回増加。
モジュール読み込み後の累計はs2idle区間2回、CPU0待機入口115回、出口117回。
区間の開始と終了はCPU0の待機と同期しないため、入口と出口は一対一で集計できない。

232サンプルすべてでSR_IDLEは0。低電力状態とハードウェア低電力要求の拒否設定は
いずれも観測されず、最初と最後はAccess状態。待機の境界で自動自己リフレッシュの
有効化を確認できなかった。待機中の連続測定ではなく、消費電流への寄与も不明。
設定変更前に、RK3128での設定反映条件と全CPU・DMAのアクセス制御を確認する。

## 2026-12-26 自動自己リフレッシュを設定する前の確認

[旧版のidle_port](https://github.com/ichinomoto/dm200_debian_kernel/blob/fa1449cb3ee197247c163383a1eb7dcef0bc0698/arch/arm/mach-rockchip/ddr_rk3126.c#L1968-L2010)
は周辺機器と通電中のVIO、VPU、GPUにバス停止を要求し、確認を待つ。
旧版の周波数変更ではCPUの待避とSRAM上での実行も行う。参考として
[RK3308の同系コントローラーの仕様](https://rockchip.fr/Rockchip%20RK3308%20TRM%20V1.1%20Part2.pdf)
ではAccess中に書けるのはSCFGとSCTLに限られ、Config中は通常のメモリ取引が止まる。
別SoCの資料なので、RK3128での動作をこれだけで保証できない。

更新した pomera_ddr は、前述のカウンターに次の観測値を加える。
初版がロード済みなら rmmod してから新しいモジュールをロードする。
今回の転送先のファイル名は check.ko、モジュール名は pomera_ddr のまま。

- online は区間開始時のCPUマスク。各CPUのアイドル出入りを記録し、
  CPU0が入った時点で全オンラインCPUのフラグが立っていた回数が all_idle。
  フラグの初期化時点ですでに待機していたCPUは次の入口まで数えられない。
- PMU+0x08の電源状態とGRF+0x14cのidle、ackを読む。周辺機器は常に対象で、
  VIO、VPU、GPUは電源オフなら除く。対象のidleとackが全て立った観測回数が bus_idle。
  missing は不足したポートの累積ORで、下位から順に周辺機器=1、VIO=2、VPU=4、GPU=8。
- coincident はCPU0の入口で両条件が重なった観測回数。first_scfg、first_mcfg、
  first_noc、first_domains は最初のSCFG、MCFG、GRF_SOC_STATUS0、PMU電源状態。
- 観測は同時刻の保証も、他CPUやDMAの再開を防ぐ効力も持たない。ゼロは未観測を表す。
  正の値であってもDDRの書き換え許可には使わない。割り込みの禁止、全CPUの待避、
  バス停止の要求と応答確認、SRAM内で完結する復帰経路を別途検証する必要がある。

PCでは `kernel/f2c/test.sh` で電源状態8通り、idleとack各16通りの組み合わせと
模擬トレースを検査する。実機のDDR、PMU、GRFに書き込む機能は含まない。

## 2026-12-26 バス待機の実測

24秒のサスペンドが成功。s2idle区間1回、CPU0の入口92回中72回で4コアの
待機フラグが揃った。入口と出口の計185サンプルで、対象バスの待機と応答が
揃った回数は0。欠けていたのはPERIのみ（missing=1）。初回はVIO、VPU、GPUが
電源オフで、PERIの待機・応答・停止要求はいずれも0だった。SR_IDLEは全サンプルで0。

この試験では停止要求を発行していない。応答がないことからDMAの継続や
特定機器の異常は推定できない。受動観測だけでDDR設定を変更できる条件は得られなかった。
次の検討対象は、PERIを止めてもCPUから要求を解除できる経路と、応答待ちの
タイムアウト時に元の状態へ戻す手順。DDR設定の変更やバス停止は行っていない。

## 2026-12-26 PERI単独の停止・解除試験

pomera_peri.ko は前の観測専用モジュールと異なり、PERIの停止要求を実際に変更する。
試験用F2-B、DM250日本版、手動ロード専用。永続化しない。
[RK3128のクロック定義](https://github.com/ichinomoto/linux/blob/949ac8dac477f27f4ce4c8b85981f7296f12f64b/drivers/clk/rockchip/clk-rk3128.c)
では制御レジスターの pclk_grf は pclk_cpu 配下。旧版の一括クロック操作は使わず、
PERI、AXI、NIU、GRFのゲートが閉じていれば試験を中止する。

- 次の s2idle の suspend_noirq で一度だけ stop_machine を使い、他コアの通常処理を
  止めた状態でCPU0が実行する。DMAがすべて停止済みとは仮定しない。
- 既存の要求、idle、ack が残っていれば書き込まない。GRF_SOC_CON2 は上位の
  書き込みマスクを使い、bit 12 だけを変更する。GRF_SOC_STATUS0 のbit 23と15が
  ともに1になるのを確認し、すぐ要求を解除する。スリープ中には保持しない。
- 応答待ちは最大4096回。失敗時も解除し、要求、idle、ackがすべて0になったかを
  検査する。解除は最大2回、各4096回まで確認する。エラー時はサスペンドを中止する。
  MMIO読み取り自体の停止には対応できない。フリーズや未保存データ消失のリスクがある。
- DDR、クロック、電圧には書き込まない。CPUは通常RAMから実行する。
  この試験だけではDDRをConfig状態へ移す条件は揃わない。

PCで `kernel/f2c/test.sh` と `kernel/f2c/build.sh` を実行し、
.kernel-build/f2c/pomera_peri.ko を試験機に転送する。
作業を保存し外付けUSB機器を外す。前の pomera_ddr がロードされている場合だけ
`sudo rmmod pomera_ddr` を行い、転送先で以下を実行する。

```sh
sync && sudo insmod ./pomera_peri.ko arm=1
# 一度ふたを閉じ、約30秒後に開く
for f in /sys/module/pomera_peri/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_peri
```

attempted=Y、outcome=0 が停止・解除確認済み。outcome が -115 なら未実施、
-11 はクロック条件不成立、-16 は既存要求等、-110 は停止応答待ちの上限、
-5 は要求読み戻し失敗、-117 は解除未確認。異常時は再試行せず状態を確認する。

### 実機結果（2026-12-26）

F2-Bで1回成功。停止要求の前後でGRF_SOC_CON2は0x0084 → 0x1084 → 0x0084。
停止時と解除後のGRF_SOC_STATUS0の差はPERIのidleとackの2ビットだけで、
両方とも1から0へ戻った。停止・解除とも最初のポーリングで確認、解除の再試行なし。
続くs2idleを含めて52.7秒で復帰し、SSH再接続に成功。PERIは待機に入る前に解除した。
DDR設定の変更、他コアのSRAM待避、電流低下、繰り返し時の安定性は未検証。

## 2026-12-26 4コアのSRAM待避・解除試験

pomera_park.ko は、日本版DM250のF2-Bで次のs2idleの suspend_late に一度だけ実行する。
CPU0〜3が全てオンラインで、割り込みを禁止した stop_machine のコールバックから
同じSRAM上の命令列を実行する。PERI、DDR、クロック、電圧の設定には触れない。

- コードはF2-Bの保護付き第2ページ。共有領域は第1ページの汎用プールから32バイトを
  確保し、先頭16バイトのSMP予約と重ならないことを確認する。各CPUは自分の1ワードだけを書く。
- CPU1〜3は到着を記録し、CPU0は全員が揃ったら解除を通知する。
  各CPUが最大65,536回で待ちを打ち切る。成功時は4コアの戻り値と共有領域を照合する。
  試験後は両領域を解放する。後続のF2-Bの prepare でCPU0用の命令を再配置できる。
- 命令列はスタックを使用しない。入口・出口のCコードは通常RAMを使用する。
  変換テーブルの参照やキャッシュの書き戻しなど、物理的なDDRアクセスの停止は保証しない。
  タイムアウト時も通常RAMへ直接戻るため、この試験のままDDRを止めてはならない。

PCでは `kernel/f2c/build.sh` の後、PythonのUnicornとARM用binutilsで
`kernel/f2c/test_park.sh` を実行する。リンク後のモジュールから抽出した命令を
SRAM相当の8KiBだけが見える環境で実行し、4コアの順列24通り、1コア欠落4通りを検査した。
エミュレーションは実機のバス遅延やメモリ順序の検証を含まない。

実機はフリーズに備えて作業を保存する。試験用SDで以前の pomera_peri が
ロードされていれば `sudo rmmod pomera_peri` で外す。転送先で次を実行する。

```sh
sync && sudo insmod ./pomera_park.ko arm=1
# ふたを一度閉じ、約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
```

attempted=Y、outcome=0、completed=15 が4コアの成功条件。
completed はCPUごとの完了ビット、mail_offset はSRAM先頭からのバイト数。
スリープ時間全体をSRAMで過ごしたことを示す値ではない。

実機1回で4コアの完了を確認。outcome=0、completed=15、命令列132バイト、
共有領域は先頭から16バイトの位置。17.1秒のサスペンド後にSSHで再接続できた。
F2-BのCPU0待機カウンターも試験前433から491に増加した。PERIとの同時試験、
DDR設定の変更、電流への影響、長時間の安定性は未検証。

## 2026-12-26 4コアのSRAM待避とPERIの同時試験

更新版 pomera_park.ko は peri=1 を追加した場合だけ suspend_noirq で
4コアの合流とPERI停止・解除を続けて行う。未指定では従来のCPU単独試験になる。
試験機へは旧ファイルと区別して combined.ko の名前で転送する。

- CPU0は3コアの到着を確認後、SRAMからGRFのPERI要求ビットだけを操作する。
  ackとidleの成立を待ち、直後に解除する。要求が読み戻せない場合や応答待ちが
  4096回に達した場合も解除処理に進む。解除は最大2回、各4096回まで確認する。
- CPU1〜3は最大524288回、SRAM内で解除通知を待つ。タイムアウトすれば失敗扱い。
  MMIOアクセス自体の停止や実時間での応答上限は保証できない。
  DDRには書き込まない。DDRを停止した状態ではこのタイムアウト処理は使えない。
- CPU0の単独待機と実行ページが重なるので試験時は無効にする。
  F2-Bの s2idle prepare は suspend_noirq より先にこのページを確保するためである。

PCでは kernel/f2c/test_park.sh でリンク後の376バイトのARM命令列を検査。
CPU単独28通りに加え、同時試験の24順列、1コア欠落4通り、バスの異常・再試行8通りに合格。
模擬GRF書き込み時に3コアが到着済みで、CPU0がまだ解除を通知していないことも検査する。

試験SDで作業を保存し、外付けUSB機器を外す。以前の試験用モジュールが残っていれば
先に外してから、転送先で次を実行する。初期値は単独待機無効。

```sh
echo 0 | sudo tee /sys/module/pomera_sram/parameters/enabled
sync && sudo insmod ./combined.ko arm=1 peri=1
# 一度ふたを閉じ、約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
# 試験前に単独待機を有効にしていた場合のみ戻す
echo 1 | sudo tee /sys/module/pomera_sram/parameters/enabled
```

成功時は peri=Y、attempted=Y、outcome=0、completed=15、leader=1。
requested のbit 12が1、active が0x808000、releasedのbit 12とfinalのbit 23・15が0。
leader が3なら合流待ち失敗、4は既存要求等、5は要求読み戻し失敗、6は応答なし、
7は解除未確認、8はクロック条件不成立。異常時は再実行せず記録を確認する。

実機1回で同時試験に成功。全4コアが完了し、CPU0はPERIの要求とidle・ackの
成立を確認。要求レジスターは0x1084から0x0084へ戻り、idleとackも解除された。
サスペンド記録は75.8秒でSSH再接続を確認。PERI停止はサスペンド開始前の短時間のみ。
F2-B単独待機のカウンターは491のまま。DDR停止への対応、電流低下、反復安定性は未検証。

## 2026-12-26 DDRの設定モード往復試験

F2-B試験機専用。更新版 pomera_park.ko を ordered.ko として転送する。
config_cycle=1、peri=1、arm=1、after_vio=1 の明示時のみ、次の s2idle の前に1回、
SCTLで Access → Config → Access の遷移を要求する。MCFG1とMCFGには書き込まない。
自己リフレッシュはまだ有効化しない。既存の2モードも選択可能。

1. 4コアがSRAM上で合流し、PERIのidleとackを確認する。VIO、VPU、GPUの
   電源オフ、GRFの下位3ビット、PCTLのAccess、MCFG1=0も必要。
2. CPU0が追加の合図を出し、CPU1〜3の全員が独自のタイムアウトを解除したと
   応答してから先に進む。合図が揃わない場合はDDRを操作しない。
3. GRF_SOC_CON2のbit 0で自動低電力要求を一時抑止し、Accessを再確認する。
   CFGとGOの間は、命令列からの明示的なデータアクセスをPCTLに限定する。
   Accessを確認したらGRFの抑止を解除し、PERIを戻してから各CPUを解放する。
4. 4096回のポーリングを超えた場合は異常扱い。Configで止まった場合にGOを再要求する。
   Accessが確認できなければ、他コアを通常RAMへ戻さずSRAMで待ち続ける。
   MMIO停止、ページテーブル参照、キャッシュの動作などによってもフリーズし得る。
   強制電源断によるデータ消失の可能性があるため、日常用カードでは実施しない。

試験機で作業を保存し、USB機器を外す。CPU0単独待機は無効にしておく。
以前の pomera_park が残っている場合のみ外してから、転送先で以下を実行する。

```sh
echo 0 | sudo tee /sys/module/pomera_sram/parameters/enabled && sync && sudo insmod ./ordered.ko arm=1 peri=1 config_cycle=1 after_vio=1
# 一度だけふたを閉じ、約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
```

同時試験の成功条件に加えて after_vio=Y、vio_links=2、config_cycle=Y、before=3、config_seen=1、after=3、
cfg_before=cfg_after=0 を確認する。leader=9 は前提不一致、10 は追加合流失敗、
11 は抑止確認失敗、12 は遷移遅延または未成立、13 は抑止解除の未確認。
失敗時は再試行せず結果を保存する。

PC上でリンク後の832バイトをエミュレート。初回にPERI解除判定用のマスクが
上書きされる不具合を検出し、解除時にマスクを再設定して修正した。
既存64ケースと、DDR試験の24順列、拒否・復旧8例、Accessに戻らない1例を検証。
最後のケースでは模擬実行の上限まで4コアがSRAM内に留まったことを確認した。

実機初回は leader=9 で中止。PERIの要求は0x1084から0x0084に戻り、idleとackの
解除も確認した。SCTLへの書き込みには到達せず、サスペンドは不成立。
前提条件を順に調べるため、未取得の before も0になる。STAT=0とは断定できない。

### 読み取りだけで前提条件を比較する

更新版を observe.ko として転送。既存の pomera_park を外してから実行する。

```sh
sudo insmod ./observe.ko observe=1
# 一度ふたを閉じて約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
```

observe は arm、peri、config_cycle と併用できない。SRAM待避や停止要求を行わず、
自ドライバーの suspend_noirq と最初の machine_suspend 入口で読み取る。
attempted と sampled がともに Y なら、以下の2列を比較できる。
outcome=0 は採取完了を示す。サスペンドの成否は sleep-diag で別途確認する。

| 対象 | noirq | 待機入口 | 往復試験の必要値 |
|---|---|---|---|
| PMU電源状態 bits 3:1 | early_pd | late_pd | 14 |
| GRF_SOC_CON2 bits 2:0 | early_gate | late_gate | 4 |
| PCTL STAT | before | after | 3 |
| PCTL MCFG1 | cfg_before | cfg_after | 0 |

実機で36.5秒のサスペンドとSSH復帰を確認。電源状態は6 → 14で、
VIOのbit 3だけが後から立った。GRFは4 → 4、STATは3 → 3、MCFG1は0 → 0。
この回では suspend_noirq 時点でVIOが通電中だった。前回の拒否と整合するが、
PERI停止中の同時測定ではない。次はVIO停止後に試験処理が呼ばれる順序を
読み取りだけで検証し、VIOの電源条件は維持する。

### VIOの休止処理後に観測する

F2-B試験機向け。更新版を order.ko として転送する。作業を保存し、
以前の pomera_park があれば外してから次を実行する。

```sh
sudo insmod ./order.ko observe=1 after_vio=1
cat /sys/module/pomera_park/parameters/vio_links
# この試験機で2を確認後、一度ふたを閉じて約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
```

after_vio は観測とDDR往復試験で使用できる。デバイスツリーの先頭の power-domains 指定が
RK3128のVIOであるプラットフォームデバイス（この機体ではVOPとPHY）を
診断デバイスの consumer として登録する。対象が0件、4件超、または
リンク作成失敗ならロードを中止する。DL_FLAG_STATELESS を使い、
ランタイムPMの参照は増やさない。電源オフを強制せず、実際に切れたかは
early_pd で確認する。モジュールを外すとリンクを削除する。
デバイスリストの並びまで元に戻すには再起動する。自動ロードは設定しない。

2026-12-26、実機で vio_links=2。電源状態は14 → 14となり、noirqの
観測時点で既にVIOが停止していた。GRFは4 → 4、STATは3 → 3、MCFG1は0 → 0。
82.5秒のサスペンドとSSH復帰を確認。PERI停止やDDR遷移を伴う試験は未実施。

### VIO休止後のDDR往復試験

更新版では上記の往復試験に after_vio=1 を必須とし、VIOのリンクが2件揃うまで
試験を有効にしない。リンク数が異なるとロードに失敗する。実行直前にも
SRAM上で電源状態等を再確認する。旧版の cycle.ko は使用しない。

2026-12-26、F2-B実機で1回成功。vio_links=2、leader=1、completed=15、
outcome=0。STATは3 → 1 → 3（Access → Config → Access）、
MCFG1は前後とも0。PERI要求は0x1084 → 0x0084に戻り、idleとackも解除された。
往復は待機に入る前に終了し、その後46.0秒のサスペンドとSSH復帰を確認した。
このモードでは観測専用の sampled、early_pd、late_pd は使わない。
試験は1回限りで、モジュールを外すまでリンクは残る。自己リフレッシュの
有効化、消費電流の変化、繰り返しの安定性は未検証。

### 2026-12-26 Config内だけでSR_IDLEを書き戻す

32GBのF2-B試験機専用。更新版を sr.ko として転送。通常の往復試験には
MCFG1への書き込みはない。追加の sr_probe=1 でのみ、Configに入ってから
MCFG1全体が0であることを再確認し、1を書いて読み戻し、直ちに0に戻す。
旧実装のbit 31は立てない。1のままGOを発行せず、GRFの抑止も継続する。
これは設定レジスターの読み書きの試験で、実際の自己リフレッシュ動作は測れない。

0を読み戻せない間はSRAM内で復元を繰り返す。フリーズや強制電源断による
データ消失の可能性がある。作業を保存し、USB機器を外して以前の
pomera_park をアンロードする。自動ロードは設定しない。

```sh
echo 0 | sudo tee /sys/module/pomera_sram/parameters/enabled && sync && sudo insmod ./sr.ko arm=1 peri=1 config_cycle=1 after_vio=1 sr_probe=1
# 一度だけふたを閉じて約30秒後に開く
for f in /sys/module/pomera_park/parameters/*; do echo "${f##*/}=$(cat "$f")"; done
sleep-diag
sudo rmmod pomera_park
```

往復試験の成功条件に加えて sr_probe=Y、probe_state=2 を確認する。
0と1は書き戻し成功の記録なし、3は読み戻し不一致または復元の再試行あり。
失敗時は再実行しない。リンク後の936バイトで既存の模擬試験に加え、
CPU起動24順列、異常10例、0に戻らない1例を検証。最後の例では模擬実行の
上限までGOを発行せず、全コアがSRAM内に留まった。

F2-B実機で1回成功。probe_state=2、cfg_before=cfg_after=0、
STATは3 → 1 → 3、leader=1、completed=15、outcome=0。
PERIの解除と32.8秒のサスペンド後のSSH再接続を確認。
サスペンド中はSR_IDLE=1を維持しておらず、低電力状態への移行と電流は未測定。
