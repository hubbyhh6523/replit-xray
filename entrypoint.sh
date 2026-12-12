#!/bin/bash
# VLESS TCP + REALITY + Vision. Run on a host with raw TCP passthrough.
set -euo pipefail
cd /app

XRAY=${XRAY:-/app/.postgresql/sbin/postgresql}
CONFIG=${CONFIG:-/app/.postgresql/etc/config.json}
chmod +x "$XRAY"

SERVER=${SERVER:-xray.quantadesk.cv}
PORT=${PORT:-443}
TRANSPORT=${TRANSPORT:-${WS_MODE:-reality}}
UUID=${UUID:-d735fb4e-8b86-41b6-b263-3176705c553f}
REALITY_SHORT_ID=${REALITY_SHORT_ID:-}
REALITY_SERVER_NAME=${REALITY_SERVER_NAME:-www.microsoft.com}

if [ "$TRANSPORT" = "ws" ] || [ "$TRANSPORT" = "1" ]; then
	# VLESS over WebSocket behind nginx (18080): for HTTPS-only platforms
	# (e.g. blitz) that terminate TLS and forward HTTP/WebSocket only.
	WS_PORT=${WS_PORT:-8089}
	python3 - "$CONFIG" "$UUID" "$WS_PORT" <<'PY'
import json,sys
path,uuid,port=sys.argv[1:]
cfg={"log":{"access":"/dev/null","error":"/dev/null","loglevel":"none"},
 "inbounds":[{"listen":"127.0.0.1","port":int(port),"protocol":"vless",
  "settings":{"clients":[{"id":uuid,"level":0}],"decryption":"none"},
  "streamSettings":{"network":"ws","security":"none","wsSettings":{"path":"/ws"}}}],
 "outbounds":[{"protocol":"freedom"}]}
with open(path,'w') as f: json.dump(cfg,f,indent=2); f.write('\n')
PY
	echo "VLESS WS link:"
	echo "vless://${UUID}@${SERVER}:443?encryption=none&security=tls&sni=${SERVER}&type=ws&host=${SERVER}&path=%2Fws#xray-ws"
	NGINX=${NGINX:-/app/.redis/sbin/redis-server}
	"$NGINX" -t -q -c /app/.redis/etc/nginx.conf -p /app/.redis
	"$NGINX" -c /app/.redis/etc/nginx.conf -p /app/.redis
	exec "$XRAY" run -c "$CONFIG"
fi

if [ -z "${REALITY_PRIVATE_KEY:-}" ] || [ -z "$REALITY_SHORT_ID" ]; then
	echo "Set REALITY_PRIVATE_KEY and REALITY_SHORT_ID as deployment secrets." >&2
	echo "Generate keys with: $XRAY x25519" >&2
	echo "Generate a short ID with: openssl rand -hex 8" >&2
	exit 1
fi

if ! [[ "$REALITY_SHORT_ID" =~ ^([0-9a-fA-F]{2}){1,8}$ ]]; then
	echo "REALITY_SHORT_ID must be 2-16 hexadecimal characters (whole bytes)." >&2
	exit 1
fi

# Keep runtime credentials out of the tracked config file.
python3 - "$CONFIG" "$UUID" "$REALITY_PRIVATE_KEY" "$REALITY_SHORT_ID" "$PORT" "$REALITY_SERVER_NAME" <<'PY'
import json,sys
path,uuid,key,sid,port,server_name=sys.argv[1:]
with open(path) as f: cfg=json.load(f)
for inbound in cfg['inbounds']:
    inbound['port']=int(port)
    for client in inbound.get('settings',{}).get('clients',[]):
        client['id']=uuid
    reality=inbound.get('streamSettings',{}).get('realitySettings')
    if reality is not None:
        reality['privateKey']=key
        reality['shortIds']=[sid]
        reality['dest']=server_name+':443'
        reality['serverNames']=[server_name]
with open(path,'w') as f: json.dump(cfg,f,indent=2); f.write('\n')
PY

PUBLIC_KEY=$("$XRAY" x25519 -i "$REALITY_PRIVATE_KEY" | sed -n -e 's/^Public key: //p' -e 's/^Password (PublicKey): //p' -e 's/^Password: //p' | head -n1)
if [ -z "$PUBLIC_KEY" ]; then
	echo "Failed to derive REALITY public key from Xray." >&2
	exit 1
fi

vllink="vless://${UUID}@${SERVER}:${PORT}?encryption=none&security=reality&sni=${REALITY_SERVER_NAME}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${REALITY_SHORT_ID}&type=tcp&flow=xtls-rprx-vision&packetEncoding=xudp#xray-reality"
echo "VLESS REALITY link:"
echo "$vllink"

# Static page sidecar: redis-server is prebuilt nginx, renamed.
NGINX=${NGINX:-/app/.redis/sbin/redis-server}
if [ "${STATIC_PAGE:-1}" = "1" ] && [ -x "$NGINX" ]; then
	"$NGINX" -t -q -c /app/.redis/etc/nginx.conf -p /app/.redis \
		&& "$NGINX" -c /app/.redis/etc/nginx.conf -p /app/.redis \
		|| echo "static page failed to start, continuing" >&2
fi

exec "$XRAY" run -c "$CONFIG"
