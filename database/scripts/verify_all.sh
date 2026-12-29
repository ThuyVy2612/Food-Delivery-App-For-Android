#!/usr/bin/env bash
# Chạy MỘT LỆNH toàn bộ kiểm chứng Phase 1 trên DB test. Cần: mysql client, python3 + mysql-connector-python,
# quyền tạo/xóa database (DB_USER=root). XÓA và dựng lại database $DB_NAME -> chỉ dùng dev/test.
source "$(dirname "${BASH_SOURCE[0]}")/_env.sh"
[ "${APP_ENV:-development}" = "production" ] && { echo "Từ chối chạy trên production." >&2; exit 1; }
[ "${1:-}" = "--yes" ] || { echo "Sẽ XÓA và dựng lại database '$DB_NAME'. Chạy lại với --yes." >&2; exit 2; }
FAIL=0
step() { echo; echo "################ $1"; shift; "$@" || { echo ">>> THẤT BẠI: $*"; FAIL=1; }; }
step "1/7 Dựng DB sạch: migrate + seed (reference + demo)" "$SCRIPT_DIR/reset_db.sh" --yes
step "2/7 Test ràng buộc/trigger/bất biến (test_schema.py)" python3 "$DB_DIR/tests/test_schema.py"
step "3/7 Test đa luồng (test_concurrency.py)"            python3 "$DB_DIR/tests/test_concurrency.py"
step "4/7 Build schema.sql + seed.sql"                     "$SCRIPT_DIR/build_schema.sh"
step "5/7 Sinh lại ERD / từ điển / ma trận từ DB"          python3 "$SCRIPT_DIR/generate_docs.py"
step "6/7 Kiểm tra nhất quán SQL ↔ ERD ↔ tài liệu"         python3 "$SCRIPT_DIR/check_consistency.py"
step "7/7 Kiểm tra CẤM FIREBASE/WebSocket (tài liệu, mã, cấu hình, source cũ)" python3 "$SCRIPT_DIR/check_no_firebase.py"
echo; [ $FAIL -eq 0 ] && echo "=== TẤT CẢ ĐẠT ===" || echo "=== CÓ LỖI (xem phía trên) ==="
exit $FAIL
