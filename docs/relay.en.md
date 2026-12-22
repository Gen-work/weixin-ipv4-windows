# A local IPv4 proxy for Weixin on Windows

[简体中文](relay.zh-CN.md) · [日本語](relay.ja.md) · **English** · [Case study](diagnosis.en.md) · [Guide](README.en.md)

Try this optional test if IPv4 works but incoming photos stay stuck on placeholders. In one session the proxy carried images in both directions and file uploads. Neither attachment downloaded again on the PC. Some Weixin traffic can still bypass the proxy.

## Traffic path

Weixin → `127.0.0.1:38128` → sing-box → your existing IPv4 connection. No subscription or upstream proxy is needed. This test uses no TUN interface and leaves Windows proxy settings, network adapters, system DNS, router, startup entries and firewall unchanged. You can test the firewall utility separately.

The [template](../examples/sing-box.example.json) matches the full path of the running `Weixin.exe`. It rejects other or unidentified processes and literal IPv6 destinations. It asks the local resolver for IPv4 addresses and rejects a set of local and reserved destinations. IPv6-only services can fail. Helper processes may be rejected. Multiple instances at the same path share the rule.

## Test

1. Extract [the whole repository](https://github.com/Gen-work/weixin-ipv4-windows/archive/refs/heads/main.zip). Download the appropriate sing-box binary from the [official release](https://github.com/SagerNet/sing-box/releases/tag/v1.14.10), verify its checksum and extract it. We tested version 1.14.10. Note your original Weixin proxy settings. Keep the firewall state constant.
2. Open Weixin. In Windows PowerShell 5.1, run the [generator](../New-WeixinRelayConfig.ps1) from the repository root. It creates `relay.local.json` and refuses to overwrite an existing file. Keep this file private. It contains your application path.

```powershell
.\New-WeixinRelayConfig.ps1
```

3. Check the executable path and port in the generated file. If the port is busy, move the existing file to a safe location and regenerate with `-Port 38129`. Use your chosen port throughout. At the prompt below enter the full path to the extracted binary without quotes.

```powershell
$sb = Read-Host 'Full path to sing-box.exe (no quotes)'
& $sb check -c .\relay.local.json
if ($LASTEXITCODE -eq 0) { & $sb run -c .\relay.local.json }
```

4. Wait for the listener to start. Leave the console open. Resolve errors before changing Weixin. After finishing calls or transfers, exit Weixin from the system tray and reopen it. In the sign-in screen's network proxy settings, enable the proxy with address `127.0.0.1` and port `38128` or your chosen port. Leave credentials blank, save and sign in. Skip this experiment if your version lacks that option.
5. Test new photos, new files from a phone, PC uploads and re-downloading the PC's own attachments separately. Record failures and repeat after an idle period. If Weixin remembers this proxy after a reboot, start sing-box before signing in.

## Undo

Keep the proxy running while restoring the previous proxy settings on Weixin's sign-in screen. Save and confirm sign-in works. Then press `Ctrl+C` in the proxy console. If the proxy stopped early, restart it or turn it off in Weixin before signing in. `Restore.cmd` only removes the project's firewall rule. The generator installs no startup service.

Keep console logs, chats, configurations and screenshots with local paths out of public issues.
