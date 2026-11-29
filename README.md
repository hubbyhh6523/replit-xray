# xray-node

在 [blitz.cloud](https://blitz.cloud) 上容器化部署 Xray 节点（仅 VLESS），由 Nginx 提供静态节点页并反代 WebSocket；Dockerfile 自动构建。

> 本仓库是 [Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray) 的 fork，原项目面向 Replit 平台；本 fork 改造为标准 Docker 容器，可部署到 blitz.cloud 或任何支持 Dockerfile 构建的 PaaS。

## 架构

```
客户端 ──TLS/WS──> Blitz 边缘 (443) ──HTTP/WS──> Nginx:8089 ──HTTP/WS──> Xray:127.0.0.1:10000 (VLESS, WS /20000)
```

Nginx 监听 8089，`/` 提供静态节点信息页，`/20000` 反代 WebSocket 到本地 Xray；TLS 由 Blitz 边缘终止。

| 组件 | 说明 |
|------|------|
| `.mysql/sbin/mysql.gz` | Xray 26.11.9 核心（Go 静态编译，伪装命名），仅 VLESS 一个入站，绑定 127.0.0.1:10000，sniffing 已关，DNS 走系统解析；仓库里存的是 gzip 压缩版（约 14 MB，原始 35 MB 超过 GitHub 网页 25 MB 上传限制），构建/启动时解压，解压后 SHA256 `e87bce58…f6a66d` |
| `Dockerfile` | `debian:bookworm-slim` + ca-certificates + gzip + nginx，构建时解压 `mysql.gz` |
| `entrypoint.sh` | 容器启动逻辑：生成 UUID/路径配置，后台运行 Xray，再前台启动 Nginx |
| `nginx/conf.d/default.conf` | 静态节点页与 WebSocket 反向代理配置 |
| `nginx/html/index.html` | 不含秘密的静态状态页；UUID 由用户自行输入，本地生成导入链接 |

## 部署到 blitz.cloud

1. Fork 本仓库
2. blitz 面板连接 GitHub（MCP 用 `apps_deploy_github`，面板直接选仓库）
3. 部署应用，blitz 自动识别 `Dockerfile` 构建并运行
4. 默认 Nginx 监听 8089，Blitz 边缘自动提供 HTTPS 与公网域名

### 环境变量（blitz Settings → Environment，或 MCP `env_set`）

| 变量 | 必须 | 默认值 | 说明 |
|------|------|--------|------|
| `UUID` | 否 | 仓库内置值 | 节点凭据，vless id |
| `BLITZ_URL` | **建议** | `localhost:8089` | 公网域名（如 `xray-node.<account>.prod.page`），节点页链接用它 |
| `VLESS_WSPATH` | 否 | `/20000` | vless WS 路径 |

> 改完环境变量后必须**完整重启**应用（blitz 的 env_set 只做 graceful 重启，容器 env 不刷新；面板 Restart 或 MCP `apps_restart confirm:true` 才生效）。

## 节点接入

部署完成后访问根路径查看静态节点页（输入 UUID 生成导入链接），也可在容器日志里复制启动时打印的 VLESS 链接。页面不会嵌入 UUID，避免凭据暴露。

仅 vless 一个协议，TLS + WebSocket 传输，`ed=2560` 表示启用 0-RTT 分片。

## 免费计划注意事项

- blitz 免费应用 15 分钟无访问自动休眠，首个请求会自动唤醒（约 10 秒），期间表现为 503
- WS 长连接在容器唤醒后重试 1-2 次即可恢复
- 内存限额 512 MB（账户级），本应用占用 128 MB

## 本地构建

```bash
docker build -t xray-node .
docker run --rm -p 8089:8089 \
  -e UUID=$(uuidgen) \
  -e BLITZ_URL=localhost:8089 \
  xray-node
```

启动日志里会打印 VLESS 链接，复制导入客户端即可；也可访问容器 8089 根路径查看静态节点页。

## 致谢

- 原项目：[Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray)（Creator: xiaowansm，Modify: ifeng / MisakaNO）
- [XTLS/Xray-core](https://github.com/XTLS/Xray-core)
