# nexdesk

> **正在开发中**：还没有发布正式版本，功能和界面随时可能变动，暂不建议日常使用。

nexdesk 是基于 [RustDesk](https://github.com/rustdesk/rustdesk) 二次开发的去中心化远程桌面软件：
不提供公共服务器，两个人里只要有一方自建了服务端就能稳定连接。

## 开发进度

- [x] 基础框架：客户端、服务端，Windows 和 macOS 自动构建
- [x] 账户登录，多台电脑同步自己的设备列表
- [x] 协助链接：对方不用提前安装软件也能被协助
- [x] 主要界面重新设计，中英双语
- [ ] 实机测试和问题修复（进行中）
- [ ] 发布第一个正式版本

目前只支持 Windows 和 macOS（Apple 芯片）。

## 目录

- `client/`：桌面客户端（Flutter + Rust，来自 RustDesk 客户端）
- `server/`：服务端（Rust，来自 rustdesk-server，加入了账户和设备 API，见 [docs/server.md](docs/server.md) 和 [docs/api.md](docs/api.md)）

## 许可证

本项目按 [GNU AGPL-3.0](LICENSE) 开源。nexdesk 与 RustDesk 官方无关，“RustDesk”是其所有者的商标。
