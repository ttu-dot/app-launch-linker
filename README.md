# App Launch Linker

一个独立、非官方的 macOS 菜单栏工具。选择一个联动目标和多个工作应用。只要有一个已启用的工作应用在运行，就保持目标运行。最后一个退出后等待 3 秒，再核对并请求正常退出。关闭窗口、隐藏和切换前台不会触发退出。

## 安装和使用

1. 下载 [App-Launch-Linker.zip](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.0/App-Launch-Linker.zip) 和 [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.0/SHA256SUMS)，在下载目录运行 `shasum -a 256 -c SHA256SUMS`。核对来源及校验值后解压，拖到“应用程序”并打开。支持目标为 macOS 14+、Apple Silicon 和 Intel。
2. 软件仅做 ad-hoc 签名，未经 Apple 公证。若系统阻止打开，确认信任来源后可在“系统设置 → 隐私与安全性”查找“仍要打开”。若提示恶意软件或损坏，请停止。无需关闭系统安全保护。
3. 先暂停联动，在设置中选择目标，再多选工作应用，勾选需要启用的项目，最后恢复联动。菜单栏的双环图标可打开设置。按实际主应用包路径和 Bundle ID 匹配，升级或移动后请重新选择。目标更换后旧目标不再受控。
4. 延迟可设为 1 至 5 秒。没有启用的工作应用运行时，手动启动的目标也会收到退出请求，包括删除最后一项时。请勿选择不希望自动退出的应用。要单独使用目标，先暂停。暂停会保留到下次启动，也会取消未发出的退出请求。已发出的系统请求无法撤回。
5. 工作期间目标自行消失时，本轮不反复拉起。可点“手动重试”、暂停后恢复，或等所有工作应用退出再开始新一轮。启动、退出被拒绝或 15 秒内未确认时，查看菜单或设置提示。若已发出退出请求后工作重新开始，会在确认目标退出后尝试重新打开。
6. 登录启动默认关闭。可在设置中启用，并在系统登录项中核准。避免同时配置其他自动启动目标的规则。退出工具不会主动关闭目标。卸载时点“准备卸载”，可选清除配置，确认注销登录项并退出后，将工具拖到废纸篓。

## 范围与权限

仅在当前用户会话中运行。通过 NSWorkspace 的 runningApplications KVO、启动和唤醒事件检查状态，不定时扫描，不保存其他应用列表。使用 openApplication 请求后台启动且不新建实例，目标自身仍可能抢焦点。使用 NSRunningApplication.terminate 请求正常退出，不强杀，不管理驱动、后台服务或第三方权限。退出主程序不保证相关功能停止。

为请求正常退出，工具未启用 App Sandbox。无额外特权 entitlement，无网络代码，不使用 AppleScript、辅助功能、输入监控、录屏或管理员权限。若系统提示授权，请核对发起方与目标，遇到意外的全局权限要求请暂停并检查。不会修改 TCC。

示例用途是把 DaVinci Resolve、ON1 或 RawTherapee 设为工作应用，把 TourBox Console 设为目标。以上名称仅为说明，与这些厂商无关联，尚未验证这些应用。联动不限制目标已经拥有的权限。

## 构建与验证

在 macOS 上安装 Xcode 命令行工具后运行 `bash build.sh`。测试会启动自制应用，请在独立测试会话中执行。纯逻辑测试可单独运行 `c++ -std=c++17 tests/core.cpp -o /tmp/linker-core && /tmp/linker-core`。

[Actions 日志](https://github.com/ttu-dot/app-launch-linker/actions) 记录实际系统版本、状态机和自制应用测试结果。发布说明列出通过的验证。未在 macOS 27.3.1、用户的 M1 MacBook Air、真实第三方应用或设备上验证。未验证实际登录重启、授权弹窗、真实睡眠唤醒和手动 GUI 观感。

Apache-2.0，见 [LICENSE](LICENSE)。

## [v1.0.0 正式版](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.0) 测试记录

ZIP SHA256 为 `c10293470ab25298a4d4cddd5958d0d4096feef277646b8f37f11de208439619`。

[macOS 26.7.3 Intel](https://github.com/ttu-dot/app-launch-linker/actions/runs/53105576907) 从公开发布页下载，核对 SHA256、签名、双架构及版本，实际启动并正常退出。完整联动场景在 ARM 环境测试。

[macOS 27.0.1 arm64 正式包构建记录](https://github.com/ttu-dot/app-launch-linker/actions/runs/53104268081) 包括两款自制工作应用同时启动、目标 PID 和前台核对、设置窗口关闭、延迟内重开、暂停恢复、目标手动退出与重试、移除最后一个活动项、停止观察和解压后实际启动退出。早期复测发现启动完成前进程退出可能阻塞手动重试，已增加启动状态观察和回归测试。登录项只检查测试环境状态，未将测试应用注册为登录项。
