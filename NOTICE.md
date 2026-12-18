# 授权和第三方组件

Copyright (C) 2026 ColyFu

本项目的 Swift 程序、安装脚本、测试和文档按 GNU GPL 第 3 版（SPDX `GPL-3.0-only`）发布。许可全文见 LICENSE。软件按原样提供，不提供适销性或特定用途适用性的保证。请先备份重要数据。

## NTFS-3G

[NTFS-3G 2026.9.28](https://github.com/tuxera/ntfs-3g/tree/2026.9.28) 由其原作者和贡献者享有著作权。驱动及其库保留上游的 GPL-2.0-or-later 与 LGPL-2.0-or-later 条款，具体以各文件中的声明为准。驱动和探测器作为独立进程运行。二进制包保留 AUTHORS、COPYING、COPYING.LIB。对应的上游源码压缩包随 GitHub Release 提供。构建脚本核对原始归档的 SHA-256，禁用外部插件、静态链接 libntfs-3g，仅将 macFUSE 动态库路径改为相对可执行文件的位置。可使用同一构建脚本替换并重新链接库。

## macFUSE

[macFUSE](https://macfuse.io/) 由其作者按独立条款提供。项目不分发 macFUSE。安装器会从本机已安装的 macFUSE 复制并验证其签名库，供本机的挂载进程使用。卸载服务会移除此副本，保留原有 macFUSE。
