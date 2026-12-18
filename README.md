<p align="center"><img src="docs/icon.png" width="110" alt="NTFS 助手图标"></p>
<h1 align="center">NTFS 助手</h1>
<p align="center">让外接 NTFS 硬盘在 Mac 上自动切换到读写模式。</p>
<p align="center"><b>macOS 26 · Apple Silicon · 简体中文 · GPL-3.0</b></p>
<p align="center"><a href="https://github.com/ColyFu/ntfs-assistant/releases/download/v1.2.0/NTFS-Assistant-1.2.0-arm64.pkg"><b>下载完整版 1.2.0（PKG）</b></a>　·　<a href="https://github.com/ColyFu/ntfs-assistant/releases/latest">版本说明与校验值</a>　·　<a href="docs/BUILD.md">从源码构建</a></p>

插入移动硬盘后，助手会检查系统已挂载的只读 NTFS 卷。通过检查的卷会切换到读写模式，可以在访达里直接拖放文件。管理窗口显示硬盘容量、剩余空间和当前状态，关闭窗口后后台服务继续运行。

> **使用前请备份。** 启用后，符合条件的外接 NTFS 盘都会被尝试挂载为可写。接入陌生硬盘、取证盘或需要保持只读的介质前，请先关掉「自动挂载」。暂停不会把已经可写的卷切回只读。

## 一次安装

适用于 **Apple 芯片 Mac，macOS 26 Tahoe**。完整版包含 macFUSE 5.5.0、NTFS-3G、管理应用和自动挂载服务。安装文件都在包内，日常使用无需 Homebrew 或终端。

