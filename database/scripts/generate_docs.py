#!/usr/bin/env python3
"""
Sinh ERD (Mermaid) và từ điển dữ liệu TRỰC TIẾP từ MySQL đã migrate -> tài liệu luôn khớp schema thật.
Đầu ra: docs/database/erd.md, docs/database/data-dictionary.md, database/erd/fealen-overview.mmd
Chạy:   python3 database/scripts/generate_docs.py   (cần DB đã migrate; cấu hình qua DB_* / MYSQL_SOCKET)
"""
import os, re, pathlib
import mysql.connector

ROOT = pathlib.Path(__file__).resolve().parents[2]
cfg = dict(user=os.getenv("DB_USER", "root"), password=os.getenv("DB_PASSWORD", ""), charset="utf8mb4")
DB = os.getenv("DB_NAME", "fealen_delivery")
if os.getenv("MYSQL_SOCKET"): cfg["unix_socket"] = os.environ["MYSQL_SOCKET"]
else: cfg.update(host=os.getenv("DB_HOST", "127.0.0.1"), port=int(os.getenv("DB_PORT", "3306")))
conn = mysql.connector.connect(**cfg); cur = conn.cursor(dictionary=True)
cur.execute(f"USE `{DB}`")

def q(sql, *p):
    cur.execute(sql, p)
    # information_schema trả tên cột HOA/thường tùy phiên bản -> chuẩn hóa về chữ thường
    return [{k.lower(): v for k, v in r.items()} for r in cur.fetchall()]

DOMAINS = [
 ("Identity & Auth", "Tài khoản, vai trò, phiên đăng nhập, cấu hình hệ thống",
  ["roles","users","user_roles","permissions","role_permissions","refresh_tokens","verification_tokens","system_settings","system_counters"]),
 ("Restaurant & Catalog", "Nhà hàng, nhân sự, hồ sơ pháp lý, danh mục, món ăn",
  ["restaurants","restaurant_members","restaurant_documents","categories","foods","food_images"]),
 ("Customer", "Địa chỉ giao hàng, giỏ hàng, món yêu thích",
  ["user_addresses","carts","cart_items","favorites"]),
 ("Orders & Promotions", "Đơn hàng, chi tiết (snapshot tiền, hoa hồng), cấu hình phí, máy trạng thái, lịch sử, khuyến mãi",
  ["fee_configs","coupons","coupon_usages","orders","order_items","order_status_transitions","order_status_history"]),
 ("Delivery", "Hồ sơ shipper, giao hàng, phân công, lịch sử, vị trí (tùy chọn)",
  ["shipper_profiles","shipper_documents","deliveries","delivery_assignment_attempts","delivery_status_transitions","delivery_status_history",
   "shipper_current_locations","shipper_location_history"]),
 ("Payments", "Phương thức (COD, MoMo, PayOS), thanh toán, giao dịch cổng, callback (idempotency), máy trạng thái, hoàn tiền",
  ["payment_methods","payments","payment_transactions","payment_webhook_events","payment_status_transitions","payment_status_history",
   "payment_refunds","refund_status_transitions","payment_refund_history"]),
 ("Reviews", "Đánh giá đơn (nhà hàng/shipper) và từng món",
  ["reviews","review_items"]),
 ("Platform", "Thông báo, outbox realtime, nhật ký hoạt động, metadata file (Cloudinary/Object Storage)",
  ["notifications","realtime_events","activity_logs","media_assets"]),
]
DOMAIN_OF = {t: d[0] for d in DOMAINS for t in d[2]}
AUDIT_FK = {"approved_by","reviewed_by","assigned_by","updated_by","created_by","actor_user_id","collected_by","changed_by"}

