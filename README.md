# nexdesk

nexdesk 是基于 [RustDesk](https://github.com/rustdesk/rustdesk) 二次开发的去中心化远程桌面软件：
不提供公共服务器，两个人里只要有一方自建了服务端就能稳定连接。

- `client/`：桌面客户端（Flutter + Rust，来自 RustDesk 客户端）
- `server/`：服务端（Rust，来自 rustdesk-server，后续加入账户和同步 API）

本项目按 [GNU AGPL-3.0](LICENSE) 开源。nexdesk 与 RustDesk 官方无关，“RustDesk”是其所有者的商标。
