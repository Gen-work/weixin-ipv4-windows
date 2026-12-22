# Windows 微信文件下载慢？试试只限制微信的 IPv6 出站连接

**简体中文** · [日本語](docs/README.ja.md) · [English](docs/README.en.md)

**Weixin IPv4 for Windows** 是一款可撤销的 Windows 防火墙配置工具。当电脑用 IPv4 能正常上网、用 IPv6 访问公网却反复超时，且微信（WeChat / Weixin）收发图片、文件缓慢或一直显示“下载中”时，可以用它做对照测试。

工具只为指定路径的 `Weixin.exe` 添加一条出站阻止规则。无需安装软件、后台服务或启动任务。项目由社区独立开发，与腾讯无隶属关系，仓库不包含微信客户端源码。

> **先确认 IPv4 可用。** 防火墙只能阻止匹配的连接，无法把 IPv6 请求转换成 IPv4。微信可能改用 IPv4，也可能继续等待。依赖 IPv6 的功能可能受影响。若无改善，请使用 `Restore.cmd` 恢复。

**图片只显示占位符？** 即使规则显示 `ON`，微信仍可能反复尝试 IPv6。[查看一次实测及复测方法](docs/diagnosis.zh-CN.md)，了解为什么文件下载恢复后，聊天图片仍可能加载缓慢。

**可选的本地代理实验**　[用 sing-box 只给微信转发 IPv4](docs/relay.zh-CN.md)。一次实测中图片收发体感更快，两份附件重下仍未完成。下方快速使用仅涉及防火墙。`Restore.cmd` 不会关闭微信内的代理。

**聊天正常，公众号却报 `ERR_CONNECTION_RESET`？** 如果启用了上面的代理，默认白名单可能拦住了微信内置浏览器。[从 118 次没转发的请求查起](docs/official-accounts.zh-CN.md)，或直接看[怎样单独放行内置浏览器](docs/relay.zh-CN.md#公众号文章打不开时)。

## 快速使用

需要 Windows 自带的 Windows PowerShell 5.1 和 Windows 防火墙。受单位管理的电脑请先咨询管理员。

1. 启动微信，下载[项目 ZIP](https://github.com/Gen-work/weixin-ipv4-windows/archive/refs/heads/main.zip)，将全部文件解压到本地，保持同一目录结构。运行前可先查看[脚本源码](WeixinIPv4.ps1)。
2. 双击 **`Check.cmd`** 只读检查。它会寻找正在运行的 `Weixin.exe`。同一路径开多个进程没问题。看到 `OFF` 表示没有本工具的规则，看到 `ON` 表示已核对持久策略和当前策略。
3. 双击 **`Enable.cmd`**，需要时确认 Windows 管理员提示。看到 `ON` 后，等正在进行的通话或重要传输结束。
4. 关闭窗口后，微信可能仍在后台运行。右键点击 Windows 任务栏通知区域的微信图标（可能藏在「∧」里），选择「退出微信」或「退出」。重新打开微信，登录后用本机未缓存的文件做对照。无需重启电脑。

**想恢复时**，双击 **`Restore.cmd`**，需要时确认管理员提示。看到 `OFF` 即表示这条规则已从持久策略和当前策略中消失。恢复时不必启动微信。如果微信正在运行，可以从托盘退出并重新打开，让它重新建立连接。

**删除工具文件夹或重启电脑不会移除规则。** 请保留恢复入口。若工具遗失，可重新下载完整项目，再运行 `Restore.cmd`。

## 影响范围

| 项目 | 行为 |
| --- | --- |
| 程序 | 本机指定完整路径的 `Weixin.exe`，覆盖使用该路径的所有进程和 Windows 用户。旧版 `WeChat.exe` 和其他路径的辅助进程、小程序不在规则内。 |
| 连接 | 阻止发往 `2000::/3` 的 IPv6 出站连接，适用于所有协议。该前缀也可能用于局域网。IPv4、IPv6 链路本地地址、唯一本地地址和标准 NAT64 前缀不在此范围。 |
| 持久性 | 适用于域、专用和公用网络。保存到本机 `PersistentStore`，核对 `ActiveStore`，重启后保留。 |
| 保持原样 | 路由器、网卡、系统 IPv6 开关、地址优先级、DNS、代理和其他应用的防火墙规则。 |

检测到同名规则但路径或作用范围不符时，工具拒绝覆盖。新建后若规则验证失败，工具会尝试撤销本次新增的规则。微信更新或更换安装目录后，如果执行文件路径变化，请先运行 `Restore.cmd`，再启动新版本，重新检查并启用。

## 怎样判断是否有效

同一网络、同一会话，分别在启用前和启用后做至少三次发送、三次下载。可以用文件传输助手或仅有自己的群聊，选择大小相近、内容不同且不涉及隐私的文件。下载时尽量选本机没有缓存的附件。记录从点击到完成的用时，比较中位数，并单独记录卡住、失败的次数。

如果没有稳定改善，或者通话等功能出现异常，请恢复规则。无线信号、代理、运营商线路、服务器和客户端本身都可能影响速度。

## 命令行

在解压后的目录打开 Windows PowerShell，按需要选择一条命令。默认只检查。需要改动时才会请求提权。

```powershell
.\WeixinIPv4.ps1 -Action Check
```

```powershell
.\WeixinIPv4.ps1 -Action Enable
```

```powershell
.\WeixinIPv4.ps1 -Action Restore
```

找不到程序或同时运行了不同路径的副本时，可手动指定完整路径。输入时不用加引号。

```powershell
$exe = Read-Host 'Weixin.exe 的完整路径'
.\WeixinIPv4.ps1 -Action Check -ProgramPath $exe
```

核对路径后再单独执行：

```powershell
.\WeixinIPv4.ps1 -Action Enable -ProgramPath $exe
```

## 排错与隐私

- **脚本受阻**　了解本机或单位的执行策略，避免为运行本工具降低整个系统的保护。
- **验证失败**　先运行 `Check.cmd`。本地规则可能受到组织策略限制。可在“高级安全 Windows 防火墙”的“出站规则”中查找 `Weixin IPv4 - block outbound IPv6 2000::/3`，核对程序路径及地址范围。切勿重置整个防火墙。
- **反馈问题**　工具不收集遥测，不读取聊天记录。提交 Issue 时请用文字说明症状和状态，去掉姓名、账号、安装路径、网络地址及聊天内容。不要上传原始抓包文件。
- **离线测试**　在全新的 Windows PowerShell 进程执行 `powershell.exe -NoProfile -File .\tests\WeixinIPv4.Tests.ps1`。测试使用模拟规则，不需要管理员权限。

## 相关资料

- [沈阳化工大学网络与信息化中心关于微信图片收发缓慢的通告](https://nic.syuct.edu.cn/info/1114/1883.htm)提到按微信进程屏蔽 IPv6 的办法。该案例涉及校园网环境，具体原因可能与家庭网络不同。
- [V2EX 用户关于微信文件和图片传输慢的讨论](https://www.v2ex.com/t/1082961)记录了不同网络下的现象。
- 微软文档介绍了[如何创建持久防火墙规则](https://learn.microsoft.com/zh-cn/powershell/module/netsecurity/new-netfirewallrule)和[如何查询当前策略](https://learn.microsoft.com/zh-cn/powershell/module/netsecurity/get-netfirewallrule)。

[MIT 许可证](LICENSE)