COL_DESC = {
 "id":"Khóa chính tự tăng","created_at":"Thời điểm tạo (UTC)","updated_at":"Thời điểm cập nhật gần nhất (UTC, tự động)",
 "deleted_at":"Thời điểm xóa mềm (NULL = chưa xóa)","name":"Tên","code":"Mã định danh duy nhất","description":"Mô tả",
 "full_name":"Họ tên","email":"Email","phone":"Số điện thoại","avatar_url":"URL ảnh đại diện","address_line":"Số nhà, tên đường",
 "ward":"Phường/Xã","district":"Quận/Huyện","city":"Tỉnh/Thành phố","latitude":"Vĩ độ (WGS84)","longitude":"Kinh độ (WGS84)",
 "logo_url":"URL logo","cover_url":"URL ảnh bìa","image_url":"URL hình ảnh","file_url":"URL file trong kho riêng tư",
 "sort_order":"Thứ tự hiển thị (nhỏ hiển thị trước)","is_active":"Đang hoạt động","is_default":"Là mặc định",
 "recipient_name":"Tên người nhận","recipient_phone":"SĐT người nhận","delivery_note":"Ghi chú cho shipper",
 "note":"Ghi chú","quantity":"Số lượng (1-99)","unit_price":"Đơn giá","line_total":"Thành tiền","subtotal":"Tổng tiền hàng",
 "delivery_fee":"Phí giao hàng","discount_amount":"Số tiền giảm giá","total_amount":"Tổng thanh toán","amount":"Số tiền (VND)",
 "status":"Trạng thái","old_status":"Trạng thái trước","new_status":"Trạng thái sau","actor_role":"Vai trò người thực hiện",
 "expires_at":"Thời điểm hết hạn (UTC)","revoked_at":"Thời điểm thu hồi (UTC)","consumed_at":"Thời điểm đã sử dụng (UTC)",
 "reviewed_at":"Thời điểm duyệt (UTC)","review_note":"Ghi chú của người duyệt","approved_at":"Thời điểm duyệt (UTC)",
 "paid_at":"Thời điểm thanh toán thành công (UTC)","placed_at":"Thời điểm đặt đơn (UTC)","confirmed_at":"Thời điểm nhà hàng xác nhận (UTC)",
 "assigned_at":"Thời điểm phân công (UTC)","accepted_at":"Thời điểm shipper chấp nhận (UTC)","picked_up_at":"Thời điểm lấy món (UTC)",
 "delivered_at":"Thời điểm giao thành công (UTC)","recorded_at":"Thời điểm ghi nhận (UTC)","read_at":"Thời điểm đã đọc (UTC)",
 "offered_at":"Thời điểm gửi lời mời (UTC)","responded_at":"Thời điểm phản hồi (UTC)","released_at":"Thời điểm hoàn lại lượt dùng (UTC)",
 "starts_at":"Bắt đầu hiệu lực (UTC)","ends_at":"Hết hiệu lực (UTC)","replied_at":"Thời điểm nhà hàng phản hồi (UTC)",
 "reject_reason":"Lý do từ chối","failure_reason":"Lý do giao thất bại","cancellation_reason":"Lý do hủy","status_reason":"Lý do đổi trạng thái",
 "verification_note":"Ghi chú duyệt hồ sơ","vehicle_type":"Loại phương tiện","vehicle_plate":"Biển số xe","is_available":"Đang sẵn sàng/còn món",
 "verification_status":"Trạng thái duyệt hồ sơ","member_role":"Vai trò trong nhà hàng","doc_type":"Loại hồ sơ",
 "heading":"Hướng di chuyển 0-359°","speed_kmh":"Tốc độ (km/h)","preparation_minutes":"Thời gian chuẩn bị (phút)",
 "min_order_amount":"Giá trị đơn tối thiểu","opening_time":"Giờ mở cửa","closing_time":"Giờ đóng cửa",
 "title":"Tiêu đề","body":"Nội dung","data":"Dữ liệu đính kèm (JSON)","payload":"Nội dung sự kiện (JSON)","type":"Loại",
 "event_type":"Loại sự kiện","action":"Hành động","entity_type":"Loại đối tượng bị tác động","entity_id":"ID đối tượng bị tác động",
 "ip_address":"Địa chỉ IP","user_agent":"User-Agent của client","device_name":"Tên thiết bị","before_data":"Dữ liệu trước khi đổi (JSON)",
 "after_data":"Dữ liệu sau khi đổi (JSON)","provider":"Nhà cung cấp cổng thanh toán","rating":"Điểm 1-5","comment":"Nội dung nhận xét",
 "restaurant_reply":"Phản hồi của nhà hàng","raw_response":"Phản hồi thô từ cổng (đã loại dữ liệu nhạy cảm)","response_code":"Mã phản hồi của cổng",
 "response_message":"Thông điệp phản hồi của cổng","provider_order_code":"Mã đơn gửi sang cổng thanh toán",
 "provider_transaction_id":"Mã giao dịch phía cổng thanh toán","request_reference":"Mã yêu cầu duy nhất (idempotency)",
 "refunded_amount":"Tổng tiền đã hoàn","discount_type":"Kiểu giảm giá","discount_value":"Giá trị giảm","max_discount_amount":"Trần giảm giá",
 "usage_limit_total":"Giới hạn tổng lượt dùng","usage_limit_per_user":"Giới hạn lượt dùng mỗi người","used_count":"Số lượt đã dùng",
 "setting_key":"Khóa cấu hình","setting_value":"Giá trị (dạng chuỗi)","value_type":"Kiểu dữ liệu của giá trị","order_code":"Mã đơn hiển thị",
 "cancel_actor":"Ai hủy đơn","idempotency_key":"Khóa chống tạo trùng đơn","offered_by":"Ai gửi lời mời","shipper_earning":"Thu nhập shipper",
 "food_name_snapshot":"Tên món tại thời điểm đặt","food_image_snapshot":"Ảnh món tại thời điểm đặt","restaurant_name_snapshot":"Tên nhà hàng tại thời điểm đặt",
 "delivery_address_snapshot":"Địa chỉ giao tại thời điểm đặt","delivery_latitude":"Vĩ độ điểm giao","delivery_longitude":"Kinh độ điểm giao",
 "password_hash":"Hash mật khẩu","token_hash":"SHA-256 của token","family_id":"UUID chuỗi rotation","purpose":"Mục đích sử dụng",
 "attempt_count":"Số lần nhập sai","from_status":"Trạng thái nguồn","to_status":"Trạng thái đích","attempt_no":"Lần thử thứ",
 "failed_login_count":"Số lần đăng nhập sai liên tiếp","locked_until":"Khóa tạm thời đến (UTC)","last_login_at":"Lần đăng nhập gần nhất (UTC)",
 "last_used_at":"Lần dùng gần nhất (UTC)","revoke_reason":"Lý do thu hồi","email_verified_at":"Thời điểm xác minh email (UTC)",
 "phone_verified_at":"Thời điểm xác minh SĐT (UTC)","label":"Nhãn (Nhà, Công ty...)","is_online":"Thanh toán trực tuyến",
 "process_status":"Trạng thái xử lý","error_message":"Thông báo lỗi","signature_valid":"Chữ ký callback hợp lệ","event_id":"Mã sự kiện duy nhất từ cổng",
 "received_at":"Thời điểm nhận (UTC)","processed_at":"Thời điểm xử lý xong (UTC)","published_at":"Thời điểm đã phát qua TCP (UTC, NULL = chưa phát)",
 "slot_no":"Ô (slot) shipper đang chiếm","max_concurrent_deliveries":"Giới hạn số chuyến đồng thời","storage_key":"Khóa lưu trữ (public_id/object key)","bucket":"Bucket/cloud name","mime_type":"MIME type","size_bytes":"Dung lượng (byte)","width":"Chiều rộng (px)","height":"Chiều cao (px)","original_filename":"Tên file gốc","checksum_sha256":"SHA-256 của file","visibility":"Phạm vi truy cập (PUBLIC/PRIVATE)","client_app":"Ứng dụng đã đăng nhập","target_email":"Email nhận OTP","code_hash":"HMAC của mã OTP","code_salt":"Muối ngẫu nhiên","invalidated_at":"Thời điểm vô hiệu hóa (UTC)","send_status":"Trạng thái gửi email","sent_at":"Thời điểm gửi (UTC)","send_error":"Lý do gửi lỗi","requested_ip":"IP yêu cầu","max_attempts":"Số lần thử tối đa","attempt_no":"Lần giao thứ mấy của đơn","failed_at":"Thời điểm báo giao thất bại (UTC)","returned_at":"Thời điểm nhà hàng nhận lại món (UTC)","return_note":"Ghi chú khi nhận lại món","is_accepting_orders":"Nhà hàng đang nhận đơn","accepting_updated_at":"Lần đổi trạng thái nhận đơn gần nhất (UTC)","confirm_deadline_at":"Hạn nhà hàng phải xác nhận (UTC)","distance_km":"Khoảng cách ước lượng (km)","distance_source":"Cách tính khoảng cách","fee_formula_code":"Mã công thức phí","platform_commission_rate":"Tỷ lệ hoa hồng nền tảng","platform_commission":"Hoa hồng nền tảng (VND)","restaurant_payout":"Tiền nhà hàng được nhận (VND)","shipper_share_rate":"Tỷ lệ phí giao chuyển cho shipper","shipper_payout":"Tiền shipper được nhận (VND)","formula_code":"Mã công thức","delivery_fee_flat":"Phí giao cố định (VND)","delivery_fee_per_km":"Phí giao theo km (dự phòng)","free_distance_km":"Quãng đường miễn phí (dự phòng)","effective_from":"Hiệu lực từ (UTC)","effective_to":"Hiệu lực đến (UTC)","activated_at":"Thời điểm kích hoạt (UTC)","activated_by":"Người kích hoạt","refund_mode":"Cách hoàn tiền","environment":"Môi trường credentials","credentials_verified_at":"Thời điểm xác minh credentials thật (UTC)","payment_url":"Link thanh toán","deeplink":"Deeplink mở ví","qr_payload":"Dữ liệu mã QR","reason_code":"Mã lý do","reason_note":"Ghi chú lý do","processing_mode":"Cách xử lý hoàn tiền","manual_reference":"Mã chuyển khoản thủ công","provider_refund_id":"Mã hoàn tiền phía cổng","module":"Phân hệ","counter_key":"Khóa bộ đếm","counter_value":"Giá trị bộ đếm","strategy":"Chiến lược chọn shipper","provider_resource_type":"Loại tài nguyên phía nhà cung cấp","provider_delivery_type":"Kiểu phân phối","provider_asset_id":"Mã tài nguyên phía nhà cung cấp","upload_expires_at":"Hạn chữ ký tải lên (UTC)","verified_at":"Thời điểm Backend xác minh (UTC)","refund_reserved_amount":"Tổng hoàn tiền đang giữ chỗ","requested_by_role":"Vai trò người yêu cầu","slot_no":"Ô (slot) shipper đang chiếm","storage_key":"Khóa lưu trữ (public_id/object key)","bucket":"Bucket/cloud name","mime_type":"MIME type","size_bytes":"Dung lượng (byte)","width":"Chiều rộng (px)","height":"Chiều cao (px)","original_filename":"Tên file gốc","checksum_sha256":"SHA-256 của file","visibility":"Phạm vi truy cập (PUBLIC/PRIVATE)","client_app":"Ứng dụng đã đăng nhập","target_email":"Email nhận OTP","code_hash":"HMAC của mã OTP","code_salt":"Muối ngẫu nhiên","invalidated_at":"Thời điểm vô hiệu hóa (UTC)","send_status":"Trạng thái gửi email","sent_at":"Thời điểm gửi (UTC)","send_error":"Lý do gửi lỗi","requested_ip":"IP yêu cầu","max_attempts":"Số lần thử tối đa","restaurant_rating":"Điểm nhà hàng 1-5","shipper_rating":"Điểm shipper 1-5","completed_at":"Thời điểm đạt trạng thái cuối (UTC)",
}
FK_PURPOSE = {"approved_by":"Admin duyệt","reviewed_by":"Admin duyệt hồ sơ","assigned_by":"Admin phân quyền","created_by":"Người tạo",
 "updated_by":"Người cập nhật","actor_user_id":"Người thực hiện","collected_by":"Shipper thu tiền mặt","customer_id":"Khách hàng",
 "restaurant_id":"Nhà hàng","shipper_id":"Shipper","user_id":"Người dùng","order_id":"Đơn hàng","food_id":"Món ăn","category_id":"Danh mục",
 "cart_id":"Giỏ hàng","coupon_id":"Mã khuyến mãi","address_id":"Địa chỉ giao hàng","payment_id":"Thanh toán","method_id":"Phương thức thanh toán",
 "asset_id":"File (metadata ở media_assets)","avatar_asset_id":"Ảnh đại diện (media_assets)","logo_asset_id":"Logo (media_assets)","cover_asset_id":"Ảnh bìa (media_assets)","image_asset_id":"Ảnh (media_assets)","owner_user_id":"Người tải lên","fee_config_id":"Cấu hình phí đã áp dụng","assigned_by_user_id":"Admin đã phân công","return_confirmed_by":"Người xác nhận đã nhận lại món","requested_by":"Người yêu cầu","processed_by":"Người xử lý","transaction_id":"Giao dịch cổng liên quan","permission_id":"Quyền","asset_id":"File (metadata ở media_assets)","avatar_asset_id":"Ảnh đại diện (media_assets)","logo_asset_id":"Logo (media_assets)","cover_asset_id":"Ảnh bìa (media_assets)","image_asset_id":"Ảnh (media_assets)","owner_user_id":"Người tải lên","delivery_id":"Giao hàng","review_id":"Đánh giá","order_item_id":"Dòng chi tiết đơn","role_id":"Vai trò","replaced_by_id":"Token thay thế"}

