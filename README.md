# xray-node

在可直接暴露 TCP 的 VPS 上运行 Xray（VLESS + TCP + REALITY + Vision）。REALITY 不使用普通 TLS 证书；密钥通过部署环境变量注入，不写入仓库。Blitz 这类在边缘终止 HTTPS 的 HTTP 路由不适用于此配置，除非平台明确支持 raw TCP/TLS 直通。

> 本仓库是 [Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray) 的 fork，原项目面向 Replit 平台；本 fork 改造为标准 Docker 容器，可部署到 blitz.cloud 或任何支持 Dockerfile 构建的 PaaS。

## 架构

```
客户端 ──TCP/REALITY──> Xray:443 (VLESS, TCP, xtls-rprx-vision)
```

REALITY 的 `dest` / `serverNames` 默认使用 `www.microsoft.com:443` / `www.microsoft.com`（可用 `REALITY_SERVER_NAME` 覆盖），客户端连接域名仍为 `SERVER`。服务端私钥与 short ID 通过环境变量在启动时注入；启动日志会派生并打印客户端公钥及导入链接。

| 组件 | 说明 |
|------|------|
| `.postgresql/sbin/postgresql` | Xray 26.11.9 核心（源码提交 `676eaf66`，Go 静态编译 linux/amd64，仅保留 VLESS 协议（见 `build/vless-only.patch`），伪装命名），预编译二进制直接存入仓库，部署时不编译、不下载；SHA256 `fc7dbce6de58c57218c2f6b3440634abdac3775f0bc0816c7c0ae11972f04778` |
| `.redis/sbin/redis-server` | Nginx 1.31.11 核心（源码提交 `e9b917e3`，静态编译 linux/amd64，伪装命名），预编译二进制直接存入仓库，部署时不编译、不下载；SHA256 `55c0f163391e5b0b0f62c9e5cb8e2d5f57a0043a9c2d6f2aee9fd559f4f78dc7`，静态页监听 18080 |
| `Dockerfile` | `debian:bookworm-slim` + ca-certificates + openssl + python3，直接复制预编译的 `postgresql` 与 `redis-server` 二进制 |
| `entrypoint.sh` | 校验运行时 REALITY secrets，注入 UUID/私钥/short ID，派生公钥并以前台方式运行 Xray |
| `.redis/conf.d/default.conf` | 静态节点页（18080，不代理 Xray） |
| `.redis/html/index.html` | 不含秘密的静态状态页；UUID 由用户自行输入，本地生成 TCP/TLS 导入链接 |

## VPS 部署

1. 确认 `xray.quantadesk.cv` 解析到 VPS 公网地址，放行 TCP/443。
2. 在部署环境设置 `SERVER=xray.quantadesk.cv`、`PORT=443`、`UUID`、`REALITY_PRIVATE_KEY`、`REALITY_SHORT_ID`。
3. 生成密钥对：`xray x25519`；短 ID：`openssl rand -hex 8`。把私钥只存入部署 Secret，把短 ID 同时填入部署 Secret 和客户端。
4. 容器监听端口设为 443，并保持原始 TCP 直通；不要放在仅支持 HTTP 的边缘反代后面。
5. 启动日志会给出可导入链接，其中包含客户端公钥；不要把服务端私钥提交到 Git。

| 环境变量 | 必需 | 说明 |
|------|------|------|
| `SERVER` | 否 | 默认 `xray.quantadesk.cv`，客户端连接域名 |
| `REALITY_SERVER_NAME` | 否 | 默认 `www.microsoft.com`，REALITY `dest`/`serverNames` 及客户端 SNI |
| `PORT` | 否 | 默认 443 |
| `UUID` | 建议 | 单独生成的 VLESS UUID |
| `REALITY_PRIVATE_KEY` | 是 | `xray x25519` 生成的服务端私钥，作为部署 Secret 保存 |
| `REALITY_SHORT_ID` | 是 | 1–8 字节的十六进制字符串；客户端需使用同一个值 |

切勿将 `REALITY_PRIVATE_KEY` 写入仓库、镜像构建参数或公开日志。

## 节点接入

部署完成后访问根路径查看静态节点页（输入 UUID 生成导入链接），也可在容器日志里复制启动时打印的 VLESS 链接。页面不会嵌入 UUID，避免凭据暴露。

仅一条 VLESS 入站：`flow: xtls-rprx-vision`、`network: tcp`、`security: reality`。客户端 `packetEncoding` 为 `xudp`，`fp` 为 `chrome`。REALITY 不配置 TLS 证书链；`dest` 需是可用且获准使用的目标域名。

## 本地构建

```bash
docker build -t xray-node .
docker run --rm -p 443:443 \
  -e SERVER=xray.quantadesk.cv \
  -e UUID=<generated-uuid> \
  -e REALITY_PRIVATE_KEY=<deployment-secret> \
  -e REALITY_SHORT_ID=<hex-short-id> \
  xray-node
```

镜像内定义 `PORT=8089` 时可使用 `-p 443:8089`，并将环境变量 `PORT=8089`；建议在VPS主机网络/端口映射中明确只暴露TCP/443。REALITY 密钥只在启动时注入。

## 致谢

- 原项目：[Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray)（Creator: xiaowansm，Modify: ifeng / MisakaNO）
- [XTLS/Xray-core](https://github.com/XTLS/Xray-core)
