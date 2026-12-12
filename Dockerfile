FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    python3 \
    openssl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY .postgresql /app/.postgresql
COPY .redis /app/.redis
COPY entrypoint.sh /app/entrypoint.sh
# Xray core is prebuilt from XTLS/Xray-core v26.11.9
# (676eaf66f8f05d4d558ee7a74b4736623d3feeb9) with Go, statically linked for
# linux/amd64 with build/vless-only.patch (VLESS is the only proxy
# protocol; freedom/direct outbound only), stored as postgresql. Deployment
# does not compile or download Xray. SHA256:
# fc7dbce6de58c57218c2f6b3440634abdac3775f0bc0816c7c0ae11972f04778
# Nginx 1.31.11 (e9b917e3736f8088f5e950cd118a9767760cb3b4) is likewise
# prebuilt from source, statically linked for linux/amd64, and stored
# directly in the repo as redis-server. SHA256:
# 55c0f163391e5b0b0f62c9e5cb8e2d5f57a0043a9c2d6f2aee9fd559f4f78dc7
RUN chmod +x /app/entrypoint.sh /app/.postgresql/sbin/postgresql /app/.redis/sbin/redis-server

# Xray listens directly on TCP/443 with REALITY; requires raw TCP passthrough.
ENV PORT=443
EXPOSE 443 18080

# Static page is served by redis-server (nginx) on 18080; not in the Xray data path.

ENTRYPOINT ["/app/entrypoint.sh"]
