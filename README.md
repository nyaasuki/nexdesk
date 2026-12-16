# nexdesk

nexdesk 是基于 [RustDesk](https://github.com/rustdesk/rustdesk) 二次开发的去中心化远程桌面软件：
不提供公共服务器，两个人里只要有一方自建了服务端就能稳定连接。

- `client/`：桌面客户端（Flutter + Rust，来自 RustDesk 客户端）
- `server/`：服务端（Rust，来自 rustdesk-server，加入了账户和设备 API，见 [docs/server.md](docs/server.md) 和 [docs/api.md](docs/api.md)）

本项目按 [GNU AGPL-3.0](LICENSE) 开源。nexdesk 与 RustDesk 官方无关，“RustDesk”是其所有者的商标。