tables = [r["table_name"] for r in q("SELECT table_name FROM information_schema.tables WHERE table_schema=%s AND table_type='BASE TABLE' ORDER BY table_name", DB)]
tables = [t for t in tables if t != "schema_migrations"]
tcomment = {r["table_name"]: r["table_comment"] for r in q("SELECT table_name, table_comment FROM information_schema.tables WHERE table_schema=%s", DB)}
cols = {t: q("SELECT * FROM information_schema.columns WHERE table_schema=%s AND table_name=%s ORDER BY ordinal_position", DB, t) for t in tables}
fks = q("""SELECT k.table_name, k.constraint_name, k.column_name, k.referenced_table_name rt, k.referenced_column_name rc,
                  r.delete_rule, k.ordinal_position
           FROM information_schema.key_column_usage k
           JOIN information_schema.referential_constraints r ON r.constraint_schema=k.constraint_schema AND r.constraint_name=k.constraint_name AND r.table_name=k.table_name
           WHERE k.table_schema=%s AND k.referenced_table_name IS NOT NULL ORDER BY k.table_name, k.constraint_name, k.ordinal_position""", DB)
fks = [f for f in fks if f["table_name"] in tables]
idx = {}
for r in q("SELECT table_name, index_name, non_unique, column_name, seq_in_index FROM information_schema.statistics WHERE table_schema=%s ORDER BY table_name,index_name,seq_in_index", DB):
    idx.setdefault(r["table_name"], {}).setdefault(r["index_name"], {"unique": not r["non_unique"], "cols": []})["cols"].append(r["column_name"])
