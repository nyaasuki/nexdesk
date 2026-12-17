# nexdesk 账户 API

由 `hbbs` 在 21114 端口提供（代码在 [`server/src/nx_api/`](../server/src/nx_api/)）。
请求和响应都是 JSON；出错时返回非 2xx 状态码和 `{"error": "..."}`。
需要登录的接口带 `Authorization: Bearer <access_token>`。

## RustDesk 兼容接口

原版客户端已经会调用这些接口，所以登录和设备上报不用改客户端就能工作。

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/login` | `{username, password, id?, uuid?}` → `{access_token, type: "access_token", user}`。带上本机 `id`/`uuid` 时，这台设备归到该账号下（设备还没注册到这台服务器时，等它 15 分钟内第一次心跳再认领） |
| GET | `/api/login-options` | 第三方登录方式，固定 `[]` |
| POST | `/api/logout` | 注销当前令牌 |
| POST | `/api/currentUser` | 当前用户 |
| POST | `/api/heartbeat` | 设备心跳 `{id, uuid, conns}`，空闲 15 秒一次，有人连着时 3 秒一次 |
| POST | `/api/sysinfo` | 设备信息（主机名、系统、CPU、内存），返回纯文本 `SYSINFO_UPDATED` |

`user` 的格式：`{id, name, display_name, avatar, email, note, status, is_admin}`（`status` 0 = 停用，1 = 正常）。

## nexdesk 接口

| 方法 | 路径 | 登录 | 说明 |
|---|---|---|---|
| GET | `/api/nx/info` | – | `{product, version, key, needs_setup, registration}`。`key` 是服务器公钥，APP 只需用户填域名 |
| POST | `/api/nx/setup` | – | 首次初始化：`{code, username, password, display_name?, id?, uuid?}`，成为管理员并登录 |
| POST | `/api/nx/register` | – | 用注册邀请建号：`{invite, username, password, display_name?, id?, uuid?}` |
| GET | `/api/nx/me` | ✓ | 当前用户 |
| PUT | `/api/nx/me` | ✓ | 改自己的昵称 `{display_name}`（≤32 字，任何文字） |
| POST | `/api/nx/password` | ✓ | `{old_password, new_password}`，其他设备上的登录全部失效 |
| GET | `/api/nx/devices` | ✓ | 我的设备（自己的 + 管理员分享给我的） |
| PATCH 或 PUT | `/api/nx/devices/:id` | ✓ | 改名 `{alias}` |
| DELETE | `/api/nx/devices/:id` | ✓ | 从列表移除（在那台设备上重新登录会回来） |
| PUT | `/api/nx/devices/:id/key` | ✓ | 设备自己上报设备钥匙 `{key}`（32–128 位，只有设备主人能设）。`GET /api/nx/devices` 只对设备主人返回 `key`，主人的其他电脑拿它当密码直接登录，不用输密码也不用对方点允许。换账号或移除设备时清空。 |
| GET | `/api/nx/keychain` | ✓ | `{version, blob (base64), updated_at}`，没有时 `version: 0, blob: null` |
| PUT | `/api/nx/keychain` | ✓ | `{version: 上次读到的版本, blob}`；别的设备先改了会返回 409，重新读取合并后再存 |

设备对象：

```json
{
  "id": "318442907", "name": "书房台式机", "alias": "书房台式机", "hostname": "DESKTOP-1",
  "platform": "windows", "os": "Windows 11 Pro", "os_user": "df",
  "cpu": "...", "memory": "32GB", "version": "1.5.5",
  "owner": "岛风", "own": true,
  "status": "online", "last_online": 1797413200
}
```

`status`：

| 值 | 含义 | 首页显示 |
|---|---|---|
| `online` | 在信令服务器上注册着 | 绿点 · 在线 |
| `busy` | 在线，且正被人远程连接 | 黄点 · 忙碌 |
| `abnormal` | APP 在运行（有心跳），但信令服务器联系不上它，别人连不进去 | 黄点 · 异常 |
| `offline` | 都没有 | 灰点 · 离线，显示 `last_online` |

## 管理接口（仅管理员）

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/nx/admin/users` | 所有账号 |
| POST | `/api/nx/admin/users` | 直接开号 `{username, password, display_name?, is_admin?}` |
| PATCH 或 PUT | `/api/nx/admin/users/:id` | `{display_name?, is_admin?, disabled?, password?}`；停用或改密码会让该账号所有登录失效；不能去掉最后一个管理员 |
| DELETE | `/api/nx/admin/users/:id` | 删除账号（不能删自己、不能删最后一个管理员） |
| GET | `/api/nx/admin/invites` | 注册邀请列表（`state`: active / used / expired） |
| POST | `/api/nx/admin/invites` | `{note?}` → `{id, code, expires_at}`；邀请码只在这里出现一次 |
| DELETE | `/api/nx/admin/invites/:id` | 撤销未使用的邀请 |
| GET | `/api/nx/admin/devices` | 服务器上所有设备，带 `access`（可见用户 id 列表） |
| PUT | `/api/nx/admin/devices/:id/access` | `{user_ids}`：除了主人外，还有谁能看到这台设备 |
| GET | `/api/nx/admin/login-log` | 最近 200 条登录记录 |

