# App Launch Linker

独立、非官方的 macOS 菜单栏工具。可只用系统全屏，也可为不同应用分别配置联动。

## v1.1.0 · 多应用独立联动

[下载通用安装包](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.1.0/App-Launch-Linker.zip) · [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.1.0/SHA256SUMS) · [正式发布页](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.1.0)

ZIP SHA256 为 `251f9c52436260f4bbdcc6f48ed361a93fc2ed3feff3981b492e4dca609e3f0d`。

[ARM macOS 27.0.1](https://github.com/ttu-dot/app-launch-linker/actions/runs/53267131097) 和 [Intel macOS 26.7.3](https://github.com/ttu-dot/app-launch-linker/actions/runs/53267131044) 均通过多目标联动、旧配置迁移、双列表和重置测试。两种架构均已验证下载后启动和退出。[公开下载检查](https://github.com/ttu-dot/app-launch-linker/actions/runs/53267523857) 已核对安装包字节、版本和双架构。

- 在上方「触发应用」添加主应用。勾选「启动后全屏」可独立使用，无需添加联动应用。仅处理下次启动的进程。若系统支持分应用授权，只选择指定应用，勿授予全局控制。
- 在下方「联动应用」添加一个或多个目标。点击每行的「已选」指定由哪些应用触发。新目标默认未关联。「全选」只选当前列表，后续新增的触发应用不会自动加入。两个列表不能重复添加同一个应用。
- 每个目标独立设置启用、自动启动、自动退出和延迟。任一关联且启用的触发应用运行即可启动目标。最后一个退出后等待 1 至 5 秒（默认 3 秒），复查后请求正常退出。仅选启动会保留目标运行。仅选退出可在触发应用使用期间管理手动打开的目标。未发生关联使用、没有启用的关联项或两个操作都未选时，不会主动退出目标。
- 移除触发应用会同时删除它的关联。停用、移除和修改相关规则会取消未发出的退出倒计时。「暂停全部自动化」同时暂停联动和全屏。已发出的系统请求无法撤回。
- 升级时退出旧版并替换应用。旧联动目标会关联原有触发项，保留启用状态、全屏、延迟、登录和暂停设置。确认恢复默认会注销本工具的登录项并清空本工具配置，不会退出其他应用或修改系统权限。

测试使用自制应用，未在 macOS 27.3.1、实际第三方应用或跨应用授权环境中验证。安装包支持 Apple Silicon 和 Intel，使用 ad-hoc 签名，未经 Apple 公证。

## 安装与卸载

1. 下载 [App-Launch-Linker.zip](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.1.0/App-Launch-Linker.zip) 和 [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.1.0/SHA256SUMS)，在下载目录运行 `shasum -a 256 -c SHA256SUMS`。核对来源及校验值后解压，拖到“应用程序”并打开。支持目标为 macOS 14+、Apple Silicon 和 Intel。
2. 软件仅做 ad-hoc 签名，未经 Apple 公证。若系统阻止打开，确认信任来源后可在“系统设置 → 隐私与安全性”查找“仍要打开”。若提示恶意软件或损坏，请停止。无需关闭系统安全保护。
3. 工作期间目标自行消失时，本轮不反复拉起。可点“手动重试”、暂停后恢复，或等所有工作应用退出再开始新一轮。启动、退出被拒绝或 15 秒内未确认时，查看菜单或设置提示。若已发出退出请求后工作重新开始，会在确认目标退出后尝试重新打开。
4. 登录启动默认关闭。可在设置中启用，并在系统登录项中核准。避免同时配置其他自动启动目标的规则。退出工具不会主动关闭目标。卸载时点“准备卸载”，可选清除配置，确认注销登录项并退出后，将工具拖到废纸篓。

## 范围与权限

仅在当前用户会话中运行。通过 NSWorkspace 的 runningApplications KVO、启动和唤醒事件检查状态，不定时扫描，不保存其他应用列表。使用 openApplication 请求后台启动且不新建实例，目标自身仍可能抢焦点。使用 NSRunningApplication.terminate 请求正常退出，不强杀，不管理驱动、后台服务或第三方权限。退出主程序不保证相关功能停止。

为请求正常退出，工具未启用 App Sandbox。无额外特权 entitlement，无网络代码，不使用 AppleScript、输入监控、录屏或管理员权限。基础联动不调用辅助功能。仅在开启可选全屏时使用指定应用的辅助功能接口。若系统提示授权，请核对发起方与目标，遇到意外的全局权限要求请暂停并检查。不会修改 TCC。

示例用途是把 DaVinci Resolve、ON1 或 RawTherapee 设为工作应用，把 TourBox Console 设为目标。以上名称仅为说明，与这些厂商无关联，尚未验证这些应用。联动不限制目标已经拥有的权限。

[历史版本与测试记录](https://github.com/ttu-dot/app-launch-linker/releases)