checks = {}
for r in q("""SELECT tc.table_name, tc.constraint_name, cc.check_clause FROM information_schema.table_constraints tc
              JOIN information_schema.check_constraints cc ON cc.constraint_schema=tc.constraint_schema AND cc.constraint_name=tc.constraint_name
              WHERE tc.table_schema=%s AND tc.constraint_type='CHECK' ORDER BY tc.table_name, tc.constraint_name""", DB):
    checks.setdefault(r["table_name"], []).append((r["constraint_name"], r["check_clause"]))
trigs = {}
for r in q("SELECT event_object_table t, trigger_name, action_timing, event_manipulation FROM information_schema.triggers WHERE trigger_schema=%s ORDER BY trigger_name", DB):
    trigs.setdefault(r["t"], []).append((r["trigger_name"], f'{r["action_timing"]} {r["event_manipulation"]}'))

pk = {t: [c["column_name"] for c in cols[t] if c["column_key"] == "PRI"] for t in tables}
fk_cols = {t: {f["column_name"] for f in fks if f["table_name"] == t} for t in tables}
uniq_single = {t: {v["cols"][0] for v in idx.get(t, {}).values() if v["unique"] and len(v["cols"]) == 1} for t in tables}

def is_generated(c): return any(k in (c["extra"] or "").upper() for k in ("VIRTUAL GENERATED", "STORED GENERATED"))
def mm_type(c): return re.sub(r"[^a-z]", "", c["data_type"].lower()) or "text"

