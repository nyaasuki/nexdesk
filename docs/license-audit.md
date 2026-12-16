# 依赖许可证检查（2026-12-16）

结论：nexdesk 整体按 **AGPL-3.0** 发布没有问题。客户端和服务端的直接、间接依赖都是与 AGPL-3.0 兼容的许可证，没有发现“禁止再分发”或与 AGPL 冲突的组件。

检查范围：`client/Cargo.lock`（954 个 crates.io 包 + 61 个 git 依赖）、`server/Cargo.lock`、`client/flutter/pubspec.lock`（198 个 pub.dev 包 + 9 个 git 包）、vcpkg 构建的原生库。

## 结果

| 类别 | 许可证 | 说明 |
|---|---|---|
| 绝大多数 Rust / Dart 包 | MIT、Apache-2.0、BSD、ISC、Zlib、Unlicense 等 | 宽松许可证，兼容 |
| `webpki-roots`、`epoll`、`option-ext`、`rust-webm`、`cacao`、Dart `dbus` | MPL-2.0 | 兼容（MPL-2.0 允许与 GPL 系列组合） |
| `webpki-roots` / `webpki-root-certs` 新版 | CDLA-Permissive-2.0 | 证书数据，宽松，兼容 |
| `mozjpeg` | IJG | 宽松，兼容 |
| Dart `contextmenu` | EUPL-1.2 | EUPL-1.2 明确列出 AGPL-3.0 为兼容许可证 |
| `rust-pulsectl` | GPL-3.0+ | 仅 Linux 使用，与 AGPL-3.0 可组合 |
| FFmpeg（vcpkg，Windows 上 `--enable-gpl`） | GPL-2.0+ / LGPL | 可按 GPL-3.0 使用，与 AGPL-3.0 可组合；未启用 nonfree |
| libvpx、aom、opus、libyuv、libjpeg-turbo | BSD 系 | 兼容 |
| 服务端全部依赖 | MIT / Apache-2.0 / BSD / ISC / MPL-2.0 | 兼容 |

## 需要留意（低风险）

RustDesk 官方组织自己的几个小库仓库里没有写许可证文件：`hwcodec`、`impersonate-system`、`default_net`（Rust）和 `flutter_gpu_texture_renderer`（Dart）。它们只作为 RustDesk（AGPL-3.0）的组成部分发布，所有 RustDesk 衍生项目都同样依赖它们，实际风险很低。如果以后要商业化或正式发布，可以向上游确认许可证，或换成有明确许可证的实现。

## 商标

RustDesk 名称和图标是其所有者的商标。客户端界面上的名称、图标、Windows 程序名、macOS 应用名和 Bundle ID 已改为 NexDesk；内部库名（如 `librustdesk`）和“Powered by RustDesk”署名保留，前者用户看不到，后者是对原作者的正当署名。
