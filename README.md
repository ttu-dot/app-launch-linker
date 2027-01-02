# App Launch Linker

一个独立、非官方的 macOS 菜单栏工具，可自动全屏，也可联动启动和退出目标应用。

## v1.0.6 · 可独立使用系统全屏

- **只用全屏**　在菜单栏或设置中取消「启用目标联动」，直接添加并启用工作应用，逐项选择「系统全屏」，再重新启动工作应用。无需选择目标，已保存的目标保留，工具不会启动或退出它。
- **仅启动目标**　开启目标联动，取消「最后一个工作应用退出后，关闭联动目标」。工作应用启动时仍会带起目标。
- **启动和退出**　两个选项默认开启。最后一个工作应用退出后，默认等待 3 秒复查再请求正常退出。手动打开的目标也可能被关闭。重新勾选时若没有工作应用运行，会等下一次工作应用运行后再管理退出。
- **暂停全部自动化**　同时暂停联动和自动全屏。暂停或取消任一联动开关都会取消尚未发送的退出请求，已发出的系统请求无法撤回。

升级保留应用列表、全屏选择、暂停和延迟设置。没有新增权限。全屏仅针对新启动的已选应用，需系统支持指定应用授权。测试使用自制应用，未在实际第三方应用或 macOS 27.3.1 验证。

## v1.0.5 · 仅保留系统全屏

[下载通用安装包](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/App-Launch-Linker.zip) · [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/SHA256SUMS) · [正式发布页](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.5)

ZIP SHA256 为 `9fd0bbab1a48b81a49ddbbc626f152d99cc262097efeb2cef369497feff88158`。

