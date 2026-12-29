#!/usr/bin/env bash
# Ghép migrations -> database/schema.sql (cài mới 1 lệnh) và seeds -> docs/database/seed.sql.
# schema.sql ghi sẵn bảng schema_migrations để sau này migrate.sh chạy tiếp được (đồng bộ checksum).
# Chạy lại sau MỖI lần thêm/sửa migration hoặc seed.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
OUT=schema.sql
{
  echo "-- ============================================================"
  echo "-- FEALEN DELIVERY - schema đầy đủ (TỰ SINH từ migrations/ bởi scripts/build_schema.sh - KHÔNG sửa tay)"
  echo "-- MySQL 8.0+ | InnoDB | utf8mb4 | thời gian lưu UTC"
  echo "-- Nạp bằng:  mysql -u root -p --default-character-set=utf8mb4 < schema.sql"
  echo "-- (file dùng lệnh DELIMITER nên phải nạp bằng mysql client, không dán vào công cụ không hỗ trợ)"
  echo "-- ============================================================"
  echo "SET NAMES utf8mb4;"
  echo "SET time_zone = '+00:00';"
  echo "CREATE DATABASE IF NOT EXISTS fealen_delivery CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;"
  echo "USE fealen_delivery;"
  echo
  for f in migrations/*.sql; do echo "-- >>>>>>>> $(basename "$f")"; cat "$f"; echo; done
  echo "-- >>>>>>>> schema_migrations"
  echo "CREATE TABLE schema_migrations ("
  echo "  version VARCHAR(20) NOT NULL PRIMARY KEY, filename VARCHAR(200) NOT NULL,"
  echo "  checksum CHAR(64) NOT NULL, applied_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)) ENGINE=InnoDB;"
  echo "INSERT INTO schema_migrations (version, filename, checksum) VALUES"
  first=1
  for f in migrations/*.sql; do
    n="$(basename "$f")"; v="${n%%_*}"; s="$(sha256sum "$f" | cut -d' ' -f1)"
    [ $first -eq 1 ] || echo ","; first=0
    printf "('%s','%s','%s')" "$v" "$n" "$s"
  done
  echo ";"
} > "$OUT"

{
  echo "-- ============================================================"
  echo "-- FEALEN DELIVERY - seed (TỰ SINH từ seeds/ bởi scripts/build_schema.sh - KHÔNG sửa tay)"
  echo "-- Phần 1: dữ liệu tham chiếu (production-safe). Phần 2: dữ liệu demo (CHỈ dev/test)."
  echo "-- ============================================================"
  echo "SET NAMES utf8mb4; SET time_zone = '+00:00'; USE fealen_delivery;"
  for f in seeds/*.sql; do echo; echo "-- >>>>>>>> $(basename "$f")"; cat "$f"; done
} > ../docs/database/seed.sql

cp "$OUT" ../docs/database/schema.sql
echo "Đã tạo: database/schema.sql, docs/database/schema.sql, docs/database/seed.sql"
