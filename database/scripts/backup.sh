#!/usr/bin/env bash
# Sao lưu logic (mysqldump) nén gzip vào database/backups/. Nhất quán nhờ --single-transaction (InnoDB).
# Dùng: backup.sh [thư_mục_đích]
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"
out_dir="${1:-$DB_DIR/backups}"; mkdir -p "$out_dir"
out="$out_dir/${DB_NAME}_$(date -u +%Y%m%d_%H%M%S)Z.sql.gz"
mysqldump "${MYSQL_CONN[@]}" --single-transaction --routines --triggers --events \
  --no-tablespaces --set-gtid-purged=OFF --hex-blob --databases "$DB_NAME" | gzip -9 > "$out"
gzip -t "$out"                       # kiểm tra file nén không hỏng
echo "Đã sao lưu: $out ($(du -h "$out" | cut -f1))"