## 协助链接和求助入口

一次性**协助链接**（`kind: "once"`）30 分钟内可打开、只能用一次，用完后链接主人可在 2 小时内连接对方。
长期**求助入口**（`kind: "help"`）一直有效，直到撤销；每次求助开放 30 分钟，同一入口 1 分钟内只能求助 1 次。
两种都只给对方一个临时访客令牌，永远不是账号。

| 方法 | 路径 | 登录 | 说明 |
|---|---|---|---|
| POST | `/api/nx/assist` | ✓ | `{kind: "once" \| "control" \| "help", note?, id?}` → `{id, code, url, expires_at, ...}`。`control` 是“请别人帮我”：`id` 必须是自己账号下的这台电脑，对方只能连它。每人最多 5 个有效一次性链接（两个方向合计）、10 个求助入口 |
| GET | `/api/nx/assist` | ✓ | 我的链接。求助入口带 `url` 可再次复制；协助链接的码只在生成时出现一次 |
| DELETE | `/api/nx/assist/:id` | ✓ | 撤销链接，通过它进来的电脑立刻不能再被连接 |
| POST | `/api/nx/guest/redeem` | – | 被协助的 APP 调用：`{code, id, hostname?, platform?}` → `{token, kind, helper, helper_username, expires_at, target}`。`kind` 为 `control` 时，APP 把 `token` 随连接请求发出，只能连 `target` 这一台。和邀请码共用失败次数限制 |
| POST | `/api/nx/guest/peek` | – | `{code}` → `{kind, helper, helper_username}`，只查看不使用（APP 添加求助入口前显示“向 岛风 求助”）。和网页一样受失败次数限制 |
| POST | `/api/nx/guest/end` | 访客令牌 | 被协助的人点“断开”，之后谁都连不上这台电脑 |
| GET | `/a/:code` | – | 给对方看的网页，大按钮通过 `nexdesk://nx/assist?server=…&api=…&key=…&code=…` 唤起 APP |

`GET /api/nx/devices` 另外返回 `guests`：正在等我连接的电脑（“临时协助”分组），每项 `{id, kind, note, hostname, platform, since, expires_at, status}`。

### 协助码

协助码是 `nx1-` 加 base64url（无填充）：

- `S|<server>|<api>|<key>|<链接码>`：服务器上的协助链接，带上服务器地址和公钥，不用再查。
- `L||<ip>,<ip>`：没有服务器时，本机局域网地址，仅限本地网络。不带密码：粘贴方挑和自己同网段的地址直连，这台电脑点“允许”。

复制时按客户端语言生成一段话：第一行是网页链接（没装软件的人点它），第二行是协助码（装了的人复制进 APP）。

客户端打开、回到前台、打开“请别人协助”或首次引导时会看剪贴板：只有能解析的 `nx1-` 码才弹出“连接到 X 的服务器？”和“允许”，普通网址不弹。自己复制出去的码不会弹回给自己。“粘贴协助码”按钮和首页搜索框也接受网页链接。所有入口（剪贴板、粘贴、搜索框、`nexdesk://` 深链、下载的 exe）都走同一个确认。

确认的边界（岛风 12-17 定）：临时协助码两步，粘贴方点“连接”，被连的一方点“允许”；求助入口每次都要点“允许”；自己账号下的设备（设备钥匙）和设了固定密码的连接直接连上，不弹确认。

被协助一侧的界面只有一个大按钮“粘贴协助码”；“复制我的协助码”是下面的小链接：登录了服务器时是 30 分钟的 `control` 链接（没用过就重复用），否则是局域网码。

## 谁能通过服务器发起连接

信令服务器在转发连接请求前检查请求里带的登录令牌（客户端本来就会带上）：

- 通过链接进来的电脑：只有链接的主人能连，且只在求助或协助有效期内；其他人一律当作“ID 不存在”。
- 其他设备：只有这台服务器上的账号能发起连接。服务器公钥会出现在每个协助链接里，所以不能再靠“知道公钥”来挡人。设 `NX_ALLOW_ANONYMOUS=Y` 可恢复原版行为。

## 还没做（后续 PR）

- 下载代理：网页上的下载按钮现在指向 GitHub Releases，之后改成由服务器转发，并让 Windows 安装包自带服务器和协助码

- 头像上传、设备桌面缩略图上传
- 两步验证、新设备登录确认
- 内置自动 HTTPS 证书
