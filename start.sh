#!/bin/sh
set -u
export XUI_ENABLE_FAIL2BAN=false HOME=/tmp GOMEMLIMIT=90MiB GOGC=50
ADMIN_USER=${ADMIN_USER:-admin}
ADMIN_PASS=${ADMIN_PASS:-admin}
PANEL_PATH=${PANEL_PATH:-panel-7795}
WS_PATH=${WS_PATH:-ws-7795}
XHTTP_PATH=${XHTTP_PATH:-xhttp-7795}
CLIENT_UUID=${CLIENT_UUID:-11111111-2222-4333-8444-555555555555}
PORT=${PORT:-8080}
mkdir -p /etc/x-ui /var/log/x-ui /tmp/nginx/client /tmp/nginx/proxy /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi
cd /app
./x-ui setting -username "$ADMIN_USER" -password "$ADMIN_PASS" -port 2053 -webBasePath "$PANEL_PATH" || ./x-ui setting -username "$ADMIN_USER" -password "$ADMIN_PASS" -port 2053 || true
cat > /tmp/nginx.conf <<EOF
pid /tmp/nginx.pid;
error_log /dev/stderr warn;
worker_processes 1;
events { worker_connections 256; }
http {
 access_log /dev/stdout;
 client_body_temp_path /tmp/nginx/client;
 proxy_temp_path /tmp/nginx/proxy;
 fastcgi_temp_path /tmp/nginx/fastcgi;
 uwsgi_temp_path /tmp/nginx/uwsgi;
 scgi_temp_path /tmp/nginx/scgi;
 server {
  listen $PORT;
  client_max_body_size 64m;
  location = / { default_type text/plain; return 200 "ok\\n"; }
  location = /$PANEL_PATH { return 302 /$PANEL_PATH/; }
  location /$PANEL_PATH/ {
   proxy_pass http://127.0.0.1:2053;
   proxy_http_version 1.1;
   proxy_set_header Host \$host;
   proxy_set_header X-Real-IP \$remote_addr;
   proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
   proxy_set_header X-Forwarded-Proto \$scheme;
   proxy_set_header Upgrade \$http_upgrade;
   proxy_set_header Connection "upgrade";
  }
  location /$WS_PATH {
   proxy_pass http://127.0.0.1:10000;
   proxy_http_version 1.1;
   proxy_set_header Host \$host;
   proxy_set_header Upgrade \$http_upgrade;
   proxy_set_header Connection "upgrade";
   proxy_read_timeout 86400s;
  }
  location /$XHTTP_PATH {
   proxy_pass http://127.0.0.1:10001;
   proxy_http_version 1.1;
   proxy_set_header Host \$host;
   proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
   proxy_buffering off;
   proxy_read_timeout 86400s;
  }
 }
}
EOF
seed() {
 i=0
 while [ \$i -lt 60 ]; do curl -fsS "http://127.0.0.1:2053/$PANEL_PATH/" >/dev/null 2>&1 && break; i=\$((i+1)); sleep 2; done
 rm -f /tmp/cookies.txt
 curl -sS -c /tmp/cookies.txt "http://127.0.0.1:2053/$PANEL_PATH/" -o /tmp/login.html || true
 TOKEN=\$(sed -n 's/.*name="csrf-token" content="\([^"]*\)".*/\1/p' /tmp/login.html | head -1)
 [ -z "\$TOKEN" ] && TOKEN=\$(curl -sS -b /tmp/cookies.txt -c /tmp/cookies.txt "http://127.0.0.1:2053/$PANEL_PATH/csrf-token" | sed -n 's/.*"obj":"\([^"]*\)".*/\1/p')
 echo "seed csrf present: \$([ -n \"\$TOKEN\" ] && echo yes || echo no)"
 curl -sS -b /tmp/cookies.txt -c /tmp/cookies.txt -H "X-CSRF-Token: \$TOKEN" --data-urlencode "username=$ADMIN_USER" --data-urlencode "password=$ADMIN_PASS" "http://127.0.0.1:2053/$PANEL_PATH/login"; echo
 add_inbound() {
  curl -sS -b /tmp/cookies.txt -H "X-CSRF-Token: \$TOKEN" \
   --data-urlencode "up=0" --data-urlencode "down=0" --data-urlencode "total=0" \
   --data-urlencode "remark=\$1" --data-urlencode "enable=true" --data-urlencode "expiryTime=0" \
   --data-urlencode "listen=127.0.0.1" --data-urlencode "port=\$2" --data-urlencode "protocol=vless" \
   --data-urlencode "settings={\"clients\":[{\"id\":\"$CLIENT_UUID\",\"flow\":\"\",\"email\":\"\$3\",\"limitIp\":0,\"totalGB\":0,\"expiryTime\":0,\"enable\":true,\"tgId\":\"\",\"subId\":\"sub7795\",\"comment\":\"\",\"reset\":0}],\"decryption\":\"none\",\"fallbacks\":[]}" \
   --data-urlencode "streamSettings=\$4" \
   --data-urlencode "sniffing={\"enabled\":true,\"destOverride\":[\"http\",\"tls\",\"quic\",\"fakedns\"],\"metadataOnly\":false,\"routeOnly\":false}" \
   "http://127.0.0.1:2053/$PANEL_PATH/panel/api/inbounds/add"; echo
 }
 add_inbound ws-7795 10000 user-ws "{\"network\":\"ws\",\"security\":\"none\",\"wsSettings\":{\"acceptProxyProtocol\":false,\"path\":\"/$WS_PATH\",\"host\":\"\"}}"
 add_inbound xhttp-7795 10001 user-xhttp "{\"network\":\"xhttp\",\"security\":\"none\",\"xhttpSettings\":{\"path\":\"/$XHTTP_PATH\",\"host\":\"\",\"mode\":\"auto\",\"extra\":{}}}"
}
seed &
nginx -c /tmp/nginx.conf -t && nginx -c /tmp/nginx.conf
echo "panel path /$PANEL_PATH/ ws /$WS_PATH xhttp /$XHTTP_PATH port $PORT"
exec ./x-ui
