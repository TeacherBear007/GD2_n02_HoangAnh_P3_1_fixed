#!/usr/bin/env bash
# Chạy TRÊN SERVER, tại thư mục dự án (workflow CD gọi qua SSH):
#   bash deploy/scripts/deploy.sh
# Luồng: gắn tag :previous cho image đang chạy -> build + up -> verify -> lỗi thì rollback
set -euo pipefail
cd "$(dirname "$0")/../.."

PORT=18082
IMAGES=(watchstore-api watchstore-web)

[ -f .env ] || { echo "Thiếu .env (chạy setup-server.sh trước)"; exit 1; }

# Cổng đang bị người khác dùng thì dừng NGAY, chưa thay đổi gì trên server
bash deploy/scripts/check-port.sh "$PORT" || { echo "Hủy deploy để không ảnh hưởng tài nguyên khác."; exit 1; }

verify() {
  for _ in $(seq 1 30); do
    if curl -fsS "http://127.0.0.1:$PORT/api/health"   >/dev/null 2>&1 \
    && curl -fsS "http://127.0.0.1:$PORT/api/db-check" >/dev/null 2>&1 \
    && curl -fsS "http://127.0.0.1:$PORT/"             >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  return 1
}

echo "== Lưu bản đang chạy làm :previous (để rollback) =="
for img in "${IMAGES[@]}"; do
  if docker image inspect "$img:latest" >/dev/null 2>&1; then
    docker tag "$img:latest" "$img:previous"
  fi
done

echo "== Build + khởi động bản mới =="
docker compose up -d --build --remove-orphans

echo "== Verify: /api/health, /api/db-check, / =="
if verify; then
  echo "DEPLOY OK"
  curl -sS "http://127.0.0.1:$PORT/api/health"; echo
  curl -sS "http://127.0.0.1:$PORT/api/db-check"; echo
  docker image prune -f >/dev/null
  docker compose ps
  exit 0
fi

echo "!! VERIFY THẤT BẠI -> ROLLBACK về bản trước"
docker compose logs --tail=40 backend nginx || true
if docker image inspect watchstore-api:previous >/dev/null 2>&1 \
&& docker image inspect watchstore-web:previous >/dev/null 2>&1; then
  for img in "${IMAGES[@]}"; do docker tag "$img:previous" "$img:latest"; done
  docker compose up -d --no-build --force-recreate backend nginx
  if verify; then echo "Đã rollback, hệ thống chạy lại bản cũ."; else echo "Rollback xong nhưng verify vẫn lỗi - cần kiểm tra tay."; fi
else
  echo "Không có bản :previous (lần deploy đầu tiên) - không thể rollback."
fi
exit 1