def relationship_lines(table_filter=None, hide_audit=False):
    lines = []
    grouped = {}
    for f in fks:   # gộp FK nhiều cột (hiện không có) theo constraint
        grouped.setdefault((f["table_name"], f["constraint_name"]), []).append(f)
    for (t, _), parts in sorted(grouped.items()):
        f = parts[0]; col = f["column_name"]; parent = f["rt"]
        if hide_audit and col in AUDIT_FK: continue
        if table_filter is not None and t not in table_filter and parent not in table_filter: continue
        ccol = next(c for c in cols[t] if c["column_name"] == col)
        left = "|o" if ccol["is_nullable"] == "YES" else "||"
        right = "o|" if (col in uniq_single[t] or pk[t] == [col]) else "o{"
        lines.append(f'    {parent} {left}--{right} {t} : "{col}"')
    return lines

def entity_block(t, only_keys):
    out = [f"    {t} {{"]
    for c in cols[t]:
        n = c["column_name"]
        if is_generated(c): continue
        marks = []
        if n in pk[t]: marks.append("PK")
        if n in fk_cols[t]: marks.append("FK")
        if n in uniq_single[t] and n not in pk[t]: marks.append("UK")
        if only_keys and not marks: continue
        out.append(f"        {mm_type(c)} {n}" + (" " + ",".join(marks) if marks else ""))
    out.append("    }")
    return out

def diagram(tbls, hide_audit, only_keys, filt=None):
    lines = ["erDiagram"]
    for t in tbls: lines += entity_block(t, only_keys)
    lines += relationship_lines(filt, hide_audit)
    return "\n".join(lines)

# ---------------------------------------------------------------- erd.md
overview = diagram(tables, True, True)
(ROOT / "database/erd").mkdir(exist_ok=True)
(ROOT / "database/erd/fealen-overview.mmd").write_text(overview + "\n", encoding="utf-8")

md = ["# ERD – Fealen Delivery\n",
      "> **Tài liệu TỰ SINH** từ MySQL đã migrate bởi `database/scripts/generate_docs.py` – không sửa tay. "
      "Quan hệ và cardinality được đọc trực tiếp từ Foreign Key/UNIQUE thật nên luôn khớp `schema.sql`.\n",
      f"Tổng số: **{len(tables)} bảng**, **{len({(f['table_name'], f['constraint_name']) for f in fks})} khóa ngoại**.\n",
      "## Cách đọc ký hiệu\n",
      "| Ký hiệu | Ý nghĩa |", "|---|---|",
      "| `\\|\\|--o{` | Một – nhiều, **bắt buộc** có cha (FK `NOT NULL`) |",
      "| `\\|o--o{` | Một – nhiều, cha **tùy chọn** (FK cho phép `NULL`) |",
      "| `\\|\\|--o\\|` | Một – một (FK có `UNIQUE`/là khóa chính) |",
      "| `PK` / `FK` / `UK` | Khóa chính / Khóa ngoại / Ràng buộc duy nhất (cột đơn) |\n",
      "Nhãn trên đường nối là **tên cột FK** nằm ở bảng con.\n",
      "## 1. Tổng quan toàn hệ thống\n",
      "Chỉ hiển thị cột khóa (PK/FK/UK). Các FK “người thực hiện/người duyệt” (`approved_by`, `reviewed_by`, `actor_user_id`, "
      "`created_by`, `assigned_by`, `collected_by`...) **không vẽ** ở sơ đồ này cho đỡ rối; chúng có trong sơ đồ từng nhóm và trong "
      "[từ điển dữ liệu](data-dictionary.md).\n",
      "```mermaid", overview, "```\n"]
