## v1.0.4 · 启动后全屏

[下载通用安装包](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.4/App-Launch-Linker.zip) · [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.4/SHA256SUMS)

每个工作应用可选「关闭全屏」「系统全屏」「F11（实验）」。原来已勾选的项目继续使用系统全屏，其余保持关闭。退出旧版再替换应用即可保留配置。修改选项后，彻底退出并重新启动对应的工作应用。

- **优先选系统全屏**。运行进程没有 Bundle ID 时，工具核对选定应用包的路径和标识，并要求实际程序与包内主程序或同目录、同名加 `-bin` 的启动包装器对应。不会按进程显示名匹配。对联动目标的退出检查仍严格核对标识和路径。
- 全屏不再依赖前台焦点。只处理新启动进程，在启动后最多等待 20 秒，核对进程、主窗口及其稳定性。已有全屏时跳过。不会主动激活应用，但系统或应用进入全屏时可能切换桌面。若窗口或权限不满足条件，原有联动继续运行。
- **F11 仅作备用**。仅适用于已确认 F11 能切换全屏、不会记住全屏的应用。若全屏状态不可读，F11 可能切出已有全屏。仅在指定应用授权和事件投递预检都通过后，向已核实的 PID 尝试一次按下与释放，不向全局或任意前台应用发送。系统可能阻止投递或应用可能忽略。[定向接口](https://developer.apple.com/documentation/coregraphics/cgevent/posttopid%28_%3A%29)不返回送达结果，不会重试或申请全局授权。
- 权限路径为「系统设置 → 隐私与安全性 → 系统与 App 保护覆盖 → App Launch Linker → 仅选择所需应用」。请参阅 [Apple 分应用授权说明](https://support.apple.com/zh-cn/149699)。若没有单项选择，保持关闭。应用使用 ad-hoc 签名，升级后请复核单项授权。没有自动修改系统权限。
- 打开「匹配诊断」查看每项是否开启、所选方式、进程身份、窗口检查及可用的 AX 错误码。诊断中的“已调用定向 F11”仅表示调用接口。

测试使用独立自制应用。以实际 PID 配合模拟发送器检查 F11 的目标、次数和按键内容，未向第三方投递。自制窗口在自身进程进入全屏。没有在 macOS 27.3.1、真实 RawTherapee、跨应用 AX 控制或分应用权限下实测 F11。

[ARM 回归与下载验证](https://github.com/ttu-dot/app-launch-linker/actions/runs/53115554162) · [Intel 回归](https://github.com/ttu-dot/app-launch-linker/actions/runs/53115554158)

App-Launch-Linker.zip 的 SHA256 为 `e4797638e3279f68c77ebc212a12c4d0057a56ae0ce6bfab1a2fdd793a7a15b3`。

应用为 Apple Silicon 与 Intel 通用包，仅使用 ad-hoc 签名，未经 Apple 公证。核对 SHA256SUMS 后解压并替换原应用。
