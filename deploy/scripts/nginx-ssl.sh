#!/usr/bin/env bash
# Cấu hình Nginx HOST + SSL/TLS (idempotent: chạy lại nhiều lần vẫn an toàn).
#  - Chưa có chứng chỉ: bật Nginx HTTP -> certbot --nginx (KHÔNG dùng certonly)
#  - Luôn: cài cấu hình HTTPS đầy đủ của repo -> nginx -t -> reload
# Cần root (hoặc sudo không hỏi mật khẩu). Email lấy từ biến EMAIL hoặc CERTBOT_EMAIL trong .env
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo -n bash "$(readlink -f "$0")" "$@"

DOMAIN="${DOMAIN:-hoanganhproj2.hoanganhplus01.io.vn}"
HERE="$(cd "$(dirname "$0")" && pwd)"
NGINX_SRC="$HERE/../nginx"
APP_DIR="$(cd "$HERE/../.." && pwd)"
SITE=/etc/nginx/sites-available/hoanganhproj2.conf
CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"

if [ ! -f "$CERT" ]; then
  EMAIL="${EMAIL:-}"
  if [ -z "$EMAIL" ] && [ -f "$APP_DIR/.env" ]; then
    EMAIL="$(grep -E '^CERTBOT_EMAIL=' "$APP_DIR/.env" | cut -d= -f2- || true)"
  fi
  [ -n "$EMAIL" ] || { echo "Chưa có chứng chỉ và thiếu email (EMAIL hoặc CERTBOT_EMAIL trong .env)"; exit 1; }

  echo "== Bước 1: Nginx HTTP =="
  install -m 644 "$NGINX_SRC/hoanganhproj2.bootstrap.conf" "$SITE"
  ln -sf "$SITE" /etc/nginx/sites-enabled/hoanganhproj2.conf
  nginx -t
  systemctl enable --now nginx
  systemctl reload nginx

  echo "== Bước 2: xin chứng chỉ bằng certbot --nginx =="
  certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos -m "$EMAIL" --no-eff-email --redirect
else
  echo "Đã có chứng chỉ cho $DOMAIN, bỏ qua bước xin chứng chỉ."
fi

echo "== Bước 3: cài cấu hình HTTPS đầy đủ (TLS tự viết) =="
install -m 644 "$NGINX_SRC/hoanganhproj2.conf" "$SITE"
ln -sf "$SITE" /etc/nginx/sites-enabled/hoanganhproj2.conf
nginx -t
systemctl reload nginx
echo "Nginx host + SSL/TLS: OK"
