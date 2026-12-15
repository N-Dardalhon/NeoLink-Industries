#!/bin/sh
# Boucle 5 - Serveur web de la DMZ (WEB01, 172.16.0.10) : nginx en HTTPS
set -e
apk add -q nginx openssl
[ -f /etc/ssl/neolink.crt ] || openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -subj "/CN=www.neolink.intra" -keyout /etc/ssl/neolink.key -out /etc/ssl/neolink.crt 2>/dev/null
mkdir -p /var/www/neolink
cat > /var/www/neolink/index.html <<'HTML'
<!doctype html><meta charset="utf-8"><title>NeoLink Industries</title>
<h1>NeoLink Industries</h1><p>Site vitrine - serveur WEB01 en DMZ (172.16.0.10)</p>
HTML
cat > /etc/nginx/http.d/default.conf <<'CONF'
server {
    listen 443 ssl;
    server_name www.neolink.intra;
    ssl_certificate     /etc/ssl/neolink.crt;
    ssl_certificate_key /etc/ssl/neolink.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    root /var/www/neolink;
    index index.html;
}
CONF
rc-update add nginx default >/dev/null
rc-service nginx restart
echo "=== WEB01 OK ==="
