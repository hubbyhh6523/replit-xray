#!/bin/bash
# Container entrypoint: Nginx fronts Xray on blitz.
# Blitz terminates TLS at its edge and forwards plain HTTP/WS to $PORT.
# Nginx serves the static node page on / and proxies /xhttp to Xray:10001.
# Layout: /app/.mysql (xray core renamed to mysql, static Go binary + geo dat files)

set -e
cd /app

XRAY=/app/.mysql/sbin/mysql
CONFIG=/app/.mysql/etc/config.json
# The core is stored gzipped in the repo (mysql.gz); the Dockerfile normally
# decompresses it at build time, but handle the case where it wasn't.
if [ ! -x "$XRAY" ] && [ -f "$XRAY.gz" ]; then
	gzip -dc "$XRAY.gz" > "$XRAY"
	rm -f "$XRAY.gz"
fi
chmod +x "$XRAY"

# Public origin served by blitz (TLS terminated at their edge, app port is HTTP).
# Pass BLITZ_URL via blitz env settings, e.g. BLITZ_URL=xray-node.<account>.prod.page
URL="${URL:-${BLITZ_URL:-}}"
if [ -z "$URL" ]; then
	URL="localhost:8089"
fi

UUID=${UUID:-d735fb4e-8b86-41b6-b263-3176705c553f}
VLESS_WSPATH=${VLESS_WSPATH:-'/xhttp'}
PORT=${PORT:-8089}

# Xray listens only on loopback; port fixed at 10001 so Nginx can proxy it.
sed -i "s#[0-9a-f]\{8\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{12\}#$UUID#g;s#/xhttp#$VLESS_WSPATH#g" "$CONFIG"

vllink=$(echo -e '\x76\x6c\x65\x73\x73')"://"$UUID"@"$URL":443?encryption=none&security=tls&type=xhttp&host="$URL"&path="$VLESS_WSPATH"?ed=2560#repl"

echo "VLESS link:"
echo "$vllink"

# Start Xray on 127.0.0.1:10001, then Nginx on $PORT in the foreground.
"$XRAY" -config "$CONFIG" &
XRAY_PID=$!
sleep 1

# Substitute the runtime port into the Nginx config, then serve.
sed -i 's/\$PORT/'"${PORT:-8089}"'/g' /etc/nginx/conf.d/default.conf
nginx -g 'daemon off;'