for i, (name, desc, tbls) in enumerate(DOMAINS, start=2):
    md += [f"## {i}. {name}\n", f"{desc}.\n", "```mermaid", diagram(tbls, False, False, set(tbls)), "```\n"]
    ext = sorted({f["rt"] for f in fks if f["table_name"] in tbls and f["rt"] not in tbls} |
                 {f["table_name"] for f in fks if f["rt"] in tbls and f["table_name"] not in tbls})
    if ext: md.append("*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): " + ", ".join(f"`{e}`" for e in ext) + ".*\n")
(ROOT / "docs/database/erd.md").write_text("\n".join(md), encoding="utf-8")

# ---------------------------------------------------------------- data-dictionary.md
undescribed = []
def clean_check(cl):
    cl = cl.replace("_utf8mb4", "").replace("\\'", "'").replace("`", "")
    cl = re.sub(r"\(\(([^()]*)\)\)", r"(\1)", cl)   # bỏ ngoặc thừa do MySQL tự thêm
    return cl.replace("|", "\\|")

def col_desc(t, c):
    n = c["column_name"]
    if c["column_comment"]: return c["column_comment"]
    if n in fk_cols[t]:
        f = next(f for f in fks if f["table_name"] == t and f["column_name"] == n)
        return f'{FK_PURPOSE.get(n, "Tham chiếu")} → `{f["rt"]}.{f["rc"]}`'
    if n in COL_DESC: return COL_DESC[n]
    undescribed.append(f"{t}.{n}"); return "—"

d = ["# Từ điển dữ liệu – Fealen Delivery\n",
     "> **Tài liệu TỰ SINH** từ MySQL đã migrate bởi `database/scripts/generate_docs.py` – không sửa tay. "
     "Mô tả cột lấy từ `COMMENT` trong migration; cột không có comment dùng mô tả chuẩn theo tên cột.\n",
     "Quy ước: thời gian `DATETIME(3)` luôn **UTC**; tiền `DECIMAL(12,2)` đơn vị VND; ID `BIGINT UNSIGNED`; "
     "cột *sinh tự động* (generated) do MySQL tự tính, không ghi trực tiếp.\n",
     "## Mục lục\n"]
for name, desc, tbls in DOMAINS:
    d.append(f"- **{name}**: " + ", ".join(f"[`{t}`](#{t})" for t in tbls))
d.append("")
for name, desc, tbls in DOMAINS:
    d += [f"---\n\n## Nhóm: {name}\n"]
    for t in tbls:
        d += [f'### {t}\n', f"**{tcomment.get(t) or ''}**\n"]
        d.append(f"- **Khóa chính (PK):** " + ", ".join(f"`{c}`" for c in pk[t]))
        tf = [f for f in fks if f["table_name"] == t]
        if tf:
            d.append("- **Khóa ngoại (FK):**")
            for f in tf: d.append(f"  - `{f['column_name']}` → `{f['rt']}.{f['rc']}` (ON DELETE {f['delete_rule']}) – `{f['constraint_name']}`")
        else: d.append("- **Khóa ngoại (FK):** không có")
        uks = [(n, v["cols"]) for n, v in idx.get(t, {}).items() if v["unique"] and n != "PRIMARY"]
        if uks: d.append("- **Unique:** " + "; ".join(f"`{n}`({', '.join(c)})" for n, c in uks))
        ixs = [(n, v["cols"]) for n, v in idx.get(t, {}).items() if not v["unique"]]
        if ixs: d.append("- **Index:** " + "; ".join(f"`{n}`({', '.join(c)})" for n, c in ixs))
        if t in checks:
            d.append("- **CHECK:**")
            for n, cl in checks[t]: d.append(f"  - `{n}`: `{clean_check(cl)}`")
        if t in trigs: d.append("- **Trigger:** " + "; ".join(f"`{n}` ({e})" for n, e in trigs[t]))
        d += ["", "| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |", "|--:|---|---|:-:|---|:-:|---|"]
        for i, c in enumerate(cols[t], 1):
            n = c["column_name"]; key = []
            if n in pk[t]: key.append("PK")
            if n in fk_cols[t]: key.append("FK")
            if n in uniq_single[t] and n not in pk[t]: key.append("UK")
            gen = is_generated(c)
            default = c["column_default"]
            if gen: default = "*(sinh tự động)*"
            elif default is None: default = "" if c["is_nullable"] == "NO" else "NULL"
            else:
                default = f"`{default}`"
                if "on update" in (c["extra"] or "").lower(): default += " + ON UPDATE"
            typ = c["column_type"].replace("|", "\\|")
            desc_txt = col_desc(t, c).replace("|", "\\|").replace("\n", " ")
            d.append(f"| {i} | `{n}` | `{typ}` | {'✓' if c['is_nullable']=='YES' else ''} | {default} | {','.join(key)} | {desc_txt} |")
        d.append("")
(ROOT / "docs/database/data-dictionary.md").write_text("\n".join(d), encoding="utf-8")