1. **准备。** 请先备份文件，安全推出 NTFS 硬盘并退出旧版助手。若要升级旧版 macFUSE，也请先卸载使用它的其他卷。登录日常使用硬盘的账户。
2. **双击 [完整安装包](https://github.com/ColyFu/ntfs-assistant/releases/download/v1.2.0/NTFS-Assistant-1.2.0-arm64.pkg)**，按 macOS 安装器的提示完成管理员授权。应用会放在「应用程序」，后台服务会自动启动并绑定当前登录账户。兼容的 macFUSE 5.1.1 及以上版本会保留。助手不保存密码，不更改 sudo 规则。
3. **接入硬盘。** 安装结束后助手会尝试打开。如窗口未出现，从「应用程序」打开即可。等硬盘显示「可读写」，再在访达中操作。切换时硬盘可能短暂消失，请勿拔盘。完成首次授权后，日常插盘无需重复输入管理员密码。

> **下载安全**　完整 PKG 未使用 Apple Developer ID 签名或公证。管理应用采用本地临时签名。若 macOS 拦截，先核对来源和[校验值](docs/BUILD.md#核验下载)，再参考 [Apple 安全打开说明](https://support.apple.com/zh-cn/102445) 决定是否继续。请勿关闭 Gatekeeper 或系统完整性保护。

### 哪些步骤需要本人确认

- **首次使用内核扩展。** 本版使用 macFUSE 的内核后端。若 macOS 要求批准扩展，请按[官方图文指南](https://github.com/macfuse/macfuse/wiki/Getting-Started)操作。Apple 芯片 Mac 可能需要进入恢复环境调整启动安全策略并重启。安装器不会修改这些设置。若不接受此配置，请保留系统只读模式。
- **仅在显示「访问被拒」时检查磁盘权限。** 点硬盘旁或「安装与权限」中的「检查权限」。助手会在访达选中 **NTFSService** 并打开系统设置。若系统单独提供可移动卷权限，优先使用该权限。部分配置只提供「完全磁盘访问权限」，它涵盖本机受保护文件，请先阅读 [Apple 权限说明](https://support.apple.com/zh-cn/guide/mac-help/mchl211c911f/mac)，仅在信任服务时开启。若列表没有这个程序，可将访达选中的文件拖入列表。
- **授权后回到助手。** 如果只读盘均因访问被拒而停下，且仍是同一批设备，10 分钟内返回窗口会自动重试一次。否则请点「重试」。后台程序位于 `/Library/PrivilegedHelperTools/local.ntfs.auto/NTFSService`。

### 已安装 macFUSE 或旧版助手

- **更新应用和服务**　直接运行上面的完整 PKG 即可，不必先卸载。安装器会保留兼容的 macFUSE，不会将新版降级。若检测到更高版本的安装不完整，请使用 [macFUSE 官方安装器](https://macfuse.io/)修复后重试。
- **希望独立管理 macFUSE**　可选[轻量 DMG](https://github.com/ColyFu/ntfs-assistant/releases/download/v1.2.0/NTFS-Assistant-1.2.0-arm64.dmg)，将「NTFS 助手」拖入「应用程序」，打开后点「安装并启用」或「…」→「重新安装服务」。只拖动应用不会更新服务。两种安装方式任选其一即可。

## 日常操作

| 你想做什么 | 操作 |
| --- | --- |
| 复制或修改文件 | 确认硬盘显示「可读写」，点「打开」 |
| 临时保持只读 | 在接入硬盘前关闭「自动挂载」 |
| 恢复自动处理 | 打开开关，助手会重新检查已接入的只读 NTFS 卷 |
| 拔下硬盘 | 保存文件后，点硬盘旁的推出按钮并确认。会推出同一物理设备上的所有分区 |
| 更新或卸载 | 先安全推出 NTFS 盘，再从「…」选择重新安装或卸载服务 |

卸载时请先安全推出 NTFS 硬盘，在「…」中卸载服务，再删除应用并撤销相关权限。其他应用可能也在使用 macFUSE，助手会保留它。需要时可通过 macFUSE 自带的设置面板单独卸载。

## 排查只读问题

| 现象 | 下一步 |
| --- | --- |
| 访达也没有显示硬盘 | 先在「磁盘工具」中检查连接。助手只处理已由系统挂载的外接 NTFS 卷 |
| 正被占用 | 关闭使用这块硬盘的文件或终端窗口，再点「重试」 |
| 访问被拒或 Windows 休眠 | 先检查 NTFSService 权限。若 Windows 仍处于休眠或快速启动状态，请在 Windows 完全关机后再接入 |
| 上次未安全推出、文件系统异常 | 保留只读，备份可读取的文件，再在 Windows 检查该盘。助手不执行强制恢复或格式化 |
| 后台服务未运行 | 查看「系统设置」→「通用」→「登录项与扩展」，确认允许后台运行 |
| 安装服务失败 | 确认 macFUSE 的官方签名与版本，推出正在由助手挂载的卷后重试 |

## 工作方式与限制

- 系统级服务以管理员权限运行，每 3 秒检查本机挂载列表，只在指定账户处于前台时处理新卷。通过 `diskutil` 和 I/O Registry 交叉检查物理设备与分区身份。
- 跳过内置盘、磁盘映像、硬件只读介质、已可写卷和非 NTFS 卷。仅处理 `/Volumes` 下的直接挂载点。包含逗号、反斜杠或控制字符的挂载名会跳过。
- 切换前检查设备访问权限，使用普通卸载和 NTFS-3G 探测。拒绝强制卸载、清除休眠文件和自动修复。失败后尝试恢复只读。如果设备已更换，不再操作原盘号。
- 当前服务以本机文件传递暂停、重试和状态信息。不会上传硬盘内容，不包含遥测。诊断与构建细节见 [构建和验证](docs/BUILD.md)。
- 已在 macOS 26.5.1 的 Apple 芯片 Mac 上测试界面和驱动映像读写。前版服务在实体盘验证过自动切换。1.2.0 验证了服务模拟场景、安装组件与系统安装器的选择逻辑。尚未在全新系统实装 1.2.0 或用随包的 macFUSE 5.5.0 进行实体盘读写。

## 授权

项目采用 [GPL-3.0-only](LICENSE)。驱动、库和外部依赖的许可说明见 [NOTICE.md](NOTICE.md)。遇到问题可在 [Issues](https://github.com/ColyFu/ntfs-assistant/issues) 提交 macOS、macFUSE、应用和服务版本，以及已脱敏的报错。请勿附上硬盘序列号、私人文件名或密码。
