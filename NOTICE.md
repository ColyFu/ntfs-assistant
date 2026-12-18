# 授权和第三方组件

Copyright (C) 2026 ColyFu

本项目的 Swift 程序、安装脚本、测试和文档按 GNU GPL 第 3 版（SPDX `GPL-3.0-only`）发布。许可全文见 LICENSE。软件按原样提供，不提供适销性或特定用途适用性的保证。请先备份重要数据。

## NTFS-3G

[NTFS-3G 2026.9.28](https://github.com/tuxera/ntfs-3g/tree/2026.9.28) 由其原作者和贡献者享有著作权。驱动及其库保留上游的 GPL-2.0-or-later 与 LGPL-2.0-or-later 条款，具体以各文件中的声明为准。驱动和探测器作为独立进程运行。二进制包保留 AUTHORS、COPYING、COPYING.LIB。对应的上游源码压缩包随 GitHub Release 提供。构建脚本核对原始归档的 SHA-256，禁用外部插件、静态链接 libntfs-3g，仅将 macFUSE 动态库路径改为相对可执行文件的位置。可使用同一构建脚本替换并重新链接库。

## macFUSE

免费、非商业的完整 PKG 同时分发独立的 [macFUSE 5.5.0](https://github.com/macfuse/macfuse/releases/tag/macfuse-5.5.0) 内核与用户空间组件、设置面板，版权属于 Benjamin Fleischer 和各组件原作者。macFUSE 适用其[独立许可](https://github.com/macfuse/macfuse/blob/macfuse-5.5.0/LICENSE.txt)。完整原文随 PKG 的 Resources/License.rtf 和 macFUSE 本身提供，包含版权、条件和免责条款。上游作者未为本项目背书。

macFUSE 的许可要求与商业软件捆绑再分发二进制文件前取得特定书面许可，包括在商业软件中自动下载或安装。上述要求仅涉及该独立组件，助手本身仍按 GPL-3.0-only 提供。另附不捆绑 macFUSE 的轻量 DMG，构建时可选择 `./Scripts/package.sh --lite`。

完整包使用上游发布的 Core.pkg、PreferencePane.pkg 的原始负载、脚本、清单和元数据，并保留组件内的签名。重新组合的外层安装器由本项目生成，未使用 Apple Developer ID 签名和公证。服务从本机已安装的 macFUSE 复制并校验 libfuse.2.dylib，仅供本机挂载进程使用。卸载服务会移除此副本，保留系统中的 macFUSE。

Release 附件 `macFUSE-5.5.0-open-components.tar.gz` 包含 [上游标签](https://github.com/macfuse/macfuse/tree/macfuse-5.5.0) 中 Library-2、Library-3、Mount 和 Framework 指向的源码归档与校验值。各子项目适用各自许可，包括 LGPL。此归档仅涵盖上游公开的子项目。