# ---------------------------------------------------------------- ma trận trạng thái (4 máy trạng thái) + ma trận quyền Admin
ROLES = ["CUSTOMER", "RESTAURANT", "SHIPPER", "ADMIN", "SYSTEM"]
MACHINES = [
 dict(file="order-status-matrix.md", title="Ma trận chuyển trạng thái ĐƠN HÀNG", table="order_status_transitions", entity="orders", start="PENDING_CONFIRMATION", start_label="Khách đặt đơn",
      note="Trigger `trg_orders_bu_guard` còn kiểm các điều kiện đi kèm: thanh toán online phải PAID trước khi nhà hàng xác nhận; lấy món/giao/giao xong cần chuyến giao tương ứng; "
           "kết thúc đơn (hủy/hết hạn) hoặc giao lại chỉ khi mọi chuyến giao đã đóng. Backend còn kiểm *quyền sở hữu* (khách của đơn / nhà hàng của đơn / shipper được phân công).",
      vi={"PENDING_CONFIRMATION":"Chờ nhà hàng xác nhận","CONFIRMED":"Đã xác nhận","PREPARING":"Đang chuẩn bị","READY_FOR_PICKUP":"Sẵn sàng giao",
          "PICKED_UP":"Shipper đã lấy món","DELIVERING":"Đang giao","DELIVERED":"Đã giao","CANCELLED":"Đã hủy","DELIVERY_FAILED":"Giao thất bại (chờ Admin xử lý)","EXPIRED":"Hết hạn xác nhận"}),
 dict(file="delivery-status-matrix.md", title="Ma trận chuyển trạng thái GIAO HÀNG (mỗi lần giao)", table="delivery_status_transitions", entity="deliveries", start="WAITING_FOR_ASSIGNMENT", start_label="Nhà hàng xác nhận đơn, tạo lần giao",
      note="Phân công v1 do **Admin** thực hiện, shipper phải xác nhận; shipper từ chối hoặc quá hạn thì chuyến quay về `WAITING_FOR_ASSIGNMENT` để Admin phân công lại. "
           "`FAILED` **không phải trạng thái cuối**: shipper vẫn giữ ô (slot) cho tới khi nhà hàng/Admin xác nhận đã nhận lại món (`RETURNED`). Chỉ khi chuyến đóng (`DELIVERED`, `RETURNED`, `CANCELLED`) shipper mới nhận đơn mới.",
      vi={"WAITING_FOR_ASSIGNMENT":"Chờ Admin phân công","ASSIGNED":"Đã phân công, chờ shipper xác nhận","ACCEPTED":"Shipper đã xác nhận","PICKED_UP":"Đã lấy món","DELIVERING":"Đang giao",
          "DELIVERED":"Đã giao (đóng chuyến)","FAILED":"Giao thất bại, đang trả món","RETURNED":"Nhà hàng đã nhận lại món (đóng chuyến)","CANCELLED":"Đã hủy (đóng chuyến)"}),
 dict(file="payment-status-matrix.md", title="Ma trận chuyển trạng thái THANH TOÁN", table="payment_status_transitions", entity="payments", start="PENDING", start_label="Tạo cùng đơn hàng",
      note="`EXPIRED/CANCELLED -> PAID` dành cho **thanh toán đến muộn** (cổng báo thành công sau khi đơn đã hết hạn/hủy): Backend ghi nhận và tạo ngay yêu cầu hoàn tiền. "
           "COD chuyển `PAID` khi shipper thu tiền; online chỉ do hệ thống sau callback hợp lệ.",
      vi={"PENDING":"Chờ thanh toán","PROCESSING":"Đang xử lý (đã tạo giao dịch ở cổng)","PAID":"Đã thanh toán","FAILED":"Thất bại","EXPIRED":"Hết hạn","CANCELLED":"Đã hủy",
          "PARTIALLY_REFUNDED":"Đã hoàn một phần","REFUNDED":"Đã hoàn toàn bộ"}),
 dict(file="refund-status-matrix.md", title="Ma trận chuyển trạng thái HOÀN TIỀN", table="refund_status_transitions", entity="payment_refunds", start="REQUESTED", start_label="Hệ thống hoặc Admin tạo yêu cầu",
      note="Chỉ thanh toán **online đã thu** mới có hoàn tiền; COD chưa thu tiền thì không cần. Yêu cầu do hệ thống tạo (đơn hết hạn/hủy) được tự duyệt khi `refund.auto_approve_system = true`; "
           "các yêu cầu khác cần ADMIN_FINANCE (hoặc SUPER_ADMIN) duyệt. Cách xử lý: gọi API hoàn tiền của cổng hoặc chuyển khoản thủ công và ghi mã giao dịch.",
      vi={"REQUESTED":"Đã yêu cầu","APPROVED":"Đã duyệt","REJECTED":"Từ chối","PROCESSING":"Đang xử lý hoàn tiền","COMPLETED":"Hoàn tất","FAILED":"Thất bại (có thể thử lại)","CANCELLED":"Đã hủy"}),
]
for mc in MACHINES:
    enum_col = next(c["column_type"] for c in cols[mc["entity"]] if c["column_name"] == "status")
    order_enum = re.findall(r"'([A-Z_]+)'", enum_col)
    trans = {}
    for r in q(f"SELECT from_status, to_status, actor_role FROM {mc['table']}"):
        trans.setdefault((r["from_status"], r["to_status"]), set()).add(r["actor_role"])
    ordered = [(k, trans[k]) for k in sorted(trans, key=lambda k: (order_enum.index(k[0]), order_enum.index(k[1])))]
    terminal = [t for t in order_enum if not any(a == t for a, _ in trans)]
    m = [f"# {mc['title']}\n",
         f"> **Tài liệu TỰ SINH** từ bảng `{mc['table']}` bởi `database/scripts/generate_docs.py` – không sửa tay.\n",
         "Đây là **nguồn sự thật duy nhất** cho: (1) Backend kiểm tra *ai* được chuyển trạng thái nào; (2) trigger DB chặn mọi chuyển trạng thái không có trong bảng (kể cả khi lỗi code Backend hoặc sửa DB trực tiếp).\n",
         mc["note"] + "\n", "## Sơ đồ trạng thái\n", "```mermaid", "stateDiagram-v2", f"    [*] --> {mc['start']} : {mc['start_label']}"]
    for (a, b), roles in ordered: m.append(f"    {a} --> {b} : {', '.join(x for x in ROLES if x in roles)}")
    for t in terminal: m.append(f"    {t} --> [*]")
    m += ["```\n", "## Ma trận quyền\n", "| Từ trạng thái | Sang trạng thái | " + " | ".join(ROLES) + " |", "|---|---|" + ":-:|" * len(ROLES)]
    for (a, b), roles in ordered:
        m.append(f"| `{a}` ({mc['vi'][a]}) | `{b}` ({mc['vi'][b]}) | " + " | ".join("✓" if x in roles else "" for x in ROLES) + " |")
    m += ["", "**Trạng thái cuối (không có đường đi ra):** " + ", ".join(f"`{t}` ({mc['vi'][t]})" for t in terminal) + ".\n"]
    (ROOT / "docs/requirements" / mc["file"]).write_text("\n".join(m), encoding="utf-8")

