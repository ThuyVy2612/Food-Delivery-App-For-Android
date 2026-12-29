#!/usr/bin/env bash
# Áp dụng các migration chưa chạy theo thứ tự tên file. Mỗi migration chỉ chạy 1 lần.
# Nếu file migration đã chạy bị sửa (checksum khác) -> DỪNG: không bao giờ sửa migration cũ, hãy tạo file mới.
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"

db -e "CREATE DATABASE IF NOT EXISTS \`$DB_NAME\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci"
dbname -e "CREATE TABLE IF NOT EXISTS schema_migrations (
  version VARCHAR(20) NOT NULL PRIMARY KEY, filename VARCHAR(200) NOT NULL,
  checksum CHAR(64) NOT NULL, applied_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)) ENGINE=InnoDB"

applied=0
for f in "$DB_DIR"/migrations/*.sql; do
  name="$(basename "$f")"; version="${name%%_*}"; sum="$(sha "$f")"
  existing="$(dbname -N -e "SELECT checksum FROM schema_migrations WHERE version='$version'")"
  if [ -n "$existing" ]; then
    [ "$existing" = "$sum" ] || { echo "LỖI: migration $name đã bị sửa sau khi áp dụng (checksum khác)." >&2; exit 1; }
    echo "  bỏ qua  $name (đã áp dụng)"; continue
  fi
  echo "  áp dụng $name"
  if ! dbname < "$f"; then
    echo "LỖI khi áp dụng $name. DDL của MySQL KHÔNG tự rollback nên migration có thể đã chạy DỞ DANG." >&2
    echo "  - Dev/test : scripts/reset_db.sh --yes (xóa và dựng lại)." >&2
    echo "  - Production: khôi phục từ bản backup tạo TRƯỚC khi migrate (scripts/restore.sh), sửa migration rồi chạy lại." >&2
    echo "  - Lỗi 1419 (SUPER/binary log): xem chú thích về log_bin_trust_function_creators trong docker-compose.yml." >&2
    exit 1
  fi
  dbname -e "INSERT INTO schema_migrations (version, filename, checksum) VALUES ('$version','$name','$sum')"
  applied=$((applied+1))
done
echo "Hoàn tất: $applied migration mới."
# Dữ liệu tham chiếu (máy trạng thái, quyền RBAC, cấu hình phí...) do seed 001 giữ; migration chỉ đổi cấu trúc.
# Nạp lại (idempotent) sau khi có migration mới để DB không rơi vào trạng thái thiếu dữ liệu tham chiếu (đặt NO_SEED=1 để bỏ qua).
if [ "$applied" -gt 0 ] && [ "${NO_SEED:-0}" != "1" ]; then "$SCRIPT_DIR/seed.sh" reference; fi
