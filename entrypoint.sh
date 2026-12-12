#!/bin/bash
# Container entrypoint: VLESS + TCP + TLS + xtls-rprx-vision.
# This configuration terminates TLS directly in the container. It is not
# compatible with an HTTP-only edge proxy that terminates TLS itself.
# Nginx serves only the static node page on $PORT; it does not proxy Xray.
# Layout: /app/.mysql (xray core renamed to mysql, static Go binary + geo dat files)

set -e
cd /app

XRAY=/app/.mysql/sbin/mysql
CONFIG=/app/.mysql/etc/config.json
CERT_FILE=/app/.mysql/etc/server.crt
KEY_FILE=/app/.mysql/etc/server.key

# The core is stored gzipped in the repo (mysql.gz); the Dockerfile normally
# decompresses it at build time, but handle the case where it wasn't.
if [ ! -x "$XRAY" ] && [ -f "$XRAY.gz" ]; then
	gzip -dc "$XRAY.gz" > "$XRAY"
	rm -f "$XRAY.gz"
fi
chmod +x "$XRAY"

# Public origin used only for generating the printed client link.
URL="${URL:-${BLITZ_URL:-}}"
if [ -z "$URL" ]; then
	URL="localhost:8089"
fi

UUID=${UUID:-d735fb4e-8b86-41b6-b263-3176705c553f}
SNI=${SNI:-$URL}
PORT=${PORT:-8089}
CERT_DAYS=${CERT_DAYS:-365}

# Direct TLS needs a certificate for $SNI. Reuse a valid certificate when it is
# already mounted; otherwise generate a self-signed certificate for local use.
need_cert=0
if [ ! -s "$CERT_FILE" ] || [ ! -s "$KEY_FILE" ]; then
	need_cert=1
elif ! openssl x509 -noout -in "$CERT_FILE" -subject -ext subjectAltName 2>/dev/null | grep -Fq -- "$SNI"; then
	need_cert=1
fi

if [ "$need_cert" -eq 1 ]; then
	if ! command -v openssl >/dev/null 2>&1; then
		echo "openssl is required to generate TLS certificate files" >&2
		exit 1
	fi
	openssl req -x509 -newkey rsa:2048 -nodes \
		-keyout "$KEY_FILE" \
		-out "$CERT_FILE" \
		-days "$CERT_DAYS" \
		-subj "/CN=$SNI" \
		-addext "subjectAltName=DNS:$SNI"
	chmod 600 "$KEY_FILE"
	chmod 644 "$CERT_FILE"
fi

sed -i "s#[0-9a-f]\{8\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{12\}#$UUID#g" "$CONFIG"

vllink=$(echo -e '\x76\x6c\x65\x73\x73')"://"$UUID"@"$URL":443?encryption=none&security=tls&type=tcp&flow=xtls-rprx-vision&host="$URL"&sni="$SNI"&fp=chrome&packetEncoding=xudp#repl"

echo "VLESS link:"
echo "$vllink"

# Xray owns the public TCP/TLS port. Nginx is not used as a proxy here.
exec "$XRAY" -config "$CONFIG"
