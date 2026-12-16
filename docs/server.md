# 部署 nexdesk 服务端

服务端是一个 Docker 镜像，里面有两个程序：`hbbs`（信令 + 账户 API）和 `hbbr`（中继）。
所有数据都放在 `data/` 目录里（密钥 `id_ed25519*`、`db_v2.sqlite3`、`nexdesk.sqlite3`），备份这个目录就够了。

## 1. 启动

在 Linux 服务器上放好 [`server/docker-compose.yml`](../server/docker-compose.yml)，然后：

```bash
docker compose up -d
docker logs nexdesk-hbbs   # 找到下面这段
```

```
This nexdesk server has no administrator yet.
In the nexdesk app, add this server and enter the setup code:

    K7Q2-9XMA
```

在 nexdesk APP 里添加这台服务器，输入这个初始化码，就成为管理员。
这个码只能用一次；在有管理员之前，每次重启都会打印一个新的。

## 2. 端口

| 端口 | 协议 | 用途 |
|---|---|---|
| 21114 | TCP (HTTP) | 账户 API：登录、设备列表、管理 |
| 21115 | TCP | NAT 类型测试 |
| 21116 | TCP + UDP | 信令（ID 注册、打洞） |
| 21117 | TCP | 中继 |
| 21118 / 21119 | TCP | 网页客户端用的 WebSocket（可不开） |

## 3. HTTPS（强烈建议）

账户 API 本身只讲 HTTP，登录密码和令牌必须走 HTTPS，所以要在前面放一个反向代理。
信令和中继端口（21115–21117）不经过代理，直接开放即可；远程画面本身是端到端加密的。

**已经有 Caddy：** 加一段，Caddy 会自动申请证书。

```
desk.example.com {
    reverse_proxy 127.0.0.1:21114
}
```

**已经有 Nginx：**

```nginx
server {
    listen 443 ssl;
    server_name desk.example.com;
    # ssl_certificate ... 按你现有的配置
    location / {
        proxy_pass http://127.0.0.1:21114;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

用了反向代理后，把 compose 里的 `"21114:21114"` 改成 `"127.0.0.1:21114:21114"`，不让外网绕过 HTTPS 直接访问。

服务器内置自动申请证书（不需要另装 Caddy）会在后续版本加入。

## 4. 可选环境变量（写在 compose 的 hbbs 下）

| 变量 | 默认 | 说明 |
|---|---|---|
| `API_ADDR` | `0.0.0.0:21114` | 账户 API 监听地址 |
| `NX_DB_URL` | `sqlite://./nexdesk.sqlite3` | 账户数据库位置 |
| `TRUST_PROXY` | `auto` | 是否相信 `X-Forwarded-For`。`auto`：只相信来自本机或内网的代理；`yes` / `no` 强制 |
| `NX_PUBLIC_URL` | 按请求自动判断 | 协助链接里用的地址，例如 `https://desk.example.com`。反向代理没有传 `Host` / `X-Forwarded-Proto` 时手动设置 |
| `ALWAYS_USE_RELAY` | `Y` | 不在同一局域网的连接一律走中转（同一局域网照样直连）。`N` 恢复原版的公网打洞 |
| `NX_ALLOW_ANONYMOUS` | `N` | `Y`：没登录本服务器账号的人也能通过服务器发起连接（原版行为） |
| `NX_DOWNLOAD_URL` | GitHub Releases | 认不出对方系统时，协助网页“下载 nexdesk”按钮的地址 |
| `NX_RELEASE_REPO` | `nyaasuki/nexdesk` | 协助网页的下载从这个 GitHub 仓库的最新版本取，见下文 |

**协助网页的下载**：Windows 和 macOS 用户点“下载”时，服务器从 `NX_RELEASE_REPO` 的最新 GitHub Release 取安装包，按 Release 里的 `SHA256SUMS` 校验后存在 `./downloads/`，之后都从本机发出（国内访问 GitHub 慢的问题只在服务器第一次下载时出现）。Windows 文件会被命名为 `nexdesk-assist.<地址>.<协助码>.exe`，对方双击后 APP 自动打开这个链接，不用回网页。安装包没有代码签名，Windows 可能提示“未知发布者”，点“仍要运行”即可。

## 5. 安全设计摘要

- 没有公开注册。账号只能由管理员在 APP 里直接创建，或发一次性注册邀请（24 小时过期，用一次就失效）。
- 密码用 bcrypt 存储；登录令牌是随机生成的，数据库里只存它的哈希。
- 登录、初始化码、邀请码都有失败次数限制：同一 IP 10 分钟内错 10 次、同一账号错 5 次，锁 15 分钟。
- 设备只有在用自己的机器码向这台服务器注册过之后，才能上报信息或被登录账号认领，别人无法冒充。
- 只有本服务器的账号能通过服务器发起连接；通过协助链接进来的电脑只有链接主人能连，每次连接对方都要点“允许”。
- 不在同一局域网的连接默认走服务器中转，双方看不到对方的 IP；中转流量大约每小时几百 MB。
- 服务器钥匙串（你用过的其他服务器和凭证）在 APP 里加密后才上传，服务器只存一团看不懂的数据。
- 服务端不会连接 RustDesk 官方的任何服务器（去掉了原版的更新检查）。
- 服务端只在有人从协助网页下载时访问 GitHub（`api.github.com` 和 Release 文件），取到的文件先校验 SHA-256 再发出。
