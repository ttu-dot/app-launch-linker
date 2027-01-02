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
