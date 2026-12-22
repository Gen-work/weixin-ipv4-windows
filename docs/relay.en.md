# A local IPv4 proxy for Weixin on Windows

[简体中文](relay.zh-CN.md) · [日本語](relay.ja.md) · **English** · [Case study](diagnosis.en.md) · [Guide](README.en.md)

Try this optional test if IPv4 works but incoming photos stay stuck on placeholders. In one session the proxy carried images in both directions and file uploads. Neither attachment downloaded again on the PC. Some Weixin traffic can still bypass the proxy.

## Traffic path

Weixin → `127.0.0.1:38128` → sing-box → your existing IPv4 connection. No subscription or upstream proxy is needed. This test uses no TUN interface and leaves Windows proxy settings, network adapters, system DNS, router, startup entries and firewall unchanged. You can test the firewall utility separately.

By default, the generator fills in the [template](../examples/sing-box.example.json) with the full path of the running `Weixin.exe`. The relay rejects other or unidentified processes and literal IPv6 destinations. It asks the local resolver for IPv4 addresses and rejects a set of local and reserved destinations. IPv6-only services can fail. Multiple instances at the same path share the rule.

**Reading Official Accounts?** The default rule can block the embedded browser and cause `ERR_CONNECTION_RESET`. See the [case study](official-accounts.en.md) and [optional helper settings](#official-accounts) before generating a file.

## Test

1. Extract [the whole repository](https://github.com/Gen-work/weixin-ipv4-windows/archive/refs/heads/main.zip). Download the appropriate sing-box binary from the [official release](https://github.com/SagerNet/sing-box/releases/tag/v1.14.10), verify its checksum and extract it. We tested version 1.14.10. Note your original Weixin proxy settings. Keep the firewall state constant.
2. Open Weixin. In Windows PowerShell 5.1, run the [generator](../New-WeixinRelayConfig.ps1) from the repository root. Choose the default command below or **one** of the [helper variants](#official-accounts). It creates `relay.local.json` and refuses to overwrite an existing file. Keep this file private. It contains local paths and may include network addresses.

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
5. Test new photos, new files from a phone, PC uploads and re-downloading the PC's own attachments separately. For Official Accounts, reload a failed article and check both inline images and fresh feed thumbnails. Record failures and repeat after an idle period. If Weixin remembers this proxy after a reboot, start sing-box before signing in.

## Official Accounts

Open an article first so the browser helper is running. To allow it alongside the main executable, use this command in step 2.

```powershell
.\New-WeixinRelayConfig.ps1 -IncludeWeChatAppEx
```

The generator requires one distinct running `WeChatAppEx.exe` path and a valid signature from `Tencent Technology (Shenzhen) Company Limited` on the helper. It checks the signature at generation time. The relay matches the saved path at runtime, so other features using that executable also qualify. Review the path and signature again after updates.

Try this variant only if you [confirm a DNS refusal](official-accounts.en.md#check-your-connection) and the adapter's IPv4 DNS server answers the same query.

```powershell
.\New-WeixinRelayConfig.ps1 -IncludeWeChatAppEx -UseAppExIPv4Dns
```

The second switch requires the first. The generator needs one active default IPv4 interface with one preferred source address and one distinct IPv4 DNS server. Ambiguous results or a loopback resolver stop generation.

The extra sing-box rule uses that DNS server for the helper's queries when the default interface matches the saved subnet. It sends ordinary DNS queries over UDP. Skip this option on networks that require encrypted DNS or a managed resolution policy. The main process and other subnets keep local resolution. Different networks can share a subnet. Review the file and regenerate it as needed after switching networks.

**Already using the relay?** Keep it running. Extract a fresh copy of the repository into a separate folder and add an unused port such as `-Port 38129` to the chosen command. Check and start that configuration in a separate console as in step 3. Switch Weixin to the new port in step 4. Verify sign-in and article loading before stopping the old relay. If the test fails, switch back to the original port while both listeners are running.

## Undo

Keep the proxy running while restoring the previous proxy settings on Weixin's sign-in screen. Save and confirm sign-in works. Then press `Ctrl+C` in the proxy console. If the proxy stopped early, restart it or turn it off in Weixin before signing in. `Restore.cmd` only removes the project's firewall rule. The generator installs no startup service.

Keep console logs, chats, configurations and screenshots with local paths out of public issues.
