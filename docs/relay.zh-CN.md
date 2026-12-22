# 只给 Windows 微信配置本地 IPv4 代理

**简体中文** · [日本語](relay.ja.md) · [English](relay.en.md) · [实测报告](diagnosis.zh-CN.md) · [首页](../README.md)

电脑能通过 IPv4 上网，微信缩略图却一直显示占位符时，可以试试这个可选方案。一次测试中图片双向传输和文件上传经过了代理，两份附件重新下载都没有完成。代理无法保证所有功能走 IPv4。

## 流量怎么走

微信主程序 → 本机 `127.0.0.1:38128` → sing-box → 现有网络的 IPv4 出口。无需远端代理或订阅。没有 TUN，也不改系统代理、路由器、网卡、系统 DNS、登录启动项或防火墙。防火墙脚本和代理可以分别测试。

[配置模板](../examples/sing-box.example.json)按运行中的 `Weixin.exe` 完整路径匹配。非匹配进程、无法识别的进程和 IPv6 字面地址会被拒绝。域名用本机解析器查 IPv4，部分本地和保留地址也会被拒绝。配置不会将仅有 IPv6 的目标变成 IPv4。辅助进程可能被拒绝，主程序也可能自行直连。路径匹配无法区分同一路径的多个实例。

## 开始一次可撤销的测试

1. 下载并解压[整个仓库](https://github.com/Gen-work/weixin-ipv4-windows/archive/refs/heads/main.zip)。另从[官方发布页](https://github.com/SagerNet/sing-box/releases/tag/v1.14.10)取得适合本机的 sing-box，核对校验值后解压。实测版本为 1.14.10。先记下原有微信代理设置，保持防火墙状态不变。
2. 打开微信。在仓库根目录使用 Windows PowerShell 5.1 运行[生成器](../New-WeixinRelayConfig.ps1)。它只新建 `relay.local.json`，不会覆盖现有文件。配置包含本机路径，请勿分享。

```powershell
.\New-WeixinRelayConfig.ps1
```

3. 核对生成的程序路径和端口。若端口已被占用，请先备份并移走生成文件，再给生成命令加 `-Port 38129`，后续同步换端口。下方按提示输入解压后的程序完整路径，不加引号。

```powershell
$sb = Read-Host 'Full path to sing-box.exe (no quotes)'
& $sb check -c .\relay.local.json
if ($LASTEXITCODE -eq 0) { & $sb run -c .\relay.local.json }
```

4. 等到监听成功，保持该窗口开启。如有报错先停在这一步。结束通话或传输后，从托盘正常退出再打开微信，在登录页的网络代理设置中启用代理，地址填 `127.0.0.1`，端口填 `38128` 或自选端口，账号、密码留空。保存后登录。没有此选项的版本请勿强行套用。
5. 分别测新图片、从手机发给电脑的新文件、电脑上传、电脑重下自己的附件。记下失败次数，隔一段时间再测。重启电脑后，若微信还记着代理，登录前需要先启动 sing-box。

## 恢复

先保留代理运行，回到微信登录页，恢复原有代理设置并保存。确认能正常登录后，在代理窗口按 `Ctrl+C`。若代理已停止而微信连不上，可先重新启动它或在登录页关掉代理。`Restore.cmd` 只移除本项目的防火墙规则。配置生成器不安装自启服务。

手动测试时不要把日志、聊天内容、配置或包含本机路径的截图贴到公开讨论区。
