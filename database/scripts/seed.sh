#!/usr/bin/env bash
# Dùng: seed.sh [reference|demo|all]   (mặc định: reference)
# demo bị chặn khi APP_ENV=production.
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"
mode="${1:-reference}"
case "$mode" in
  reference|all) echo "  seed 001_reference.sql"; dbname < "$DB_DIR/seeds/001_reference.sql" ;;
esac
case "$mode" in
  demo|all)
    [ "${APP_ENV:-development}" = "production" ] && { echo "LỖI: không nạp dữ liệu demo trên production." >&2; exit 1; }
    echo "  seed 002_demo.sql"; dbname < "$DB_DIR/seeds/002_demo.sql" ;;
  reference) ;;
  *) echo "Cách dùng: seed.sh [reference|demo|all]" >&2; exit 2 ;;
esac
