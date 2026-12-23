# ㉓ ポメラから Tailscale で接続する

DM250 の Debian 13（armhf）と /dev/net/tun が前提。[公式リポジトリ](https://pkgs.tailscale.com/stable/#debian-trixie) の鍵を照合し、APT の署名検証を通して導入する。鍵が変更されていたら公式の情報を確認してから更新する。

ポメラの一般ユーザーで `sh tailscale/install.sh` を実行する。単体で ~/.local/bin/ts-install に配置した場合は `~/.local/bin/ts-install`。管理者パスワードと初回認証は手元で扱う。表示される認証先を別の端末のブラウザで開いて接続先と同じネットワークを選ぶ。URL や鍵を共有しない。

[DNS 設定](https://tailscale.com/docs/reference/tailscale-cli/up) は既存のものを維持するため --accept-dns=false で起動する。接続先は Tailscale IPv4 アドレスを指定する。新規にサブネットルートや出口ノードを公開しない。

## Tailscale 上の端末名

本体のホスト名を維持したまま変更する場合は、認証後に `sudo tailscale set --hostname=my-pomera` を実行する。my-pomera は希望の名前に置き換える。変更後は `tailscale status` と `hostname` で確認する。

## 確認

DEST_IP に接続先の Tailscale IPv4 アドレスを設定する。

```sh
tailscale ip -4
tailscale status
tailscale ping --c 3 "$DEST_IP"
```

ping は端末間の疎通確認。シェルを利用する場合は接続先で SSH サーバーとアクセス許可が別途必要。mosh は SSH に加え UDP 通信も必要になる。携帯回線に切り替えた後も同じ Tailscale IP を使う。

一時切断は `sudo tailscale down`、既存の設定での再開は `sudo tailscale up`。端末の登録解除時は `sudo tailscale logout` を実行して管理画面でも端末を確認する。SD カードには端末の認証情報が残るため、認証後のディスクイメージを共有しない。

## iptables に候補がない場合

旧版のスクリプトで Tailscale だけを対象に APT を更新すると、Debian の索引が消える場合がある。配布元の設定が残っていれば、`sudo apt-get update` で全体を更新し、`apt-cache policy iptables` で候補があることを確認する。修正版は全体を更新するので、そのまま再実行できる。
