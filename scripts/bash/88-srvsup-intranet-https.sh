set -e
# Certificat de l'intranet signé par NeoLink-CA : clé lisible par root seul
install -d -m 700 /srv/intranet-tls && install -m 600 /tmp/intranet.key /srv/intranet-tls/intranet.key && install -m 644 /tmp/intranet.crt /srv/intranet-tls/intranet.crt
rm -f /tmp/intranet.key /tmp/intranet.crt
# NeoLink-CA ajoutée au magasin de confiance de SRV-SUP
install -m 644 /tmp/NeoLink-CA.crt /usr/local/share/ca-certificates/NeoLink-CA.crt && rm -f /tmp/NeoLink-CA.crt && update-ca-certificates >/dev/null
install -d -m 755 /srv/intranet-conf
cat > /srv/intranet-conf/default.conf <<'CONF'
# Intranet NeoLink : HTTP conservé pour les contrôles internes, HTTPS avec le certificat de la PKI interne
server {
    listen 80;
    listen 443 ssl;
    server_name intranet.neolink.intra srv-sup.neolink.intra 192.168.174.25;
    ssl_certificate     /etc/nginx/tls/intranet.crt;
    ssl_certificate_key /etc/nginx/tls/intranet.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    root /usr/share/nginx/html;
    index index.html;
}
CONF
docker rm -f intranet >/dev/null
docker run -d --name intranet --restart unless-stopped -p 80:80 -p 443:443 \
  -v /srv/intranet:/usr/share/nginx/html:ro -v /srv/intranet-conf:/etc/nginx/conf.d:ro -v /srv/intranet-tls:/etc/nginx/tls:ro nginx:alpine >/dev/null
sleep 2; docker ps --format '{{.Names}} {{.Status}} {{.Ports}}' | grep intranet
curl -s -o /dev/null -w "depuis SRV-SUP : HTTPS %{http_code}, certificat vérifié=%{ssl_verify_result} (0 = OK)\n" --resolve intranet.neolink.intra:443:127.0.0.1 https://intranet.neolink.intra/
