#!/usr/bin/env bash
# Khôi phục từ file .sql hoặc .sql.gz tạo bởi backup.sh. GHI ĐÈ database hiện có.
# Dùng: restore.sh <file> --yes
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"
file="${1:-}"; [ -f "$file" ] || { echo "Cách dùng: restore.sh <file.sql[.gz]> --yes" >&2; exit 2; }
[ "${2:-}" = "--yes" ] || { echo "Sẽ GHI ĐÈ database '$DB_NAME'. Chạy lại với --yes." >&2; exit 2; }
if [[ "$file" == *.gz ]]; then gzip -dc "$file" | db; else db < "$file"; fi
echo "Đã khôi phục từ $file"
