# Chat worked. Why did Official Account articles fail to load?

[简体中文](official-accounts.zh-CN.md) · [日本語](official-accounts.ja.md) · **English** · [Relay setup](relay.en.md) · [Guide](README.en.md)

Photos were getting through in chat. In the same Weixin session, three article tabs showed `ERR_CONNECTION_RESET` and the feed had gaps where cover images should have been. A direct IPv4 request to `https://mp.weixin.qq.com/` returned HTTP 200. That proved the PC could reach the site. Which process was trying to open the articles?

## The browser had its own connection

We tested Weixin for Windows 4.2.1.11 with sing-box 1.14.10. The relay accepted only the exact path of `Weixin.exe`. Weixin's embedded browser ran its network service in `WeChatAppEx.exe`, which also tried to use the relay.

In one sample, all 105 requests to `mp.weixin.qq.com` and 13 to `mmbiz.qpic.cn` came from processes other than the main executable. None had a matching outbound connection in the relay log. The first rule rejected them before DNS resolution. A single page can make several requests and retry them.

## An IPv4 lookup can still travel over IPv6

We ran a second relay on a separate port and allowed `curl.exe` through it for this test only. The connection still reset. This time the relay reached the DNS lookup and got `REFUSED`. Both IPv6 DNS servers on the active adapter refused the query. The adapter's IPv4 DNS server returned addresses for the same name.

A DNS query for an A record asks for an IPv4 address. A resolver can send that question over either IPv4 or IPv6. Setting `ipv4_only` still allowed the relay to ask a DNS server that refused the query.

## Check your connection

Check direct IPv4 access in Windows PowerShell. This requests only the public site root and discards the response body.

```powershell
curl.exe -q -4 --noproxy "*" --max-time 10 -sS -o NUL -w "%{http_code}\n" https://mp.weixin.qq.com/
```

Pointing `curl.exe` at the normal relay will trigger its process filter. For an end-to-end test, reload the article inside Weixin.

If the helper is allowed and the relay still reports `REFUSED`, use `Get-NetIPConfiguration` to find the active adapter's DNS servers. Run the following once per server, entering only addresses already assigned to that adapter.

```powershell
$server = Read-Host 'DNS server address on the active adapter'
Resolve-DnsName -Name mp.weixin.qq.com -Type A -DnsOnly -NoHostsFile -Server $server
```

Start with [the helper option](relay.en.md#official-accounts). Add the subnet-scoped IPv4 DNS option only if you reproduce the refusal and the adapter's IPv4 server answers. Keep local paths, addresses, article links and logs private.

## What recovered

With the working resolver, the test client received HTTP 200 through both HTTP CONNECT and SOCKS5. The relay still rejected clients outside the allowed paths.

We repeated the test with copies of the generated configuration. We put the test client in the main process slot in one copy and used a nonmatching subnet in another. Neither request selected the helper's DNS rule. Both failed on the test network.

We then applied equivalent rules manually to the live relay. Reloading **three tabs covering two distinct articles** restored the text and inline images. Cover images appeared on a new post and when expanding the feed. Some earlier thumbnails stayed blank. They may have needed a refresh, but we did not establish why. We left the cache, Windows DNS settings, firewall and router untouched.

This test covered Official Accounts. Mini programs and the [earlier attachment download issue](diagnosis.en.md#local-ipv4-relay-results) remain unverified.
