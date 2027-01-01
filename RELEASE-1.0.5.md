## v1.0.5 · 仅保留系统全屏

[下载通用安装包](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/App-Launch-Linker.zip) · [SHA256SUMS](https://github.com/ttu-dot/app-launch-linker/releases/download/v1.0.5/SHA256SUMS) · [正式发布页](https://github.com/ttu-dot/app-launch-linker/releases/tag/v1.0.5)

ZIP SHA256 为 `9fd0bbab1a48b81a49ddbbc626f152d99cc262097efeb2cef369497feff88158`。

[ARM macOS 27.0.1](https://github.com/ttu-dot/app-launch-linker/actions/runs/53148409800) 和 [Intel macOS 26.7.3](https://github.com/ttu-dot/app-launch-linker/actions/runs/53148409797) 已通过回归测试。两种架构均已验证下载后启动和退出。[公开下载检查](https://github.com/ttu-dot/app-launch-linker/actions/runs/53158978196) 已核对正式包字节、版本和架构。未实测 macOS 27.3.1 或真实 RawTherapee。

每个工作应用只可选「关闭全屏」或「系统全屏」。升级时，旧版的实验快捷键选项会自动关闭，已选系统全屏和其他联动配置保持不变。应用不再模拟按键，也不再检查按键投递权限。退出旧版后替换应用即可，无需卸载或清除设置。

系统全屏默认关闭。选中后，在下次启动对应应用时尝试一次。只为指定应用授权，不要授予全局控制。工具核对进程、应用路径和主窗口，在最多 20 秒内等待窗口就绪。状态不可读或权限不足时跳过，联动照常运行。打开「匹配诊断」可查看结果。

测试采用自制应用，不能证明第三方应用能进入全屏。本次更新不处理第三方应用内部的崩溃或队列卡顿。安装包支持 Apple Silicon 和 Intel，使用 ad-hoc 签名，未经 Apple 公证。
