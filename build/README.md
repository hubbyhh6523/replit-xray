# Prebuilt binaries

Deployment does not compile anything; both cores are stored in the repo.

## postgresql (Xray, VLESS only)

- Source: XTLS/Xray-core v26.11.9 (676eaf66f8f05d4d558ee7a74b4736623d3feeb9)
- Patch: `vless-only.patch` removes every proxy protocol except VLESS
  (inbound/outbound) and freedom/direct outbound. VMess, Trojan,
  Shadowsocks, SOCKS, HTTP, WireGuard, Hysteria, MASQUE, TUN, dokodemo,
  blackhole, loopback and DNS outbound configs are rejected as unknown.
- Build: `CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -buildvcs=false -gcflags="all=-l=4" -ldflags="-X github.com/xtls/xray-core/core.build=676eaf66f8f05d4d558ee7a74b4736623d3feeb9 -s -w -buildid=" ./main`
- SHA256: fc7dbce6de58c57218c2f6b3440634abdac3775f0bc0816c7c0ae11972f04778

## redis-server (nginx)

- Source: nginx 1.31.11 (e9b917e3736f8088f5e950cd118a9767760cb3b4)
- Build: static (`--with-cc-opt="-O2 -static" --with-ld-opt="-static"`),
  http_ssl/http_v2/http_realip/http_sub/http_gzip_static/http_stub_status,
  prefix /app/.redis, sbin redis-server, then strip.
- SHA256: 55c0f163391e5b0b0f62c9e5cb8e2d5f57a0043a9c2d6f2aee9fd559f4f78dc7
