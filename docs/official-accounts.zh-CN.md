# 聊天能收图，公众号却打不开，微信把请求交给了谁？

**简体中文** · [日本語](official-accounts.ja.md) · [English](official-accounts.en.md) · [代理设置](relay.zh-CN.md) · [首页](../README.md)

给 Windows 微信接上本地 IPv4 代理后，聊天里的图片终于能及时出现了。点开公众号，左边的标题还在，封面却只剩灰框。右边连开三个标签，得到同一句话。

> 连接已重置。 `ERR_CONNECTION_RESET`

同一台电脑用 IPv4 直连 `https://mp.weixin.qq.com/`，返回了 HTTP 200。这个结果只能说明网站首页能到达。要解释微信里发生了什么，得沿着一次请求往下看。

## 118 次请求，代理转发了几次？

这次用的是 Windows 微信 4.2.1.11 和 sing-box 1.14.10。最初的代理只允许 `Weixin.exe` 使用。按连接编号对照代理的入站、进程分类和出站记录，得到了下面这组数字。

| 目标 | 来自主程序以外的连接请求 | 对应的出站记录 |
| --- | ---: | ---: |
| 文章域名 `mp.weixin.qq.com` | 105 | 0 |
| 图片域名 `mmbiz.qpic.cn` | 13 | 0 |

这组数字只覆盖一个观察窗口。同一页面会请求多个资源，还会重试，不能把 118 次连接算成 118 篇文章。

在这个版本里，微信内置浏览器的网络服务运行在 `WeChatAppEx.exe` 里。它也来连本机代理，却过不了第一条进程检查。聊天和文章在同一个窗口里，发起连接的程序却不同。

## 放行之后，为什么还是重置？

我们另外开了一个只监听本机的测试端口，在测试配置里用 `curl.exe` 代替辅助进程。进程检查通过了，连接仍被重置。这次 sing-box 已经走到了域名解析，返回的是 `REFUSED`。

把同一个问题分别发给当前网卡上的 DNS 服务器，结果就清楚了。两个用 IPv6 地址访问的服务器都拒绝查询，用 IPv4 地址访问的服务器则返回了公众号域名的 IPv4 地址。

**想得到哪种地址，和用哪种协议去问 DNS，是两个选择。** 这里的 `ipv4_only` 指定要查 IPv4 地址，也就是 A 记录。查询本身仍然可以经由 IPv6 发送。其他网络上的 IPv6 DNS 完全可能正常回答，不能只凭这个错误码判断是哪一环出了问题。

## 怎样在自己的电脑上验证

先用 Windows PowerShell 测试网站首页。下面的命令绕过代理，不需要分享带参数的文章链接。

```powershell
curl.exe -q -4 --noproxy "*" --max-time 10 -sS -o NUL -w "%{http_code}\n" https://mp.weixin.qq.com/
Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } |
    Select-Object InterfaceIndex, InterfaceAlias
```

正式配置会拒绝 `curl.exe`，直接用它连正式代理测不出微信能否访问。先按[公众号配置说明](relay.zh-CN.md#公众号文章打不开时)只增加 `-IncludeWeChatAppEx`，再回微信重载原文章。此时如果能打开，就不必增加 DNS 规则。

如果仍然失败并在代理里看到 `REFUSED`，确认上面哪一项是当前使用的网卡。输入它的编号，逐一向已有的 DNS 服务器查询同一个 A 记录。

```powershell
$index = [int](Read-Host 'InterfaceIndex')
Get-DnsClientServerAddress -InterfaceIndex $index |
    Select-Object -ExpandProperty ServerAddresses | Sort-Object -Unique |
    ForEach-Object {
        Write-Output $_
        Resolve-DnsName mp.weixin.qq.com -Type A -Server $_ -DnsOnly -NoHostsFile -QuickTimeout
    }
```

仅在复现上述差异时，才考虑加上 `-UseAppExIPv4Dns`。生成器让 [resolve 动作](https://github.com/SagerNet/sing-box/blob/v1.14.10/docs/configuration/route/rule_action.md#resolve)按 DNS 规则选择服务器。如果继续在这个动作里写死原服务器，新增规则就用不上了。规则同时匹配辅助进程路径和默认网卡所在网段，主程序保留原有解析方式。Windows 的 DNS 设置不变。

## 回到报错的三个标签

在测试端口上，获准的程序经 HTTP CONNECT 和 SOCKS5 请求首页都拿到了 HTTP 200，名单外的程序仍被拒绝。我们还用生成器输出的副本做了两次对照。把测试程序放在主程序的位置，或者把规则里的网段换成不匹配的网段，两次都没有选中辅助进程的 DNS 规则，请求也都没成功。

实际微信使用的是手工配置的等价规则。**重新加载原先的三个标签后，两篇不同文章的正文和配图都出现了。** 其中一篇原本打开了两次。

新推送和「展开更多消息」里的封面也能显示。之前已经变灰的部分缩略图仍然空白，可能是旧列表没有刷新。我们没有清缓存，也没有确认这些旧图是否重新发起过请求。复测时，把旧占位图和新到的封面分开看，判断会更准确。

这次只验证了公众号阅读。[附件重新下载](diagnosis.zh-CN.md)和小程序仍需单独测试。反馈问题时，请只提供症状、版本和脱敏后的结果。请勿公开本机路径、网络地址、配置或原始日志。
