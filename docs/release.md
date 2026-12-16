# 发布新版本

1. 在 main 上打一个 `v` 开头的 tag 并推送，例如：

   ```
   git tag v0.1.0
   git push origin v0.1.0
   ```

2. GitHub Actions 会自动：
   - 构建客户端（完整 LTO，不用缓存），产出单文件 Windows exe 和 macOS（Apple 芯片）dmg；
   - 生成 `SHA256SUMS`，创建名为 `nexdesk v0.1.0` 的 GitHub Release 并上传这三个文件；
   - 构建服务端 Docker 镜像，推送 `ghcr.io/nyaasuki/nexdesk-server:0.1.0`（`latest` 始终跟着 main）。

3. 各服务器不用做任何事：协助网页下一次有人点“下载”时（最多晚 1 小时），会自动换成新版本。

文件名约定（服务器按结尾找文件，不要改）：`nexdesk-<tag>-windows-x64.exe`、`nexdesk-<tag>-macos-arm64.dmg`、`SHA256SUMS`。

安装包目前没有代码签名：Windows 会提示“未知发布者”，点“仍要运行”；macOS 第一次打开会被拦下，需要到“系统设置 → 隐私与安全性”里点“仍要打开”。
