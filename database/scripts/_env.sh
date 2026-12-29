#!/usr/bin/env bash
# Nạp cấu hình kết nối DB. Ưu tiên biến môi trường; nếu có file .env ở gốc repo thì đọc thêm.
# KHÔNG in mật khẩu ra màn hình; mật khẩu truyền qua MYSQL_PWD (không xuất hiện trong danh sách tiến trình).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DB_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$DB_DIR/.." && pwd)"

if [ -f "$REPO_ROOT/.env" ]; then
  while IFS='=' read -r key value; do
    case "$key" in DB_*|MYSQL_SOCKET|APP_ENV) [ -z "${!key:-}" ] && export "$key=${value%\"}" ;; esac
  done < <(grep -E '^(DB_|MYSQL_SOCKET|APP_ENV)' "$REPO_ROOT/.env" | sed -e 's/^\([A-Z_]*\)="\{0,1\}/\1=/')
fi

: "${DB_HOST:=127.0.0.1}" "${DB_PORT:=3306}" "${DB_USER:=root}" "${DB_NAME:=fealen_delivery}"
[ -n "${DB_PASSWORD:-}" ] && export MYSQL_PWD="$DB_PASSWORD"

MYSQL_CONN=(--default-character-set=utf8mb4 -u"$DB_USER")
if [ -n "${MYSQL_SOCKET:-}" ]; then MYSQL_CONN+=(--socket="$MYSQL_SOCKET"); else MYSQL_CONN+=(-h"$DB_HOST" -P"$DB_PORT"); fi

db()    { mysql "${MYSQL_CONN[@]}" "$@"; }
dbname(){ mysql "${MYSQL_CONN[@]}" "$DB_NAME" "$@"; }
sha()   { sha256sum "$1" | cut -d' ' -f1; }
