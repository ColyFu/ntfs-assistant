# 构建和验证

构建环境为 Apple Silicon、macOS 26、Xcode Command Line Tools 和官方 macFUSE 5 开发头文件。当前验证环境使用 Swift 6.3.2、macFUSE 5.1.1。应用代码以 Swift 5 语言模式构建。不要用 root 执行构建脚本。

## 本地构建

先安装 [macFUSE](https://macfuse.io/)，再在仓库根目录执行以下命令。

```bash
brew install autoconf automake libtool libgcrypt pkgconf
./Scripts/build-driver.sh
./Scripts/test.sh
./Scripts/package.sh
cd dist
shasum -a 256 -c SHA256SUMS
```

构建脚本从 Tuxera 下载指定版本的源码，按固定 SHA-256 校验。离线构建可将 Release 附带的 `ntfs-3g-2026.9.28.tar.gz` 原样放入 `.build/`。安装包的生成时间和本地签名可能不同，不承诺逐字节重现 GitHub 发布文件。常规构建只生成应用与安装器，不安装后台服务。

## 测试

- `./Scripts/test.sh` 运行设备筛选测试、14 个挂载场景的隔离模拟、脚本语法与 plist 检查。模拟通过编译条件替换磁盘访问，不需要管理员权限。
- 可选集成测试需要 `mkntfs` 和已正常工作的 macFUSE。可通过 `brew install gromgit/fuse/ntfs-3g-mac` 安装测试工具，然后执行 `./Scripts/test.sh --image`。它在临时目录创建 48 MiB 映像，两次挂载并比对中文文件的 1 MiB 内容，不以物理设备为测试目标。
- 在独立测试机上检查拖放安装、系统授权、可移动卷权限、暂停与恢复、只读回退、访达打开和安全推出。更新前先推出硬盘，卸载后确认服务已从 launchd 移除。

## 组件与权限

| 位置 | 用途 |
| --- | --- |
| `Sources/App.swift` | SwiftUI 窗口、容量显示、安装引导、普通用户控制操作 |
| `Sources/Helper.swift` | 设备筛选、正常卸载、探测、挂载与失败回退 |
| `Sources/Shared.swift` | 读取挂载表、设备身份和磁盘属性，使用参数数组执行工具 |
| `Packaging/Install/` | 限制安装目标，校验并私有复制本机已安装的 macFUSE 库，启动服务 |
| `Packaging/Remove/` | 卸载本项目的后台组件，保留独立安装的 macFUSE |
| `/Library/LaunchDaemons/local.ntfs.auto.plist` | 系统启动项 |
| `/Library/PrivilegedHelperTools/local.ntfs.auto/` | 受 root 保护的服务及私有驱动。仅 controls 子目录归安装时的前台用户 |
| `/var/run/local.ntfs.auto.json` | 本机服务状态和上次挂载结果 |

服务使用驱动选项 `norecover`、`nodev`、`nosuid`、`noexec`。只使用控制标记的存在状态和时间戳，不接受前端提供的命令、磁盘路径或挂载参数。

## 核验下载

将 DMG 和 SHA256SUMS 存在同一目录，在该目录运行以下命令。

```bash
grep 'arm64.dmg$' SHA256SUMS | shasum -a 256 -c -
hdiutil verify NTFS-Assistant-1.1.0-arm64.dmg
```

校验值用于检查文件完整性，不能替代 Apple 公证或开发者身份验证。请从项目的 GitHub Release 获取文件。