[ARM macOS 27.0.1](https://github.com/ttu-dot/app-launch-linker/actions/runs/53148409800) 和 [Intel macOS 26.7.3](https://github.com/ttu-dot/app-launch-linker/actions/runs/53148409797) 已通过回归测试。两种架构均已验证下载后启动和退出。[公开下载检查](https://github.com/ttu-dot/app-launch-linker/actions/runs/53158978196) 已核对正式包字节、版本和架构。未实测 macOS 27.3.1 或真实 RawTherapee。

每个工作应用只可选「关闭全屏」或「系统全屏」。升级时，旧版的实验快捷键选项会自动关闭，已选系统全屏和其他联动配置保持不变。应用不再模拟按键，也不再检查按键投递权限。退出旧版后替换应用即可，无需卸载或清除设置。

系统全屏默认关闭。选中后，在下次启动对应应用时尝试一次。只为指定应用授权，不要授予全局控制。工具核对进程、应用路径和主窗口，在最多 20 秒内等待窗口就绪。状态不可读或权限不足时跳过，联动照常运行。打开「匹配诊断」可查看结果。

测试采用自制应用，不能证明第三方应用能进入全屏。本次更新不处理第三方应用内部的崩溃或队列卡顿。安装包支持 Apple Silicon 和 Intel，使用 ad-hoc 签名，未经 Apple 公证。

- **优先选系统全屏**。运行进程没有 Bundle ID 时，工具核对选定应用包的路径和标识，并要求实际程序与包内主程序或同目录、同名加 `-bin` 的启动包装器对应。不会按进程显示名匹配。对联动目标的退出检查仍严格核对标识和路径。
- 权限路径为「系统设置 → 隐私与安全性 → 系统与 App 保护覆盖 → App Launch Linker → 仅选择所需应用」。请参阅 [Apple 分应用授权说明](https://support.apple.com/zh-cn/149699)。若没有单项选择，保持关闭。应用使用 ad-hoc 签名，升级后请复核单项授权。没有自动修改系统权限。

## [v1.0.3 正式版](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.3) · 版本号与离线帮助

[ARM macOS 27.0.1 回归](https://github.com/ttu-dot/app-launch-linker/actions/runs/53113011613) · [Intel macOS 26.7.3 回归](https://github.com/ttu-dot/app-launch-linker/actions/runs/53113011590)

正式包 App-Launch-Linker.zip 的 SHA256 为 `ef0301945602b19fa73736cd4a1a189d0d41d5a4a563bfb2e71d3b2c9ba14dd6`。

- 点菜单栏的双环图标，首行显示当前应用名称和版本。设置窗口标题也显示相同版本，均从安装包读取。
- 点菜单或设置窗口底部的「帮助 / Help」打开中文指南。可滚动阅读，用「关闭」或窗口关闭按钮返回。帮助随应用安装，无需联网或额外权限。
- 指南涵盖首次配置、增减与启用工作应用、退出延迟、暂停和恢复、匹配诊断、可选全屏、登录、升级与卸载。查看帮助不会改动配置。
- 退出旧版后替换应用即可保留配置。自动全屏仍默认关闭，仅可为指定应用授权。未验证 macOS 27.3.1、真实 RawTherapee 及跨应用全屏控制。

## [v1.0.2 正式版](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.2) · 启动后全屏

ZIP SHA256 为 `daca342e25877e4b9fff1354cab989e15c598994034a4ee7100c2538ac189d80`。

每个工作应用单独设置，默认关闭。退出旧版再替换应用，原有工作列表、勾选状态、暂停和延迟设置继续使用。

该版本首次提供可选的系统全屏。新版本的用法与权限要求见上方 v1.0.5 说明。

## [v1.0.1 正式版](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.1)

ZIP SHA256 为 `12df191dc08098a7bac735f9d6c7d8054f1440f7e022dbeafef27531b08a4713`。

- 列表按从上到下排列，显示已保存总数。添加或重复选择工作应用时定位到对应行。窗口可纵向调整，长列表可滚动。选择列表项后用上下键换行、左右键选择启用或移除、空格执行。
- 继续使用原来的配置和应用标识。升级前退出旧版，替换应用即可，不要恢复默认或清除配置。勾选表示启用，顶部“工作中”只显示当前正在运行且启用的应用。
- 使用精确 Bundle ID、规范化路径和主程序路径核对。标识缺失时要求匹配选定的应用包或其声明的主程序路径。标识冲突、多个安装位置不明确时不会按名称猜测。目标应用仍要求同时匹配标识和路径。
- 若有应用未触发，保持它运行，打开设置中的“匹配诊断”。它仅显示已配置应用及相关候选进程，点击复制后才写入剪贴板。分享前遮盖用户名等私人路径。未在 macOS 27.3.1 和实际 ON1、RawTherapee、TourBox Console 上验证。

[旧版窗口测量](https://github.com/ttu-dot/app-launch-linker/actions/runs/53106525306) 在 macOS 27.0.1 上能读回 10 项，第三项可见，但第五项的移除按钮部分裁切、第六项起新增行未自动显示。无法确认 27.3.1 上具体第三方应用的情况。

[ARM macOS 27.0.1](https://github.com/ttu-dot/app-launch-linker/actions/runs/53107506793) 和 [Intel macOS 26.7.3](https://github.com/ttu-dot/app-launch-linker/actions/runs/53107506829) 已通过三款自制工作应用分别独立启动与退出、并发、标识缺失与冲突、符号链接、设置窗口实际可见范围与点击命中、跨进程读取 10 项、键盘滚动与第三项启禁及删除。测试注入文件选择结果，未自动操作系统文件选择器。旧配置沿用原有存储格式。

## 安装和使用（当前正式版 v1.0.5）

1. 下载 [App-Launch-Linker.zip](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/App-Launch-Linker.zip) 和 [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/SHA256SUMS)，在下载目录运行 `shasum -a 256 -c SHA256SUMS`。核对来源及校验值后解压，拖到“应用程序”并打开。支持目标为 macOS 14+、Apple Silicon 和 Intel。
2. 软件仅做 ad-hoc 签名，未经 Apple 公证。若系统阻止打开，确认信任来源后可在“系统设置 → 隐私与安全性”查找“仍要打开”。若提示恶意软件或损坏，请停止。无需关闭系统安全保护。
3. 先暂停联动，在设置中选择目标，再多选工作应用，勾选需要启用的项目，最后恢复联动。菜单栏的双环图标可打开设置。按实际主应用包路径和 Bundle ID 匹配，升级或移动后请重新选择。目标更换后旧目标不再受控。
4. 延迟可设为 1 至 5 秒。没有启用的工作应用运行时，手动启动的目标也会收到退出请求，包括删除最后一项时。请勿选择不希望自动退出的应用。要单独使用目标，先暂停。暂停会保留到下次启动，也会取消未发出的退出请求。已发出的系统请求无法撤回。
5. 工作期间目标自行消失时，本轮不反复拉起。可点“手动重试”、暂停后恢复，或等所有工作应用退出再开始新一轮。启动、退出被拒绝或 15 秒内未确认时，查看菜单或设置提示。若已发出退出请求后工作重新开始，会在确认目标退出后尝试重新打开。
6. 登录启动默认关闭。可在设置中启用，并在系统登录项中核准。避免同时配置其他自动启动目标的规则。退出工具不会主动关闭目标。卸载时点“准备卸载”，可选清除配置，确认注销登录项并退出后，将工具拖到废纸篓。

## 范围与权限

仅在当前用户会话中运行。通过 NSWorkspace 的 runningApplications KVO、启动和唤醒事件检查状态，不定时扫描，不保存其他应用列表。使用 openApplication 请求后台启动且不新建实例，目标自身仍可能抢焦点。使用 NSRunningApplication.terminate 请求正常退出，不强杀，不管理驱动、后台服务或第三方权限。退出主程序不保证相关功能停止。

为请求正常退出，工具未启用 App Sandbox。无额外特权 entitlement，无网络代码，不使用 AppleScript、输入监控、录屏或管理员权限。基础联动不调用辅助功能。仅在开启可选全屏时使用指定应用的辅助功能接口。若系统提示授权，请核对发起方与目标，遇到意外的全局权限要求请暂停并检查。不会修改 TCC。

示例用途是把 DaVinci Resolve、ON1 或 RawTherapee 设为工作应用，把 TourBox Console 设为目标。以上名称仅为说明，与这些厂商无关联，尚未验证这些应用。联动不限制目标已经拥有的权限。

## 构建与验证

在 macOS 上安装 Xcode 命令行工具后运行 `bash build.sh`。测试会启动自制应用，请在独立测试会话中执行。纯逻辑测试可单独运行 `c++ -std=c++17 tests/core.cpp -o /tmp/linker-core && /tmp/linker-core`。

[Actions 日志](https://github.com/ttu-dot/app-launch-linker/actions) 记录实际系统版本、状态机和自制应用测试结果。发布说明列出通过的验证。未在 macOS 27.3.1、用户的 M1 MacBook Air、真实第三方应用或设备上验证。未验证实际登录重启、授权弹窗、真实睡眠唤醒和手动 GUI 观感。

Apache-2.0，见 [LICENSE](LICENSE)。

## [v1.0.0 正式版](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.0) 测试记录

ZIP SHA256 为 `c10293470ab25298a4d4cddd5958d0d4096feef277646b8f37f11de208439619`。

[macOS 26.7.3 Intel](https://github.com/ttu-dot/app-launch-linker/actions/runs/53105576907) 从公开发布页下载，核对 SHA256、签名、双架构及版本，实际启动并正常退出。完整联动场景在 ARM 环境测试。

[macOS 27.0.1 arm64 正式包构建记录](https://github.com/ttu-dot/app-launch-linker/actions/runs/53104268081) 包括两款自制工作应用同时启动、目标 PID 和前台核对、设置窗口关闭、延迟内重开、暂停恢复、目标手动退出与重试、移除最后一个活动项、停止观察和解压后实际启动退出。早期复测发现启动完成前进程退出可能阻塞手动重试，已增加启动状态观察和回归测试。登录项只检查测试环境状态，未将测试应用注册为登录项。




