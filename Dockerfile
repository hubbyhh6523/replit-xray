FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    nginx \
    python3 \
    openssl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY .postgresql /app/.postgresql
COPY entrypoint.sh /app/entrypoint.sh
# Xray core is prebuilt from XTLS/Xray-core v26.11.9
# (676eaf66f8f05d4d558ee7a74b4736623d3feeb9) with Go, statically linked for
# linux/amd64, and stored directly in the repo as postgresql. Deployment
# does not compile or download Xray. SHA256:
# 5c41f0b2761a61f37af5170c1694367cb44d9424bde7ed56c7d70c0ea54c2484
RUN chmod +x /app/entrypoint.sh /app/.postgresql/sbin/postgresql

# Xray listens directly on TCP/443 with REALITY; requires raw TCP passthrough.
ENV PORT=443
EXPOSE 443

# Static assets are retained for inspection, but Nginx is not in the Xray data path.
COPY nginx/conf.d/default.conf /etc/nginx/conf.d/default.conf
COPY nginx/html /usr/share/nginx/html

ENTRYPOINT ["/app/entrypoint.sh"]
