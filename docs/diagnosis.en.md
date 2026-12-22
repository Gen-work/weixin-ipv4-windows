# Why can images still stall when the rule is ON?

[简体中文](diagnosis.zh-CN.md) · [日本語](diagnosis.ja.md) · **English** · [Back to the guide](README.en.md)

`ON` means the utility verified the rule in both the persistent and active Windows firewall policies. It cannot tell you which address Weixin will try first or when a thumbnail will appear.

## What happened on one PC

On a Windows 11 PC, IPv4 worked while connections to several public IPv6 destinations failed. With the rule enabled for `Weixin.exe`, we restarted Weixin 4.2 and downloaded two 8 MiB test attachments in about four seconds each. Later, new pictures sent from a phone appeared as placeholders on the PC. Several minutes passed before the thumbnails appeared together. A quick file transfer test would have missed this delay.

We observed the main Weixin executable for about four minutes. The counts include background activity. The intervals below come from network events and cache writes. They do not measure the time from a user's click.

| Stage | Observation |
| --- | --- |
| Before the first UDP send event | Weixin made 2,057 IPv6 TCP connection requests. Some IPv4 TCP connections to port 80 also succeeded. |
| Over the next 11 seconds | Ten local UDP ports accounted for 40 send attempts to four IPv6 addresses. Of those, 16 targeted port 443 and 24 targeted port 8000. Every send matched a local drop event. |
| About 0.72 seconds after the last UDP send event | The first new IPv4 TCP connection to port 443 succeeded. Image cache writes began about 0.61 seconds later. The user confirmed that the pending pictures appeared together. |
| After that connection succeeded | Weixin made 12 more IPv6 TCP connection requests. The two address families overlapped in time. |

Across the full window we counted **2,195 IPv6 TCP connection requests**, including the 2,057 and 12 above. The counts, destinations and timing were consistent with local Windows Filtering Platform (WFP) drop events. The trace did not retain filter IDs, so we cannot attribute the drops to a particular rule.

**Limits of this observation.** Weixin kept selecting IPv6 destinations even when Windows blocked the traffic. The long wait had already started before this UDP activity. Timing alone cannot identify a specific protocol, timeout or fallback timer as the cause. Without a comparable image test with the rule off, we cannot say whether it shortened or prolonged this delay.

## Can the rule hide IPv6 from Weixin?

- **Address selection.** An application can [enumerate adapter addresses](https://learn.microsoft.com/en-us/windows/win32/api/iphlpapi/nf-iphlpapi-getadaptersaddresses) and [request only IPv4 addresses during resolution](https://learn.microsoft.com/en-us/windows/win32/winsock/creating-a-socket-for-the-client). We found no documented IPv4-only switch for the tested Weixin version.
- **Outbound filtering.** [WFP checks a connection](https://learn.microsoft.com/en-us/windows/win32/fwp/ale-layers) when the application tries to connect over TCP or sends UDP traffic to a new destination. Blocking traffic leaves adapter addresses visible. Another UDP block cannot make Weixin skip address selection.
- **DNS, proxies and system policy.** Filtering AAAA records cannot remove IPv6 addresses the client already knows. A proxy can handle only traffic sent through it. [Windows IPv4 preference](https://learn.microsoft.com/en-us/troubleshoot/windows-server/networking/configure-ipv6-in-windows) applies system-wide. This tool leaves it unchanged.

## How to compare results

1. Record the result of `Check.cmd`. Send a fresh picture from a phone and note when you send it, when the PC shows a placeholder, and when the thumbnail and full image appear. Time uploads from the PC separately.
2. Keep the network, chat and restart procedure the same for both conditions. Test several uncached images with the rule on and off. Repeat after an idle period and count pictures that never appear.
3. If delays persist or another feature stops working, run `Restore.cmd` as described in the [guide](README.en.md#quick-start) and check for `OFF`. Avoid resetting the firewall or adding broader blocks that could affect calls.

## Evidence and privacy

A separate Event Tracing for Windows (ETW) session correlated connection requests, [UDP send events](https://learn.microsoft.com/en-us/windows/win32/etw/udpip) and WFP drops. Each of the 40 sends matched one drop by executable path, local port, remote address, remote port and timestamp within 1 ms. A send event alone does not show that a datagram left the machine.

The utility in this repository does not start a trace. When reporting a problem, share symptoms, relative timings, success and failure counts, and rule status. Omit chat content, screenshots, network addresses, account details, paths and raw traces.
