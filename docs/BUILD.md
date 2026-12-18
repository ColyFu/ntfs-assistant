# 构建和验证

构建环境为 Apple Silicon、macOS 26、Xcode Command Line Tools 和官方 macFUSE 5.5.0 或更高版本的开发头文件。当前验证环境使用 Swift 6.3.2、macFUSE 5.5.0。应用代码以 Swift 5 语言模式构建。不要用 root 执行构建脚本。

## 本地构建

先安装 [macFUSE](https://macfuse.io/)，再在仓库根目录执行以下命令。

```bash
brew install autoconf automake libtool libgcrypt pkgconf
./Scripts/build-driver.sh
./Scripts/test.sh
./Scripts/package.sh
python3 Tests/Installer.py
cd dist
shasum -a 256 -c SHA256SUMS
```

构建脚本从 Tuxera 下载固定版本源码并校验 SHA-256。常规构建生成完整 PKG、轻量 DMG、上游源码归档和 SHA256SUMS。日期和临时签名可能不同，构建产物未必逐字节相同。构建不会安装服务，也不会替换本机驱动。

- 仅需轻量 DMG 时执行 `./Scripts/package.sh --lite`，跳过 macFUSE 归档下载与组合安装器测试。请先阅读[第三方组件许可](../NOTICE.md)。
- 完整包从 [macFUSE 5.5.0](https://github.com/macfuse/macfuse/releases/tag/macfuse-5.5.0) 取原始镜像。脚本检查镜像和原始 PKG 的固定 SHA-256、Developer ID Installer 身份，直接提取 Core 和 PreferencePane 的 Bom、PackageInfo、Payload、Scripts。打包完成后逐文件比对这两套组件和原始许可。组合包使用自己的安装界面，不继承上游外层安装器的公证。
- 离线构建可将 `ntfs-3g-2026.9.28.tar.gz` 与官方 `macfuse-5.5.0.dmg` 放入 `.build/`，将 Release 中 `macFUSE-5.5.0-open-components.tar.gz` 解到 `.build/vendor/`。上游子项目版本和哈希见 [sources.sha256](../Packaging/Product/sources.sha256)。驱动需本机 macFUSE 头文件。
- 不要以 root 构建。安装预览只调用 `installer -showChoicesXML`，不会安装测试包。

## 测试

- `./Scripts/test.sh` 运行设备筛选测试、17 个挂载场景的隔离模拟、脚本语法与 plist 检查。模拟通过编译条件替换磁盘访问，不需要管理员权限。
- 可选集成测试需要 `mkntfs` 和已正常工作的 macFUSE。可通过 `brew install gromgit/fuse/ntfs-3g-mac` 安装测试工具，然后执行 `./Scripts/test.sh --image`。它在临时目录创建 48 MiB 映像，两次挂载并比对中文文件的 1 MiB 内容，不以物理设备为测试目标。
- `python3 Tests/Installer.py` 核验内核扩展、libfuse 和 MFMount 的签名，用解包后的 NTFS-3G 加载新版动态库并输出版本，检查服务脚本、安装路径、原许可、本机选择和十套模拟环境。测试通过临时副本改变检测路径，交给 macOS 安装器评估组件选择，不替换任何系统文件。
- 在独立测试机上检查无 macFUSE 的首次安装、保留兼容版本、安装后打开助手、系统授权、可移动卷权限、暂停与恢复、只读回退、访达打开和安全推出。更新前先推出硬盘，卸载后确认服务已从 launchd 移除。

## 验证范围

1.2.1 的实盘验证使用一块 5 TB 外接 NTFS 盘和 macFUSE 5.5.0 内核后端。在独立目录内写入并同步 13 个测试文件，监听后改名，正常卸载，再通过 macOS 原生只读挂载核对 SHA-256，13 个文件全部一致。重新挂载为可写后清理测试目录，再次只读挂载确认可用空间恢复。首次切换时曾出现助手先报失败、随后系统才完成挂载的情况。

另在 5 TB 稀疏映像和含超过 4 GiB 单文件的 8 GiB 映像上分别验证批量操作。每组重挂后校验 982 个文件，注册并关闭文件监听，移动 10 棵目录，删除 981 个测试文件，再次重挂并核对保留文件。两组均通过。5 TB 是映像的逻辑容量。上述手动验证不包含全新系统实装或长期稳定性测试。

## 组件与权限

| 位置 | 用途 |
| --- | --- |
| `Sources/App.swift` | SwiftUI 窗口、容量显示、安装引导、普通用户控制操作 |
| `Sources/Helper.swift` | 设备筛选、正常卸载、探测、挂载与失败回退 |
| `Sources/Shared.swift` | 读取挂载表、设备身份和磁盘属性，使用参数数组执行工具 |
| `Packaging/Product/` | 组合包入口、版本判断、安装前检查和中文说明 |
| `Packaging/Install/` | 限制安装目标，校验并私有复制本机已安装的 macFUSE 库，启动服务 |
| `Packaging/Remove/` | 卸载本项目的后台组件，保留独立安装的 macFUSE |
| `/Library/LaunchDaemons/local.ntfs.auto.plist` | 系统启动项 |
| `/Library/PrivilegedHelperTools/local.ntfs.auto/` | 受 root 保护的服务及私有驱动。仅 controls 子目录归安装时的前台用户 |
| `/var/run/local.ntfs.auto.json` | 本机服务状态和上次挂载结果 |

服务使用驱动选项 `norecover`、`nodev`、`nosuid`、`noexec`。只使用控制标记的存在状态和时间戳，不接受前端提供的命令、磁盘路径或挂载参数。

## 核验下载

将完整 PKG 和 SHA256SUMS 存在同一目录，在该目录运行以下命令。

```bash
grep 'arm64.pkg$' SHA256SUMS | shasum -a 256 -c -
```

轻量包将命令里的 `arm64.pkg` 换成 `arm64.dmg`。校验值用于检查文件完整性，不能替代 Apple 公证或开发者身份验证。请从项目的 GitHub Release 获取文件。