admin_roles = [r["code"] for r in q("SELECT code FROM roles WHERE code IN ('SUPER_ADMIN','ADMIN_OPERATIONS','ADMIN_FINANCE') ORDER BY FIELD(code,'SUPER_ADMIN','ADMIN_OPERATIONS','ADMIN_FINANCE')")]
perms = q("SELECT p.code, p.module, p.description FROM permissions p ORDER BY p.module, p.code")
grant = {(r["rc"], r["pc"]) for r in q("SELECT r.code rc, p.code pc FROM role_permissions rp JOIN roles r ON r.id=rp.role_id JOIN permissions p ON p.id=rp.permission_id")}
rb = ["# Ma trận phân quyền Admin (RBAC)\n",
      "> **Tài liệu TỰ SINH** từ bảng `permissions` và `role_permissions` (seed `001_reference.sql`) bởi `database/scripts/generate_docs.py` – không sửa tay.\n",
      "Ba vai trò Admin dùng chung **ứng dụng Android Admin** (phiên `client_app=ADMIN`) nhưng thấy/làm được khác nhau. Backend kiểm quyền theo bảng này ở mọi endpoint `/api/v1/admin/*`. "
      "Không có đăng ký Admin công khai; SUPER_ADMIN đầu tiên tạo bằng CLI/seed bảo mật; luôn còn ít nhất một SUPER_ADMIN đang hoạt động (trigger DB); chỉ SUPER_ADMIN gán được vai trò Admin.\n",
      "| Phân hệ | Quyền | Mô tả | " + " | ".join(admin_roles) + " |", "|---|---|---|" + ":-:|" * len(admin_roles)]
for p_ in perms:
    rb.append(f"| {p_['module']} | `{p_['code']}` | {p_['description']} | " + " | ".join("✓" if (r, p_["code"]) in grant else "" for r in admin_roles) + " |")
rb += ["", "Tổng số quyền theo vai trò: " + " · ".join(f"**{r}**: {sum(1 for p_ in perms if (r, p_['code']) in grant)}/{len(perms)}" for r in admin_roles) + ".\n"]
(ROOT / "docs/requirements/admin-rbac-matrix.md").write_text("\n".join(rb), encoding="utf-8")

ncols = sum(len(v) for v in cols.values())
print(f"Đã sinh: erd.md, data-dictionary.md, 4 ma trận trạng thái, admin-rbac-matrix.md, erd/fealen-overview.mmd | {len(tables)} bảng, {ncols} cột, {len(fks)} FK")
if undescribed: print("CỘT CHƯA CÓ MÔ TẢ:", ", ".join(undescribed))
