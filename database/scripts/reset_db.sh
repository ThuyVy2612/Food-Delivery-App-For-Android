#!/usr/bin/env bash
# XÓA TOÀN BỘ database rồi tạo lại + migrate + seed(all). Chỉ dùng cho dev/test.
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"
[ "${APP_ENV:-development}" = "production" ] && { echo "LỖI: từ chối reset trên production." >&2; exit 1; }
[ "${1:-}" = "--yes" ] || { echo "Lệnh này sẽ XÓA database '$DB_NAME'. Chạy lại với --yes để xác nhận." >&2; exit 2; }
db -e "DROP DATABASE IF EXISTS \`$DB_NAME\`"
"$SCRIPT_DIR/migrate.sh"
"$SCRIPT_DIR/seed.sh" all
