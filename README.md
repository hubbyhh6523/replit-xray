# xray-node

在可直接暴露 TCP 的 VPS 上运行 Xray（VLESS + TCP + REALITY + Vision）。REALITY 不使用普通 TLS 证书；密钥通过部署环境变量注入，不写入仓库。Blitz 这类在边缘终止 HTTPS 的 HTTP 路由不适用于此配置，除非平台明确支持 raw TCP/TLS 直通。

> 本仓库是 [Misaka-blog/replit-xray](https://github.com/Misaka-blog/replit-xray) 的 fork，原项目面向 Replit 平台；本 fork 改造为标准 Docker 容器，可部署到 blitz.cloud 或任何支持 Dockerfile 构建的 PaaS。

## 架构

```
客户端 ──TCP/REALITY──> Xray:443 (VLESS, TCP, xtls-rprx-vision)
```

REALITY 的 `dest` / `serverNames` 使用 `xray.quantadesk.cv:443` / `xray.quantadesk.cv`。服务端私钥与 short ID 通过环境变量在启动时注入；启动日志会派生并打印客户端公钥及导入链接。

| 组件 | 说明 |
|------|------|
| `.mysql/sbin/mysql.gz` | Xray 26.11.9 核心（Go 静态编译，伪装命名），仅 VLESS 一个入站，监听 `0.0.0.0:8089`，开启嗅探；仓库里存的是 gzip 压缩版（约 14 MB），构建/启动时解压，解压后 SHA256 `e87bce58…f6a66d` |
| `Dockerfile` | `debian:bookworm-slim` + ca-certificates + gzip + nginx + openssl + python3，构建时解压 `mysql.gz` |
| `entrypoint.sh` | 校验运行时 REALITY secrets，注入 UUID/私钥/short ID，派生公钥并以前台方式运行 Xray |
| `nginx/conf.d/default.conf` | 仅静态节点页（不再代理 Xray，保留文件供参考） |
| `nginx/html/index.html` | 不含秘密的静态状态页；UUID 由用户自行输入，本地生成 TCP/TLS 导入链接 |

## VPS 部署

1. 确认 `xray.quantadesk.cv` 解析到 VPS 公网地址，放行 TCP/443。
2. 在部署环境设置 `SERVER=xray.quantadesk.cv`、`PORT=443`、`UUID`、`REALITY_PRIVATE_KEY`、`REALITY_SHORT_ID`。
3. 生成密钥对：`xray x25519`；短 ID：`openssl rand -hex 8`。把私钥只存入部署 Secret，把短 ID 同时填入部署 Secret 和客户端。
4. 容器监听端口设为 443，并保持原始 TCP 直通；不要放在仅支持 HTTP 的边缘反代后面。
5. 启动日志会给出可导入链接，其中包含客户端公钥；不要把服务端私钥提交到 Git。

| 环境变量 | 必需 | 说明 |
|------|------|------|
| `SERVER` | 否 | 默认 `xray.quantadesk.cv`，客户端连接域名及 REALITY serverName |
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
