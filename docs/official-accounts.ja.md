# チャットは使えるのに、Weixin の公式アカウントの記事が開かない

[简体中文](official-accounts.zh-CN.md) · **日本語** · [English](official-accounts.en.md) · [プロキシの設定手順](relay.ja.md) · [使い方](README.ja.md)

Windows 版 Weixin 4.2.1.11 で、チャットの画像を受信できるようになったあと、公式アカウント（公众号）の記事を開くと `ERR_CONNECTION_RESET` が出ました。一覧には記事の見出しが並んでいるのに、サムネイルは灰色のまま。そこで、ローカルプロキシに使っていた sing-box 1.14.10 が、どのプロセスからの接続を受け付け、どこに名前解決を依頼していたかを順に調べました。

## 最初の手掛かりは、転送されなかった 118 件

プロキシを経由せずに IPv4 で `https://mp.weixin.qq.com/` に接続すると、HTTP 200 が返りました。確認できたのはサイトのトップページまでです。次に、プロキシで受け付けた接続要求と転送先の記録を照合しました。

| 宛先 | 本体以外のプロセスからの接続要求 | 対応する転送記録 |
| --- | ---: | ---: |
| 記事の配信先 `mp.weixin.qq.com` | 105 件 | 0 件 |
| 画像の配信先 `mmbiz.qpic.cn` | 13 件 | 0 件 |

再試行などで 1 本の記事から複数の接続要求が発生します。当時の許可リストに登録されていたのは `Weixin.exe` だけでした。この環境ではアプリ内ブラウザーの通信を補助プロセス `WeChatAppEx.exe` が担当しており、同じウィンドウで記事を開いても、その接続は名前解決の前にプロキシで拒否されていました。

## IPv4 アドレスを調べるとき、どの DNS サーバーに聞くのか

別のポートで検証用のプロキシを起動し、そこだけで `curl.exe` を許可しました。それでも接続はリセットされ、今度は sing-box の名前解決で `REFUSED` が返りました。そこで同じドメインの A レコードを、使用中のアダプターに設定された DNS サーバーごとに問い合わせました。IPv6 アドレスで指定された 2 台はいずれも問い合わせを拒否し、IPv4 アドレスで指定されたサーバーからは回答を得られました。

**IPv4 アドレスを調べる問い合わせも、IPv6 で送れます。** この設定では `ipv4_only` を指定しても、A レコードの問い合わせ先が IPv4 の DNS サーバーに限定されるわけではありませんでした。

### 手元で比較するには

Windows PowerShell で次のコマンドを実行します。プロキシを経由しない HTTPS 接続と、設定済み DNS サーバーへの問い合わせを行います。Windows の設定は変わりません。

```powershell
curl.exe -q -4 --noproxy "*" --max-time 10 -sS -o NUL -w "%{http_code}\n" https://mp.weixin.qq.com/
Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } |
    Select-Object InterfaceIndex, InterfaceAlias
```

使用中のアダプターの `InterfaceIndex` を確認し、次のコマンドでその番号を入力します。どれを使っているか判断できない場合は、ここで止めてください。

```powershell
[int]$index = Read-Host 'InterfaceIndex'
Get-DnsClientServerAddress -InterfaceIndex $index |
    Select-Object -ExpandProperty ServerAddresses | Sort-Object -Unique |
    ForEach-Object {
        Write-Output $_
        Resolve-DnsName mp.weixin.qq.com -Type A -Server $_ -DnsOnly -NoHostsFile -QuickTimeout
    }
```

結果にはネットワーク情報が含まれます。出力は公開しないでください。通常のプロキシに `curl.exe` を接続すると、プロセスの許可リストで拒否されるため、サイトの疎通確認には使えません。

## 同じ記事をもう一度開く

テスト用の設定で補助プロセスに相当する接続だけに、既存の IPv4 DNS サーバーを指定しました。HTTP CONNECT と SOCKS5 の両方でトップページが HTTP 200 を返し、許可リスト外の接続は引き続き拒否されました。

生成した設定のコピーを使って、テスト用プログラムを本体のパスに割り当てた場合と、サブネットの条件を一致しない値に変えた場合も調べました。どちらも補助プロセス用の DNS ルールは適用されず、この環境では接続に失敗しました。

実機では [補助プロセスを追加する設定](relay.ja.md#公式アカウントを使う場合)に相当する変更を手動で行い、元の 3 タブ（記事は 2 本）を再読み込みしました。すべてのタブに本文と画像が表示され、新着記事や「展开更多消息」で追加表示した記事のサムネイルも読み込めました。

すでに灰色だったサムネイルの一部は残りました。一覧が古い表示を保持していた可能性はありますが、再取得の有無は確認できていません。キャッシュは消していません。今回は記事の閲覧を確認しただけで、[添付ファイルの再ダウンロード](diagnosis.ja.md)やミニプログラムの動作は検証していません。
