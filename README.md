# xray-node

在本地或可直接暴露 TCP/TLS 的主机上运行 Xray 节点（仅 VLESS、TCP、TLS、vision）。该入口直接在容器内终止 TLS；Dockerfile 保留 Nginx 静态文件仅用于参考。Blitz 这类在边缘终止 HTTPS 的 HTTP 路由不适用于此配置，除非平台明确支持 raw TCP/TLS 直通。

> 本仓库是 [Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray) 的 fork，原项目面向 Replit 平台；本 fork 改造为标准 Docker 容器，可部署到 blitz.cloud 或任何支持 Dockerfile 构建的 PaaS。

## 架构

```
客户端 ──TCP/TLS──> Xray:8089 (VLESS, TCP, xtls-rprx-vision)
```

Xray 在容器内直接监听 TCP 并终止 TLS；客户端需要填写与服务端证书对应的 SNI。仓库中的 Nginx 配置只剩静态文件，不再代理 Xray 流量。

| 组件 | 说明 |
|------|------|
| `.mysql/sbin/mysql.gz` | Xray 26.11.9 核心（Go 静态编译，伪装命名），仅 VLESS 一个入站，监听 `0.0.0.0:8089`，开启嗅探；仓库里存的是 gzip 压缩版（约 14 MB），构建/启动时解压，解压后 SHA256 `e87bce58…f6a66d` |
| `Dockerfile` | `debian:bookworm-slim` + ca-certificates + gzip + nginx + openssl，构建时解压 `mysql.gz` |
| `entrypoint.sh` | 容器启动逻辑：写入 UUID、生成或复用 TLS 证书，然后以前台方式直接启动 Xray |
| `nginx/conf.d/default.conf` | 仅静态节点页（不再代理 Xray，保留文件供参考） |
| `nginx/html/index.html` | 不含秘密的静态状态页；UUID 由用户自行输入，本地生成 TCP/TLS 导入链接 |

## 部署到 blitz.cloud

1. Fork 本仓库
2. 在明确支持 TCP/TLS 直通的 VPS/主机上运行 Docker 镜像
3. 设置 `UUID`、`SNI`，并提供对应域名的证书和私钥到 `/app/.mysql/etc/server.crt`、`/app/.mysql/etc/server.key`
4. 将容器端口 `8089` 映射到公网目标端口（例如 `443`），客户端从公网连接该入口

### 环境变量（blitz Settings → Environment，或 MCP `env_set`）

| 变量 | 必须 | 默认值 | 说明 |
|------|------|--------|------|
| `UUID` | 否 | 仓库内置值 | 节点凭据，vless id |
| `BLITZ_URL` | **建议** | `localhost:8089` | 公网域名（如 `xray-node.<account>.prod.page`），节点页链接用它 |
| `SNI` | 是（生产） | 与 `BLITZ_URL` 同值 | TLS SNI／证书 DNS 名；必须是你控制且证书覆盖的域名 |
| `CERT_DAYS` | 否 | `365` | 自签证书（仅本地测试）有效天数 |

> 改完环境变量后必须**完整重启**应用（blitz 的 env_set 只做 graceful 重启，容器 env 不刷新；面板 Restart 或 MCP `apps_restart confirm:true` 才生效）。

## 节点接入

部署完成后访问根路径查看静态节点页（输入 UUID 生成导入链接），也可在容器日志里复制启动时打印的 VLESS 链接。页面不会嵌入 UUID，避免凭据暴露。

仅一条 VLESS 入站：`flow: xtls-rprx-vision`、`network: tcp`、`security: tls`。客户端包编码可设为 `xudp`。

## 证书注意事项

- 生产环境必须使用与 `SNI` 匹配、由可信 CA 签发且你有权使用的证书。
- 启动时若没有匹配的证书，会用 `openssl` 生成自签证书；这只适用于本地测试，不能视为正常的公共 TLS 节点。
- Blitz 这类边缘终止 HTTPS 的 HTTP 路由无法直接转发到该 TCP/TLS 入站；无法直通时不应部署此版本。

## 本地构建

```bash
docker build -t xray-node .
docker run --rm -p 443:8089 \
  -e UUID=$(uuidgen) \
  -e SNI=your-domain.example \
  -e BLITZ_URL=your-domain.example \
  -v /path/to/server.crt:/app/.mysql/etc/server.crt:ro \
  -v /path/to/server.key:/app/.mysql/etc/server.key:ro \
  xray-node
```

启动日志里会打印 TCP/TLS VLESS 链接。本地没有证书时入口脚本会产生自签证书。静态页文件仍在仓库中，但它不在 Xray 数据路径上。

## 致谢

- 原项目：[Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray)（Creator: xiaowansm，Modify: ifeng / MisakaNO）
- [XTLS/Xray-core](https://github.com/XTLS/Xray-core)
