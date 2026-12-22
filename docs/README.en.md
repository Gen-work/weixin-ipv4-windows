# Weixin IPv4 for Windows

[简体中文](../README.md) · **English** · [日本語](README.ja.md)

This independent, open-source utility may help if Weixin for Windows is slow to send or download images and files on a network where IPv4 works but IPv6 connections stall. It is a third-party workaround. It contains no Weixin client source code and has no affiliation with Tencent.

**Try this only if you have working IPv4.** The utility blocks some outbound IPv6 connections for one executable. Weixin decides whether to retry over IPv4. If a service requires IPv6, it may stop working until you restore the original behavior.

**Seeing placeholders instead of images?** Weixin can keep trying IPv6 while the rule is `ON`. Read the [case study and comparison procedure](diagnosis.en.md) to see why a quick file download can miss delays in chat images.

**Optional local proxy experiment**　[Run a Weixin-only IPv4 relay with sing-box](relay.en.md). Image transfers felt faster in one session. Neither attachment finished downloading again. The quick start below covers the firewall utility only. `Restore.cmd` leaves the in-app proxy setting unchanged.

**Chat works but Official Accounts show `ERR_CONNECTION_RESET`?** The default relay allows only `Weixin.exe`. [How we traced the resets to the browser helper and DNS](official-accounts.en.md) explains when to try `-IncludeWeChatAppEx` and how to check whether you need the optional DNS rule.

## Quick start

You need Windows PowerShell 5.1 and Windows Firewall. Both are built into Windows. No installer or extra packages are required. On a managed PC, check with your administrator before changing firewall rules.

1. Start Weixin and leave it running. Download the ZIP from [this repository](https://github.com/Gen-work/weixin-ipv4-windows) and extract **all** files to a local folder. Keep them together.
2. Double-click **`Check.cmd`**. This read-only check looks for one distinct path among running `Weixin.exe` processes. `OFF` means the tool's rule is absent. `ON` means a matching rule was verified in both policy stores. If multiple copies run from different paths, use `-ProgramPath` as shown below.
3. Double-click **`Enable.cmd`** and approve the Windows User Account Control (UAC) prompt if shown. Look for `ON` to confirm verification of both the saved rule (`PersistentStore`) and the current firewall policy (`ActiveStore`).
4. Closing the window may leave Weixin running in the background. Wait for calls and important transfers to finish. Right-click the Weixin icon in the Windows notification area (check the **∧** menu if the icon is hidden) and choose **Exit**. Reopen Weixin, sign in and test with a file that isn't cached on this PC. You can leave Windows running.

**To undo the change**, double-click **`Restore.cmd`** and approve the UAC prompt if shown. Look for `OFF` to confirm the tool's rule is absent from both policy stores. Restart Weixin and run `Check.cmd` again. Rebooting Windows or deleting the extracted folder leaves the rule in place.

## What the rule covers

| Setting | Scope |
| --- | --- |
| Program | The exact path of the detected `Weixin.exe`, for every instance and user on this PC. The legacy `WeChat.exe` is unsupported. |
| Traffic | Outbound connections to `2000::/3` over any protocol, including destinations on the local network that use this prefix. |
| Profiles | Domain, Private and Public. The rule persists across reboots. |

The rule leaves IPv4, IPv6 unique local and link-local addresses, and the well-known NAT64 prefix outside its scope. It does not block all forms of IPv6. Mini programs or helper processes running from other executable paths are unaffected. The utility leaves router settings, network adapters, DNS and system address selection preferences unchanged.

If Weixin moves to a different path, run `Restore.cmd` to remove the old rule first. Start the new copy, run `Check.cmd`, then run `Enable.cmd` again.

## Test the effect

Before enabling the rule, time three uploads and three downloads using files of similar sizes. Use a private chat such as File Transfer Assistant (文件传输助手) and choose non-sensitive files. Repeat after enabling the rule, keeping the network and destination the same. Use a different file for each trial and make sure downloads have not already been cached. Compare the median time for each direction and note any stalled or failed transfers. If there is no consistent improvement, restore the previous behavior.

## PowerShell

Open Windows PowerShell 5.1 in the extracted folder. Run the command you need. The script requests administrator approval when a change is needed.

```powershell
.\WeixinIPv4.ps1 -Action Check
```

```powershell
.\WeixinIPv4.ps1 -Action Enable
```

```powershell
.\WeixinIPv4.ps1 -Action Restore
```

If detection fails, supply the full path to `Weixin.exe` with `-ProgramPath`. Enter the path without quotes when prompted. Check the detected target first.

```powershell
$exe = Read-Host 'Full path to Weixin.exe'
.\WeixinIPv4.ps1 -Action Check -ProgramPath $exe
```

To enable the rule for that path, run this separately in the same session after checking the target.

```powershell
.\WeixinIPv4.ps1 -Action Enable -ProgramPath $exe
```

## Troubleshooting and privacy

- **PowerShell blocks the script.** Check your organization's script policy. Avoid lowering system-wide protections to run the tool.
- **Verification fails.** The tool attempts to remove a newly created rule if verification fails. Run `Check.cmd` again. If the saved rule differs from the expected one, the tool refuses to overwrite or delete it. Managed devices may restrict local firewall rules. Ask your administrator for help if needed.
- **Transfers still stall or another feature stops working.** Confirm the executable path and restart Weixin. If the problem continues, run `Restore.cmd`. This workaround cannot fix other network problems or guarantee an IPv4 retry.
- **Reporting a problem.** Share a summary of the symptoms and the rule status. Remove local paths, account names, network addresses, chat content and other identifying details from any output or screenshots.

## References

- [Shenyang University of Chemical Technology network center advisory on slow image transfers in Weixin for Windows (Chinese)](https://nic.syuct.edu.cn/info/1114/1883.htm)
- Microsoft Learn · [New-NetFirewallRule](https://learn.microsoft.com/en-us/powershell/module/netsecurity/new-netfirewallrule) · [Get-NetFirewallRule](https://learn.microsoft.com/en-us/powershell/module/netsecurity/get-netfirewallrule)
