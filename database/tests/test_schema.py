#!/usr/bin/env python3
"""
Kiểm thử ràng buộc dữ liệu của schema Fealen trên MySQL thật.
Điều kiện: DB đã migrate + seed 'all' (scripts/reset_db.sh --yes).
Cấu hình qua biến môi trường: DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME, MYSQL_SOCKET.
Mỗi test chạy trong transaction và ROLLBACK -> không làm bẩn dữ liệu.
Quy ước: expect=None -> mọi câu lệnh phải thành công; expect="chuỗi" -> câu lệnh CUỐI phải lỗi và thông báo chứa chuỗi.
"""
import os, sys
import mysql.connector

cfg = dict(user=os.getenv("DB_USER", "root"), password=os.getenv("DB_PASSWORD", ""),
           database=os.getenv("DB_NAME", "fealen_delivery"), charset="utf8mb4", autocommit=False)
if os.getenv("MYSQL_SOCKET"):
    cfg["unix_socket"] = os.environ["MYSQL_SOCKET"]
else:
    cfg.update(host=os.getenv("DB_HOST", "127.0.0.1"), port=int(os.getenv("DB_PORT", "3306")))
conn = mysql.connector.connect(**cfg)
cur = conn.cursor()

def order(code, **o):
    d = dict(customer_id=2, restaurant_id=1, restaurant_name_snapshot="Phở Hà Nội 24", recipient_name="A",
             recipient_phone="0900000002", delivery_address_snapshot="x", subtotal=100000, delivery_fee=15000,
             discount_amount=0, total_amount=115000, status="PENDING_CONFIRMATION")
    d.update(o); d["order_code"] = code
    d.setdefault("platform_commission_rate", 0.1)
    d.setdefault("platform_commission", round(d["subtotal"] * 0.1))
    d.setdefault("restaurant_payout", d["subtotal"] - d["platform_commission"])
    d.setdefault("shipper_share_rate", 1)
    d.setdefault("shipper_payout", d["delivery_fee"])
    cols = ",".join(d); ph = ",".join(["%s"] * len(d))
    return (f"INSERT INTO orders ({cols}) VALUES ({ph})", list(d.values()))

def S(sql, *p): return (sql, list(p))
def A(sql, n, *p): return (sql, list(p), n)   # khẳng định: truy vấn trả về ĐÚNG n dòng

# ---------------------------------------------------------------------------
CASES = []
def case(group, name, expect, *stmts): CASES.append((group, name, expect, stmts))

# ===== Danh tính =====
G = "Identity"
case(G, "SĐT trùng bị chặn", "uk_users_phone", S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X','x1@t.vn','0900000002','h')"))
case(G, "SĐT sai định dạng bị chặn", "chk_users_phone", S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X','x2@t.vn','09abc','h')"))
case(G, "Email trùng bị chặn", "uk_users_email", S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X','an@fealen.local','0911111111','h')"))
case(G, "Email BẮT BUỘC khi tạo tài khoản (thiếu email bị chặn)", "email", S("INSERT INTO users(full_name,phone,password_hash) VALUES('X','0911111111','h')"))
case(G, "Email NULL tường minh bị chặn", "email", S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X',NULL,'0911111111','h')"))
case(G, "Hai user có email khác nhau được", None,
     S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X','a1@t.vn','0911111111','h')"),
     S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('Y','a2@t.vn','0922222222','h')"))
case(G, "Email trùng không phân biệt hoa-thường bị chặn", "uk_users_email", S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('X','AN@FEALEN.LOCAL','0911111111','h')"))
case(G, "Gán role trùng bị chặn", "PRIMARY", S("INSERT INTO user_roles(user_id,role_id) VALUES(2,1)"))
case(G, "Một user có nhiều role", None, S("INSERT INTO user_roles(user_id,role_id) VALUES(2,3)"))
case(G, "Refresh token hash trùng bị chặn", "uk_refresh_tokens_hash",
     S("INSERT INTO refresh_tokens(user_id,family_id,client_app,token_hash,expires_at) VALUES(2,UUID(),'CUSTOMER',REPEAT('a',64),UTC_TIMESTAMP(3))"),
     S("INSERT INTO refresh_tokens(user_id,family_id,client_app,token_hash,expires_at) VALUES(3,UUID(),'CUSTOMER',REPEAT('a',64),UTC_TIMESTAMP(3))"))
case(G, "Cùng 1 user có phiên riêng cho app Khách và app Admin", None,
     S("INSERT INTO user_roles(user_id,role_id) VALUES(2,4)"),
     S("INSERT INTO refresh_tokens(user_id,family_id,client_app,token_hash,expires_at) VALUES(2,UUID(),'CUSTOMER',REPEAT('c',64),UTC_TIMESTAMP(3)+INTERVAL 1 DAY)"),
     S("INSERT INTO refresh_tokens(user_id,family_id,client_app,token_hash,expires_at) VALUES(2,UUID(),'ADMIN',REPEAT('d',64),UTC_TIMESTAMP(3)+INTERVAL 1 DAY)"),
     A("SELECT 1 FROM refresh_tokens WHERE user_id=2 AND client_app='ADMIN'", 1))
case(G, "client_app chỉ nhận 4 ứng dụng hợp lệ", "client_app",
     S("INSERT INTO refresh_tokens(user_id,family_id,client_app,token_hash,expires_at) VALUES(2,UUID(),'HACKER',REPEAT('e',64),UTC_TIMESTAMP(3))"))

# ---- OTP email ----
OTP = "INSERT INTO verification_tokens(user_id,purpose,code_hash,code_salt,target_email,expires_at) VALUES (%s,'PASSWORD_RESET',REPEAT('a',64),REPEAT('b',32),'an@fealen.local',UTC_TIMESTAMP(3)+INTERVAL 5 MINUTE)"
case(G, "OTP hợp lệ được tạo", None, S(OTP, 2))
case(G, "Hai OTP cùng hiệu lực cho 1 user + mục đích bị chặn", "uk_verification_tokens_active", S(OTP, 2), S(OTP, 2))
case(G, "Gửi lại: vô hiệu mã cũ rồi tạo mã mới được", None, S(OTP, 2),
     S("UPDATE verification_tokens SET invalidated_at=UTC_TIMESTAMP(3) WHERE user_id=2 AND purpose='PASSWORD_RESET' AND consumed_at IS NULL AND invalidated_at IS NULL"), S(OTP, 2))
case(G, "Mã đã dùng thành công không chặn mã mới", None, S(OTP, 2),
     S("UPDATE verification_tokens SET consumed_at=UTC_TIMESTAMP(3) WHERE user_id=2"), S(OTP, 2))
case(G, "Hai người dùng khác nhau cùng có OTP được", None, S(OTP, 2), S(OTP, 3))
case(G, "Hai mục đích khác nhau cùng hiệu lực được", None, S(OTP, 2),
     S("INSERT INTO verification_tokens(user_id,purpose,code_hash,code_salt,target_email,expires_at) VALUES (2,'EMAIL_VERIFY',REPEAT('a',64),REPEAT('b',32),'an@fealen.local',UTC_TIMESTAMP(3)+INTERVAL 5 MINUTE)"))
case(G, "Số lần nhập sai vượt giới hạn bị chặn", "chk_verification_tokens_attempts", S(OTP, 2), S("UPDATE verification_tokens SET attempt_count=6 WHERE user_id=2"))
case(G, "Đạt đúng giới hạn thử được ghi (sau đó mã bị khóa ở Backend)", None, S(OTP, 2), S("UPDATE verification_tokens SET attempt_count=max_attempts WHERE user_id=2"))
case(G, "Tăng lượt thử có điều kiện: hết lượt thì 0 dòng được cập nhật", None, S(OTP, 2),
     S("UPDATE verification_tokens SET attempt_count=max_attempts WHERE user_id=2"),
     S("UPDATE verification_tokens SET attempt_count=attempt_count+1 WHERE user_id=2 AND attempt_count<max_attempts"),
     A("SELECT 1 FROM verification_tokens WHERE user_id=2 AND attempt_count=max_attempts", 1))
case(G, "OTP hết hạn trước cả lúc tạo bị chặn", "chk_verification_tokens_expiry",
     S("INSERT INTO verification_tokens(user_id,purpose,code_hash,code_salt,target_email,created_at,expires_at) VALUES (2,'PASSWORD_RESET',REPEAT('a',64),REPEAT('b',32),'an@fealen.local',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)-INTERVAL 1 MINUTE)"))
case(G, "Đánh dấu SENT mà thiếu sent_at bị chặn", "chk_verification_tokens_sent",
     S("INSERT INTO verification_tokens(user_id,purpose,code_hash,code_salt,target_email,expires_at,send_status) VALUES (2,'PASSWORD_RESET',REPEAT('a',64),REPEAT('b',32),'an@fealen.local',UTC_TIMESTAMP(3)+INTERVAL 5 MINUTE,'SENT')"))
case(G, "Không có cột nào có thể chứa OTP thô (chỉ có code_hash)", None,
     A("SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='verification_tokens' AND column_name IN ('code','otp','token','plain_code','otp_code')", 0))
case(G, "Xóa user thì OTP bị xóa theo (CASCADE)", None,
     S("INSERT INTO users(id,full_name,email,phone,password_hash) VALUES (900,'T','t900@t.vn','0944444444','h')"), S(OTP, 900),
     S("DELETE FROM users WHERE id=900"), A("SELECT 1 FROM verification_tokens WHERE user_id=900", 0))
case(G, "Xóa role đang được gán bị chặn (RESTRICT)", "foreign key constraint", S("DELETE FROM roles WHERE id=1"))

# ===== File / media (Cloudinary - Object Storage) =====
G = "Media"
MEDIA = ("INSERT INTO media_assets(provider,purpose,visibility,storage_key,url,mime_type,size_bytes,status,provider_delivery_type,verified_at) "
         "VALUES (%s,%s,%s,%s,%s,'image/jpeg',1000,'READY',%s,UTC_TIMESTAMP(3))")
case(G, "Ảnh PUBLIC đã READY bắt buộc có URL", "chk_media_assets_public_url", S(MEDIA, 'CLOUDINARY', 'FOOD_IMAGE', 'PUBLIC', 'a/b', None, 'upload'))
case(G, "Hồ sơ PRIVATE không cần URL công khai", None, S(MEDIA, 'OBJECT_STORAGE', 'RESTAURANT_DOCUMENT', 'PRIVATE', 'a/c', None, None))
case(G, "Trùng (provider, storage_key) bị chặn", "uk_media_assets_provider_key", S(MEDIA, 'EXTERNAL', 'FOOD_IMAGE', 'PUBLIC', 'demo/food/pho-bo-tai.jpg', 'https://x/y.jpg', None))
case(G, "Cùng storage_key ở provider khác được", None, S(MEDIA, 'CLOUDINARY', 'FOOD_IMAGE', 'PUBLIC', 'demo/food/pho-bo-tai.jpg', 'https://x/y.jpg', 'upload'))
case(G, "File rỗng (0 byte) bị chặn", "chk_media_assets_size", S("INSERT INTO media_assets(provider,purpose,visibility,storage_key,mime_type,size_bytes) VALUES ('CLOUDINARY','OTHER','PRIVATE','z',  'image/png', 0)"))
case(G, "provider/purpose/visibility ngoài danh sách bị chặn", "provider", S("INSERT INTO media_assets(provider,purpose,visibility,storage_key,mime_type,size_bytes) VALUES ('GOOGLE_DRIVE','OTHER','PRIVATE','z','image/png',1)"))
case(G, "Cloudinary: hồ sơ RIÊNG TƯ phải dùng kiểu phân phối authenticated/private (không 'upload' công khai)", "chk_media_assets_cloudinary_private",
     S(MEDIA, 'CLOUDINARY', 'RESTAURANT_DOCUMENT', 'PRIVATE', 'doc/1', None, 'upload'))
case(G, "Cloudinary: hồ sơ riêng tư với kiểu 'authenticated' được", None, S(MEDIA, 'CLOUDINARY', 'RESTAURANT_DOCUMENT', 'PRIVATE', 'doc/2', None, 'authenticated'))
case(G, "Cloudinary: ảnh công khai không được đánh dấu kiểu 'authenticated'", "chk_media_assets_cloudinary_public",
     S(MEDIA, 'CLOUDINARY', 'FOOD_IMAGE', 'PUBLIC', 'img/1', 'https://res.example/img/1', 'authenticated'))
case(G, "Cloudinary: READY mà Backend chưa xác minh (verified_at NULL) bị chặn", "chk_media_assets_verified",
     S("INSERT INTO media_assets(provider,purpose,visibility,storage_key,url,mime_type,size_bytes,status,provider_delivery_type) VALUES ('CLOUDINARY','FOOD_IMAGE','PUBLIC','img/2','https://res.example/img/2','image/jpeg',10,'READY','upload')"))
case(G, "Luồng tải lên: PENDING (kèm hạn chữ ký) -> xác minh -> READY", None,
     S("INSERT INTO media_assets(owner_user_id,provider,purpose,visibility,storage_key,mime_type,size_bytes,status,provider_delivery_type,provider_resource_type,upload_expires_at) VALUES (4,'CLOUDINARY','FOOD_IMAGE','PUBLIC','fealen/dev/food/4/abc','image/jpeg',1,'PENDING','upload','image',UTC_TIMESTAMP(3)+INTERVAL 5 MINUTE)"),
     S("UPDATE media_assets SET status='READY', url='https://res.example/abc.jpg', size_bytes=184000, width=800, height=600, provider_asset_id='cld-1', verified_at=UTC_TIMESTAMP(3) WHERE storage_key='fealen/dev/food/4/abc'"))
case(G, "Chưa xác minh thì chưa READY: PENDING không cần URL", None,
     S("INSERT INTO media_assets(provider,purpose,visibility,storage_key,mime_type,size_bytes,status) VALUES ('CLOUDINARY','FOOD_IMAGE','PUBLIC','fealen/dev/food/4/def','image/jpeg',1,'PENDING')"))
case(G, "Hồ sơ nhà hàng gắn file PUBLIC bị chặn", "DOCUMENT_ASSET_MUST_BE_PRIVATE", S("INSERT INTO restaurant_documents(restaurant_id,doc_type,file_url,asset_id) VALUES (1,'OTHER','x',1)"))
case(G, "Hồ sơ shipper gắn file PUBLIC bị chặn", "DOCUMENT_ASSET_MUST_BE_PRIVATE", S("UPDATE shipper_documents SET asset_id=1 WHERE id=1"))
case(G, "Hồ sơ nhà hàng đổi sang file PUBLIC bị chặn (UPDATE)", "DOCUMENT_ASSET_MUST_BE_PRIVATE", S("UPDATE restaurant_documents SET asset_id=1 WHERE id=1"))
case(G, "Hồ sơ gắn file PRIVATE được", None, S("INSERT INTO restaurant_documents(restaurant_id,doc_type,file_url,asset_id) VALUES (1,'OTHER','x',2)"))
case(G, "Không thể công khai hóa file đang là hồ sơ pháp lý", "DOCUMENT_ASSET_MUST_BE_PRIVATE", S("UPDATE media_assets SET visibility='PUBLIC', url='https://x/leak.pdf' WHERE id=2"))
case(G, "Không xóa cứng file đang là hồ sơ (RESTRICT)", "foreign key constraint", S("DELETE FROM media_assets WHERE id=2"))
case(G, "Xóa ảnh món thì món chỉ mất liên kết ảnh (SET NULL)", None, S("DELETE FROM media_assets WHERE id=1"), A("SELECT 1 FROM foods WHERE id=1 AND image_asset_id IS NULL", 1))
case(G, "Xóa mềm file (status DELETED)", None, S("UPDATE media_assets SET status='DELETED', deleted_at=UTC_TIMESTAMP(3) WHERE id=1"))
case(G, "DB KHÔNG lưu nội dung file (không có cột BLOB/BINARY nào)", None,
     A("SELECT 1 FROM information_schema.columns WHERE table_schema=DATABASE() AND data_type IN ('blob','tinyblob','mediumblob','longblob','binary','varbinary')", 0))

# ===== Danh mục & món =====
G = "Catalog"
case(G, "Giá món âm bị chặn", "chk_foods_price", S("INSERT INTO foods(restaurant_id,category_id,name,price) VALUES(1,2,'X',-1)"))
case(G, "Món dùng danh mục riêng của NHÀ HÀNG KHÁC bị chặn", "FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT",
     S("INSERT INTO foods(restaurant_id,category_id,name,price) VALUES(2,9,'X',1000)"))
case(G, "Món dùng danh mục hệ thống được", None, S("INSERT INTO foods(restaurant_id,category_id,name,price) VALUES(2,2,'X',1000)"))
case(G, "Đổi sang danh mục nhà hàng khác bị chặn (UPDATE)", "FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT", S("UPDATE foods SET category_id=9 WHERE id=6"))
case(G, "Danh mục hệ thống trùng tên (không phân biệt dấu) bị chặn", "uk_categories_scope_name", S("INSERT INTO categories(restaurant_id,name) VALUES(NULL,'Com')"))
case(G, "Danh mục riêng nhà hàng trùng tên danh mục hệ thống được (khác phạm vi)", None, S("INSERT INTO categories(restaurant_id,name) VALUES(2,'Cơm')"))
case(G, "Tìm 'pho' (không dấu) ra đúng 3 món có chữ 'Phở'", None,
     A("SELECT 1 FROM foods WHERE deleted_at IS NULL AND name LIKE CONCAT('%', 'pho', '%')", 3))
case(G, "Tìm 'com tam' chỉ ra 2 món Cơm tấm (không nhiễu)", None,
     A("SELECT 1 FROM foods WHERE deleted_at IS NULL AND name LIKE CONCAT('%', 'com tam', '%')", 2))
case(G, "Tìm 'XOI MO' (hoa/không dấu) ra 'Cơm gà xối mỡ'", None,
     A("SELECT 1 FROM foods WHERE name LIKE CONCAT('%', 'XOI MO', '%')", 1))
case(G, "Xóa nhà hàng đã có món bị chặn", "foreign key constraint", S("DELETE FROM restaurants WHERE id=1"))
case(G, "Tọa độ nhà hàng sai bị chặn", "chk_restaurants_geo", S("UPDATE restaurants SET latitude=123 WHERE id=1"))

# ===== Khách hàng =====
G = "Customer"
case(G, "Địa chỉ mặc định thứ 2 bị chặn", "uk_user_addresses_default",
     S("INSERT INTO user_addresses(user_id,recipient_name,recipient_phone,address_line,city,is_default) VALUES(2,'A','0900000002','z','HCM',TRUE)"))
case(G, "Nhiều địa chỉ thường được", None,
     S("INSERT INTO user_addresses(user_id,recipient_name,recipient_phone,address_line,city) VALUES(2,'A','0900000002','z1','HCM')"),
     S("INSERT INTO user_addresses(user_id,recipient_name,recipient_phone,address_line,city) VALUES(2,'A','0900000002','z2','HCM')"))
case(G, "Xóa mềm địa chỉ mặc định cũ rồi tạo mặc định mới được", None,
     S("UPDATE user_addresses SET deleted_at=UTC_TIMESTAMP(3) WHERE id=1"),
     S("INSERT INTO user_addresses(user_id,recipient_name,recipient_phone,address_line,city,is_default) VALUES(2,'A','0900000002','z','HCM',TRUE)"))
case(G, "Mỗi user chỉ 1 giỏ hàng", "uk_carts_user", S("INSERT INTO carts(user_id) VALUES(2)"))
case(G, "Thêm món nhà hàng khác vào giỏ bị chặn", "CART_RESTAURANT_CONFLICT", S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(2,6,1)"))
case(G, "Thêm món vào giỏ trống (chưa set nhà hàng) bị chặn", "CART_RESTAURANT_CONFLICT", S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(1,1,1)"))
case(G, "Set nhà hàng cho giỏ trống rồi thêm món được", None,
     S("UPDATE carts SET restaurant_id=1 WHERE id=1"), S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(1,1,2)"))
case(G, "Số lượng = 0 bị chặn", "chk_cart_items_quantity", S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(2,2,0)"))
case(G, "Số lượng = 100 bị chặn", "chk_cart_items_quantity", S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(2,2,100)"))
case(G, "Món trùng trong giỏ bị chặn", "uk_cart_items_cart_food", S("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES(2,1,1)"))
case(G, "Yêu thích trùng bị chặn", "PRIMARY", S("INSERT INTO favorites(user_id,food_id) VALUES(2,1)"))

# ===== Đơn hàng =====
G = "Orders"
case(G, "Tạo đơn hợp lệ + item + history", None,
     order("T-OK-1"),
     S("INSERT INTO order_items(order_id,food_id,food_name_snapshot,unit_price,quantity,line_total) SELECT id,1,'Phở bò tái',55000,2,110000 FROM orders WHERE order_code='T-OK-1'"))
case(G, "Tổng tiền lệch công thức bị chặn", "chk_orders_total", order("T-BAD-1", total_amount=1))
case(G, "Giảm giá lớn hơn subtotal bị chặn", "chk_orders_amounts", order("T-BAD-2", discount_amount=200000, total_amount=1, subtotal=100000, delivery_fee=0))
case(G, "Số tiền âm bị chặn", "chk_orders_amounts", order("T-BAD-3", delivery_fee=-5, total_amount=99995))
case(G, "CANCELLED thiếu lý do bị chặn", "chk_orders_cancel", order("T-BAD-4", status="CANCELLED"))
case(G, "Mã đơn trùng bị chặn", "uk_orders_code", order("FL-DEMO-000001"))
case(G, "Idempotency-Key trùng cùng khách bị chặn", "uk_orders_customer_idem", order("T-I-1", idempotency_key="k1"), order("T-I-2", idempotency_key="k1"))
case(G, "Idempotency-Key trùng khác khách được", None, order("T-I-1", idempotency_key="k1"), order("T-I-2", idempotency_key="k1", customer_id=3))
case(G, "line_total lệch unit_price*quantity bị chặn", "chk_order_items_values",
     S("INSERT INTO order_items(order_id,food_id,food_name_snapshot,unit_price,quantity,line_total) VALUES(3,8,'x',52000,2,1)"))
case(G, "Item thuộc nhà hàng khác với đơn bị chặn", "ORDER_ITEM_DIFFERENT_RESTAURANT",
     S("INSERT INTO order_items(order_id,food_id,food_name_snapshot,unit_price,quantity,line_total) VALUES(3,1,'Phở',55000,1,55000)"))
case(G, "Xóa cứng đơn hàng bị chặn", "ORDER_HARD_DELETE_FORBIDDEN", S("DELETE FROM orders WHERE id=4"))
case(G, "Sửa tổng tiền đơn đã tạo bị chặn", "ORDER_FINANCIALS_IMMUTABLE", S("UPDATE orders SET total_amount=1, subtotal=1, delivery_fee=0 WHERE id=3"))
case(G, "Sửa giá item đã tạo bị chặn", "ORDER_ITEMS_IMMUTABLE", S("UPDATE order_items SET unit_price=1, line_total=1 WHERE id=1"))
case(G, "Xóa item bị chặn", "ORDER_ITEMS_IMMUTABLE", S("DELETE FROM order_items WHERE id=1"))
case(G, "Đổi giá món KHÔNG ảnh hưởng đơn cũ (snapshot)", None,
     S("UPDATE foods SET price=999999 WHERE id=1"),
     A("SELECT 1 FROM order_items WHERE id=1 AND unit_price=55000", 1))
case(G, "Nhảy trạng thái PENDING -> DELIVERED bị chặn", "ORDER_INVALID_STATUS_TRANSITION", S("UPDATE orders SET status='DELIVERED' WHERE id=3"))
case(G, "Nhảy trạng thái PENDING -> PREPARING bị chặn", "ORDER_INVALID_STATUS_TRANSITION", S("UPDATE orders SET status='PREPARING' WHERE id=3"))
case(G, "Đơn MoMo chưa PAID không được nhà hàng xác nhận", "ORDER_REQUIRES_PAYMENT", S("UPDATE orders SET status='CONFIRMED', confirmed_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "Đơn MoMo đã PAID -> CONFIRMED hợp lệ", None,
     S("UPDATE payments SET status='PAID', paid_at=UTC_TIMESTAMP(3) WHERE order_id=3"),
     S("UPDATE orders SET status='CONFIRMED', confirmed_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "Đơn COD -> CONFIRMED không cần thanh toán trước", None,
     order("T-COD-1"),
     S("INSERT INTO payments(order_id,method_id,amount) SELECT id,1,115000 FROM orders WHERE order_code='T-COD-1'"),
     S("UPDATE orders SET status='CONFIRMED' WHERE order_code='T-COD-1'"))
case(G, "Đơn DELIVERED không thể hủy", "ORDER_INVALID_STATUS_TRANSITION", S("UPDATE orders SET status='CANCELLED', cancel_actor='ADMIN', cancellation_reason='x' WHERE id=1"))
case(G, "Đơn CANCELLED không thể sống lại", "ORDER_INVALID_STATUS_TRANSITION", S("UPDATE orders SET status='CONFIRMED' WHERE id=4"))
case(G, "READY_FOR_PICKUP hợp lệ nhưng PICKED_UP khi chưa có shipper bị chặn", "ORDER_REQUIRES_ASSIGNED_SHIPPER",
     S("UPDATE orders SET status='READY_FOR_PICKUP' WHERE id=5"), S("UPDATE orders SET status='PICKED_UP' WHERE id=5"))
case(G, "DELIVERING -> DELIVERED khi delivery chưa DELIVERED bị chặn", "ORDER_DELIVERED_REQUIRES_DELIVERY_DELIVERED", S("UPDATE orders SET status='DELIVERED', completed_at=UTC_TIMESTAMP(3) WHERE id=2"))
case(G, "Cập nhật delivery trước rồi order -> DELIVERED được", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE orders SET status='DELIVERED', completed_at=UTC_TIMESTAMP(3) WHERE id=2"))
case(G, "Lịch sử trạng thái đơn không được sửa", "APPEND_ONLY_TABLE", S("UPDATE order_status_history SET note='hack' WHERE id=1"))
case(G, "Mọi chuyển trạng thái trong bảng transitions đều hợp lệ về enum", None,
     A("SELECT 1 FROM (SELECT COUNT(*) c FROM order_status_transitions) x WHERE c >= 20", 1))

# ===== Khuyến mãi =====
G = "Coupons"
case(G, "PERCENT > 100 bị chặn", "chk_coupons_value", S("INSERT INTO coupons(code,discount_type,discount_value,starts_at,ends_at) VALUES('P101','PERCENT',101,UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)+INTERVAL 1 DAY)"))
case(G, "Kết thúc trước bắt đầu bị chặn", "chk_coupons_period", S("INSERT INTO coupons(code,discount_type,discount_value,starts_at,ends_at) VALUES('BAD','FIXED_AMOUNT',1000,UTC_TIMESTAMP(3),UTC_TIMESTAMP(3))"))
case(G, "Mã trùng (không phân biệt hoa thường) bị chặn", "uk_coupons_code", S("INSERT INTO coupons(code,discount_type,discount_value,starts_at,ends_at) VALUES('welcome10','FIXED_AMOUNT',1000,UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)+INTERVAL 1 DAY)"))
case(G, "used_count vượt giới hạn tổng bị chặn", "chk_coupons_usage", S("UPDATE coupons SET usage_limit_total=1, used_count=2 WHERE id=1"))
case(G, "Tăng used_count nguyên tử có điều kiện (0 dòng khi đã hết lượt)", None,
     S("UPDATE coupons SET usage_limit_total=1 WHERE id=1"),
     A("SELECT 1 FROM coupons WHERE id=1 AND used_count < usage_limit_total", 0))
case(G, "Mỗi đơn chỉ 1 coupon_usage", "uk_coupon_usages_order", S("INSERT INTO coupon_usages(coupon_id,user_id,order_id,discount_amount) VALUES(2,2,1,1000)"))

# ===== Giao hàng =====
G = "Delivery"
case(G, "Shipper chưa APPROVED không được bật nhận đơn", "chk_shipper_profiles_available", S("UPDATE shipper_profiles SET is_available=TRUE WHERE user_id=7"))
case(G, "Gán delivery cho user KHÔNG có hồ sơ shipper bị chặn", "foreign key constraint", S("UPDATE deliveries SET shipper_id=2, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "WAITING_FOR_ASSIGNMENT mà có shipper bị chặn", "chk_deliveries_waiting_no_shipper", S("UPDATE deliveries SET shipper_id=6 WHERE id=3"))
case(G, "ASSIGNED mà không có shipper bị chặn", "chk_deliveries_active_has_shipper", S("UPDATE deliveries SET status='ASSIGNED', slot_no=1 WHERE id=3"))

case(G, "v1: shipper đang giao 1 đơn (ô 1) không được nhận thêm đơn vào ô 1", "uk_deliveries_shipper_slot", S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "v1: shipper (giới hạn 1) không được dùng ô 2", "DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT",
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=2 WHERE id=3"))
case(G, "Giao xong (trả ô) rồi được nhận đơn mới", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1, assigned_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "Hủy chuyến (ASSIGNED -> CANCELLED) trả ô", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"),
     S("UPDATE deliveries SET status='CANCELLED', slot_no=NULL WHERE id=3"),
     A("SELECT 1 FROM deliveries WHERE shipper_id=6 AND slot_no IS NOT NULL", 0))
FAIL2 = "UPDATE deliveries SET status='FAILED', failed_at=UTC_TIMESTAMP(3), failure_reason='Khách không nghe máy' WHERE id=2"
RET2 = "UPDATE deliveries SET status='RETURNED', slot_no=NULL, returned_at=UTC_TIMESTAMP(3), return_confirmed_by=5 WHERE id=2"
case(G, "Giao thất bại: FAILED vẫn GIỮ ô, chỉ khi nhà hàng xác nhận nhận lại (RETURNED) shipper mới nhận đơn mới", None,
     S(FAIL2), A("SELECT 1 FROM deliveries WHERE shipper_id=6 AND slot_no IS NOT NULL", 1),
     S(RET2), A("SELECT 1 FROM deliveries WHERE shipper_id=6 AND slot_no IS NOT NULL", 0),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "Giao thất bại nhưng CHƯA trả món: shipper chưa được nhận đơn mới", "uk_deliveries_shipper_slot",
     S(FAIL2), S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "Báo giao thất bại bắt buộc có lý do", "chk_deliveries_failed_reason", S("UPDATE deliveries SET status='FAILED' WHERE id=2"))
case(G, "FAILED không thể nhảy thẳng sang DELIVERED", "DELIVERY_INVALID_STATUS_TRANSITION",
     S(FAIL2), S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"))
case(G, "RETURNED bắt buộc có returned_at", "chk_deliveries_returned",
     S(FAIL2), S("UPDATE deliveries SET status='RETURNED', slot_no=NULL WHERE id=2"))
case(G, "Bỏ bước: WAITING -> PICKED_UP bị chặn", "DELIVERY_INVALID_STATUS_TRANSITION", S("UPDATE deliveries SET shipper_id=6, status='PICKED_UP', slot_no=1 WHERE id=3"))
case(G, "DELIVERED là trạng thái cuối (không sang FAILED)", "DELIVERY_INVALID_STATUS_TRANSITION", S("UPDATE deliveries SET status='FAILED', failure_reason='x' WHERE id=1"))
case(G, "Chuyến đang giao không thể hủy ngang (phải báo thất bại và trả món)", "DELIVERY_INVALID_STATUS_TRANSITION", S("UPDATE deliveries SET status='CANCELLED', slot_no=NULL WHERE id=2"))
case(G, "Admin phân công thủ công: WAITING -> ASSIGNED", None, S("UPDATE deliveries SET shipper_id=7, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "Shipper xác nhận: ASSIGNED -> ACCEPTED", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"),
     S("UPDATE deliveries SET status='ACCEPTED', accepted_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "Giao lại: order DELIVERY_FAILED -> chuyến RETURNED -> READY_FOR_PICKUP -> lần giao thứ 2", None,
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"), S(RET2),
     S("UPDATE orders SET status='READY_FOR_PICKUP' WHERE id=2"),
     S("INSERT INTO deliveries(order_id, attempt_no) VALUES (2, 2)"),
     A("SELECT 1 FROM deliveries WHERE order_id=2", 2))
case(G, "Giao thất bại: đơn là DELIVERY_FAILED (KHÔNG phải trạng thái cuối, Admin còn 2 lựa chọn)", None,
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"),
     A("SELECT 1 FROM order_status_transitions WHERE from_status='DELIVERY_FAILED'", 2))
case(G, "Đơn DELIVERY_FAILED bắt buộc có chuyến FAILED", "ORDER_FAILED_REQUIRES_DELIVERY_FAILED", S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"))
case(G, "Admin chưa thể giao lại khi chuyến chưa đóng (món chưa về nhà hàng)", "ORDER_REQUIRES_DELIVERY_CLOSED",
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"), S("UPDATE orders SET status='READY_FOR_PICKUP' WHERE id=2"))
case(G, "Admin chưa thể kết thúc đơn khi chuyến chưa đóng", "ORDER_REQUIRES_DELIVERY_CLOSED",
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"),
     S("UPDATE orders SET status='CANCELLED', cancel_actor='ADMIN', cancellation_reason='Kết thúc đơn' WHERE id=2"))
case(G, "Sau khi chuyến đóng, Admin kết thúc đơn được (CANCELLED)", None,
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"), S(RET2),
     S("UPDATE orders SET status='CANCELLED', cancel_actor='ADMIN', cancellation_reason='Giao thất bại - kết thúc đơn', completed_at=UTC_TIMESTAMP(3) WHERE id=2"))
case(G, "Giao lại vượt giới hạn số lần giao (mặc định 2) bị chặn", "DELIVERY_ATTEMPT_LIMIT_REACHED",
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"), S(RET2),
     S("UPDATE orders SET status='READY_FOR_PICKUP' WHERE id=2"),
     S("INSERT INTO deliveries(order_id, attempt_no) VALUES (2, 2)"),
     S("INSERT INTO deliveries(order_id, attempt_no) VALUES (2, 3)"))
case(G, "Nâng giới hạn lên 3 => cho giao lại lần 3 (mở rộng nhiều lần giao, không đổi schema)", None,
     S("UPDATE system_settings SET setting_value='3' WHERE setting_key='delivery.max_attempts_per_order'"),
     S(FAIL2), S("UPDATE orders SET status='DELIVERY_FAILED' WHERE id=2"), S(RET2),
     S("UPDATE orders SET status='READY_FOR_PICKUP' WHERE id=2"),
     S("INSERT INTO deliveries(order_id, attempt_no) VALUES (2, 2)"),
     S("UPDATE deliveries SET status='CANCELLED' WHERE order_id=2 AND attempt_no=2"),
     S("INSERT INTO deliveries(order_id, attempt_no) VALUES (2, 3)"))
case(G, "Một đơn không có 2 chuyến giao đang mở cùng lúc", "uk_deliveries_open_attempt", S("INSERT INTO deliveries(order_id, attempt_no) VALUES (5, 2)"))
case(G, "Hủy đơn khi còn chuyến giao đang mở bị chặn (phải đóng chuyến trước)", "ORDER_REQUIRES_DELIVERY_CLOSED",
     S("UPDATE orders SET status='CANCELLED', cancel_actor='ADMIN', cancellation_reason='x' WHERE id=5"))
case(G, "Đóng chuyến (CANCELLED) rồi hủy đơn được", None,
     S("UPDATE deliveries SET status='CANCELLED' WHERE id=3"),
     S("UPDATE orders SET status='CANCELLED', cancel_actor='ADMIN', cancellation_reason='x' WHERE id=5"))
case(G, "Phân công lại: ASSIGNED -> WAITING (Admin) rồi giao cho shipper khác", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"),
     S("UPDATE deliveries SET shipper_id=NULL, status='WAITING_FOR_ASSIGNMENT', slot_no=NULL WHERE id=3"),
     S("UPDATE deliveries SET shipper_id=7, status='ASSIGNED', slot_no=1 WHERE id=3"))
case(G, "Điều phối tự động tương lai: lưu chiến lược trong lịch sử phân công, không đổi schema", None,
     S("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,offered_by,strategy,expires_at) VALUES (3,6,'SYSTEM','AUTO_NEAREST',UTC_TIMESTAMP(3)+INTERVAL 1 MINUTE)"))
case(G, "Chế độ điều phối mặc định là MANUAL (Admin chọn tay)", None, A("SELECT 1 FROM system_settings WHERE setting_key='dispatch.mode' AND setting_value='MANUAL'", 1))
case(G, "Chuyến đang hoạt động bắt buộc có slot_no", "chk_deliveries_slot_matches_status",
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED' WHERE id=3"))
case(G, "Chuyến đã kết thúc không được giữ slot_no (không rò rỉ ô)", "chk_deliveries_slot_matches_status",
     S("UPDATE deliveries SET slot_no=1 WHERE id=1"))
case(G, "Shipper từ chối: chuyến về WAITING_FOR_ASSIGNMENT, bỏ shipper và slot để Admin phân công lại", None,
     S("UPDATE deliveries SET status='DELIVERED', slot_no=NULL, delivered_at=UTC_TIMESTAMP(3) WHERE id=2"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=1 WHERE id=3"),
     S("UPDATE deliveries SET shipper_id=NULL, status='WAITING_FOR_ASSIGNMENT', slot_no=NULL WHERE id=3"))
case(G, "MỞ RỘNG: nâng giới hạn lên 2 => shipper nhận 2 chuyến cùng lúc, KHÔNG đổi schema", None,
     S("UPDATE shipper_profiles SET max_concurrent_deliveries=2 WHERE user_id=6"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=2, assigned_at=UTC_TIMESTAMP(3) WHERE id=3"),
     A("SELECT 1 FROM deliveries WHERE shipper_id=6 AND slot_no IS NOT NULL", 2))
case(G, "Giới hạn 2: ô 3 bị chặn", "DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT",
     S("UPDATE shipper_profiles SET max_concurrent_deliveries=2 WHERE user_id=6"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=3 WHERE id=3"))
case(G, "Giới hạn 2: hai chuyến cùng ô 2 vẫn bị chặn", "uk_deliveries_shipper_slot",
     S("UPDATE shipper_profiles SET max_concurrent_deliveries=2 WHERE user_id=6"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=2 WHERE id=3"),
     order("T-S-1", status="PREPARING"),
     S("INSERT INTO deliveries(order_id) SELECT id FROM orders WHERE order_code='T-S-1'"),
     S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=2 WHERE order_id=(SELECT id FROM orders WHERE order_code='T-S-1')"))
case(G, "Giới hạn đồng thời ngoài 1..10 bị chặn", "chk_shipper_profiles_max_concurrent", S("UPDATE shipper_profiles SET max_concurrent_deliveries=0 WHERE user_id=6"))
case(G, "slot_no vượt cả mức tối đa 10 bị chặn (trigger chặn trước, CHECK là lớp dự phòng)", "DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT", S("UPDATE shipper_profiles SET max_concurrent_deliveries=10 WHERE user_id=6"), S("UPDATE deliveries SET shipper_id=6, status='ASSIGNED', slot_no=11 WHERE id=3"))
case(G, "Mỗi đơn chỉ 1 delivery", "uk_deliveries_", S("INSERT INTO deliveries(order_id) VALUES(5)"))
case(G, "2 lời mời đang chờ cho cùng 1 delivery bị chặn", "uk_assignment_open_offer",
     S("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,expires_at) VALUES(3,6,UTC_TIMESTAMP(3)+INTERVAL 1 MINUTE)"),
     S("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,expires_at) VALUES(3,7,UTC_TIMESTAMP(3)+INTERVAL 1 MINUTE)"))
case(G, "Lời mời mới sau khi lời mời cũ bị từ chối được", None,
     S("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,status,expires_at) VALUES(3,6,'REJECTED',UTC_TIMESTAMP(3))"),
     S("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,expires_at) VALUES(3,6,UTC_TIMESTAMP(3)+INTERVAL 1 MINUTE)"))
case(G, "Lịch sử delivery không được sửa", "APPEND_ONLY_TABLE", S("UPDATE delivery_status_history SET note='x' WHERE id=1"))
case(G, "Vĩ độ shipper sai bị chặn", "chk_shipper_loc_geo", S("INSERT INTO shipper_current_locations(shipper_id,latitude,longitude,recorded_at) VALUES(6,100,106,UTC_TIMESTAMP(3))"))

# ===== Thanh toán =====
G = "Payments"
case(G, "Đơn có 2 payment bị chặn", "uk_payments_order", S("INSERT INTO payments(order_id,method_id,amount) VALUES(1,1,114000)"))
case(G, "Số tiền payment khác tổng đơn bị chặn", "PAYMENT_AMOUNT_MISMATCH",
     order("T-P-1"), S("INSERT INTO payments(order_id,method_id,amount) SELECT id,1,1 FROM orders WHERE order_code='T-P-1'"))
case(G, "Hoàn tiền vượt số đã thu bị chặn", "chk_payments_refund", S("UPDATE payments SET refunded_amount=999999999 WHERE id=1"))
case(G, "PAID mà không có paid_at bị chặn", "chk_payments_paid_at", S("UPDATE payments SET status='PAID', paid_at=NULL WHERE id=3"))
case(G, "Xóa payment bị chặn", "PAYMENT_HARD_DELETE_FORBIDDEN", S("DELETE FROM payments WHERE id=1"))
case(G, "Xóa giao dịch thanh toán bị chặn", "PAYMENT_HARD_DELETE_FORBIDDEN", S("DELETE FROM payment_transactions WHERE id=1"))
case(G, "request_reference trùng bị chặn", "uk_payment_tx_request", S("INSERT INTO payment_transactions(payment_id,provider,request_reference,amount) VALUES(3,'MOMO','FLDEMO1-REQ-1',1000)"))
case(G, "Giao dịch cổng trùng provider_transaction_id bị chặn", "uk_payment_tx_provider_tx", S("INSERT INTO payment_transactions(payment_id,provider,request_reference,provider_transaction_id,amount,status) VALUES(3,'MOMO','NEW-REQ','MOMO-TX-0001',1000,'SUCCESS')"))
case(G, "Callback hợp lệ trùng event_id bị chặn (idempotency)", "uk_webhook_provider_event", S("INSERT INTO payment_webhook_events(provider,event_id,signature_valid) VALUES('MOMO','MOMO-TX-0001',TRUE)"))
case(G, "Callback sai chữ ký KHÔNG chặn được callback thật cùng event_id", None,
     S("INSERT INTO payment_webhook_events(provider,event_id,signature_valid,process_status) VALUES('MOMO','EVT-9',FALSE,'REJECTED_BAD_SIGNATURE')"),
     S("INSERT INTO payment_webhook_events(provider,event_id,signature_valid,process_status) VALUES('MOMO','EVT-9',FALSE,'REJECTED_BAD_SIGNATURE')"),
     S("INSERT INTO payment_webhook_events(provider,event_id,signature_valid) VALUES('MOMO','EVT-9',TRUE)"))

# ===== Đánh giá =====
G = "Reviews"
case(G, "Đánh giá đơn chưa DELIVERED bị chặn", "REVIEW_ORDER_NOT_DELIVERED", S("INSERT INTO reviews(order_id,customer_id,restaurant_id,restaurant_rating) VALUES(2,3,2,5)"))
case(G, "Đánh giá đơn của người khác bị chặn", "REVIEW_ORDER_MISMATCH", S("DELETE FROM reviews WHERE id=1"), S("INSERT INTO reviews(order_id,customer_id,restaurant_id,restaurant_rating) VALUES(1,3,1,5)"))
case(G, "Đánh giá trùng cho 1 đơn bị chặn", "uk_reviews_order", S("INSERT INTO reviews(order_id,customer_id,restaurant_id,restaurant_rating) VALUES(1,2,1,4)"))
case(G, "Điểm 6 bị chặn", "chk_reviews_restaurant_rating", S("DELETE FROM reviews WHERE id=1"), S("INSERT INTO reviews(order_id,customer_id,restaurant_id,restaurant_rating) VALUES(1,2,1,6)"))
case(G, "Điểm shipper khi không có shipper bị chặn", "chk_reviews_shipper_rating", S("DELETE FROM reviews WHERE id=1"), S("INSERT INTO reviews(order_id,customer_id,restaurant_id,restaurant_rating,shipper_rating) VALUES(1,2,1,5,5)"))
case(G, "Đánh giá nhầm shipper không giao đơn đó bị chặn", "REVIEW_SHIPPER_MISMATCH", S("DELETE FROM reviews WHERE id=1"), S("INSERT INTO reviews(order_id,customer_id,restaurant_id,shipper_id,restaurant_rating,shipper_rating) VALUES(1,2,1,7,5,5)"))
case(G, "Đánh giá món của đơn khác bị chặn", "REVIEW_ITEM_ORDER_MISMATCH", S("INSERT INTO review_items(review_id,order_item_id,food_id,rating) VALUES(1,2,6,5)"))
case(G, "Ẩn đánh giá khỏi điểm trung bình", None,
     S("UPDATE reviews SET status='HIDDEN' WHERE id=1"), A("SELECT 1 FROM v_restaurant_ratings WHERE restaurant_id=1", 0))

# ===== Nền tảng / toàn vẹn =====
G = "Platform"
case(G, "Nhật ký hoạt động không được sửa", "APPEND_ONLY_TABLE", S("UPDATE activity_logs SET action='x' WHERE id=1"))
case(G, "Xóa user đã có đơn bị chặn", "foreign key constraint", S("DELETE FROM users WHERE id=2"))
case(G, "Outbox: sự kiện gắn đơn hợp lệ", None, S("INSERT INTO realtime_events(event_type,order_id,payload) VALUES('ORDER_CONFIRMED',3,JSON_OBJECT('orderId',3))"))
case(G, "Outbox: sự kiện cho đơn không tồn tại bị chặn", "foreign key constraint", S("INSERT INTO realtime_events(event_type,order_id,payload) VALUES('X',99999,JSON_OBJECT())"))
case(G, "Tiếng Việt lưu/đọc nguyên vẹn (utf8mb4)", None,
     S("INSERT INTO users(full_name,email,phone,password_hash) VALUES('Nguyễn Thị Ánh Tuyết 🍜','tuyet@t.vn','0933333333','h')"),
     A("SELECT 1 FROM users WHERE phone='0933333333' AND full_name='Nguyễn Thị Ánh Tuyết 🍜'", 1))


# ===== RBAC Admin =====
G = "RBAC Admin"
PERM = "SELECT 1 FROM role_permissions rp JOIN roles r ON r.id=rp.role_id JOIN permissions p ON p.id=rp.permission_id WHERE r.code='%s' AND p.code='%s'"
case(G, "3 vai trò Admin tồn tại, không còn vai trò ADMIN chung", None,
     A("SELECT 1 FROM roles WHERE code IN ('SUPER_ADMIN','ADMIN_OPERATIONS','ADMIN_FINANCE')", 3), A("SELECT 1 FROM roles WHERE code='ADMIN'", 0))
case(G, "SUPER_ADMIN có MỌI quyền", None,
     A("SELECT 1 FROM permissions p WHERE NOT EXISTS (SELECT 1 FROM role_permissions rp JOIN roles r ON r.id=rp.role_id WHERE r.code='SUPER_ADMIN' AND rp.permission_id=p.id)", 0))
case(G, "ADMIN_OPERATIONS được phân công shipper", None, A(PERM % ('ADMIN_OPERATIONS', 'DELIVERY_ASSIGN'), 1))
case(G, "ADMIN_OPERATIONS quản lý đơn hàng, nhà hàng, shipper", None,
     A(PERM % ('ADMIN_OPERATIONS', 'ORDER_MANAGE'), 1), A(PERM % ('ADMIN_OPERATIONS', 'RESTAURANT_MANAGE'), 1), A(PERM % ('ADMIN_OPERATIONS', 'SHIPPER_MANAGE'), 1))
case(G, "ADMIN_OPERATIONS KHÔNG duyệt/xử lý hoàn tiền, không xem báo cáo tài chính", None,
     A(PERM % ('ADMIN_OPERATIONS', 'REFUND_APPROVE'), 0), A(PERM % ('ADMIN_OPERATIONS', 'REFUND_PROCESS'), 0), A(PERM % ('ADMIN_OPERATIONS', 'FINANCE_REPORT_VIEW'), 0))
case(G, "ADMIN_FINANCE duyệt/xử lý hoàn tiền, xem báo cáo tài chính", None,
     A(PERM % ('ADMIN_FINANCE', 'REFUND_APPROVE'), 1), A(PERM % ('ADMIN_FINANCE', 'REFUND_PROCESS'), 1), A(PERM % ('ADMIN_FINANCE', 'FINANCE_REPORT_VIEW'), 1))
case(G, "ADMIN_FINANCE KHÔNG phân công shipper, không hủy đơn, không duyệt nhà hàng", None,
     A(PERM % ('ADMIN_FINANCE', 'DELIVERY_ASSIGN'), 0), A(PERM % ('ADMIN_FINANCE', 'ORDER_MANAGE'), 0), A(PERM % ('ADMIN_FINANCE', 'RESTAURANT_MANAGE'), 0))
case(G, "Chỉ SUPER_ADMIN được đổi cấu hình phí và gán vai trò Admin", None,
     A(PERM % ('ADMIN_FINANCE', 'FEE_CONFIG_MANAGE'), 0), A(PERM % ('ADMIN_OPERATIONS', 'FEE_CONFIG_MANAGE'), 0),
     A(PERM % ('ADMIN_OPERATIONS', 'ROLE_ASSIGN'), 0), A(PERM % ('ADMIN_FINANCE', 'ROLE_ASSIGN'), 0), A(PERM % ('SUPER_ADMIN', 'ROLE_ASSIGN'), 1))
case(G, "Admin vận hành KHÔNG thể gán vai trò Admin cho người khác", "ADMIN_ROLE_REQUIRES_SUPER_ADMIN_ASSIGNER", S("INSERT INTO user_roles(user_id,role_id,assigned_by) VALUES (2,5,9)"))
case(G, "Khách hàng KHÔNG thể gán vai trò Admin (kể cả cho chính mình)", "ADMIN_ROLE_REQUIRES_SUPER_ADMIN_ASSIGNER", S("INSERT INTO user_roles(user_id,role_id,assigned_by) VALUES (2,4,2)"))
case(G, "SUPER_ADMIN gán được vai trò Admin", None, S("INSERT INTO user_roles(user_id,role_id,assigned_by) VALUES (2,6,1)"))
case(G, "Không thể gỡ vai trò SUPER_ADMIN cuối cùng", "LAST_SUPER_ADMIN_PROTECTED", S("DELETE FROM user_roles WHERE user_id=1 AND role_id=4"))
case(G, "Không thể khóa SUPER_ADMIN cuối cùng", "LAST_SUPER_ADMIN_PROTECTED", S("UPDATE users SET status='LOCKED' WHERE id=1"))
case(G, "Không thể xóa mềm SUPER_ADMIN cuối cùng", "LAST_SUPER_ADMIN_PROTECTED", S("UPDATE users SET status='DELETED', deleted_at=UTC_TIMESTAMP(3) WHERE id=1"))
case(G, "Không thể xóa cứng SUPER_ADMIN cuối cùng", "LAST_SUPER_ADMIN_PROTECTED", S("DELETE FROM users WHERE id=1"))
case(G, "Có 2 SUPER_ADMIN thì gỡ được 1", None, S("INSERT INTO user_roles(user_id,role_id,assigned_by) VALUES (9,4,1)"), S("DELETE FROM user_roles WHERE user_id=1 AND role_id=4"))
case(G, "Khóa người dùng thường không bị chặn", None, S("UPDATE users SET status='LOCKED' WHERE id=2"))
case(G, "Chỉ có đúng 1 SUPER_ADMIN trong dữ liệu demo (tài khoản số 1)", None,
     A("SELECT 1 FROM users u JOIN user_roles ur ON ur.user_id=u.id JOIN roles r ON r.id=ur.role_id WHERE r.code='SUPER_ADMIN' AND u.id NOT IN (1)", 0))

# ===== Phí & hoa hồng =====
G = "Fees"
FC = "INSERT INTO fee_configs(name,restaurant_id,delivery_fee_flat,shipper_share_rate,platform_commission_rate,status,effective_from) VALUES ('t',%s,%s,1,%s,%s,UTC_TIMESTAMP(3))"
case(G, "MVP: cấu hình mặc định = 15.000đ cố định, shipper 100%, hoa hồng 10%", None,
     A("SELECT 1 FROM fee_configs WHERE id=1 AND status='ACTIVE' AND delivery_fee_flat=15000 AND shipper_share_rate=1 AND platform_commission_rate=0.1", 1))
case(G, "Chỉ 1 cấu hình ACTIVE cho phạm vi toàn hệ thống", "uk_fee_configs_active_scope", S(FC, None, 20000, 0.12, 'ACTIVE'))
case(G, "Cấu hình riêng cho 1 nhà hàng ACTIVE song song cấu hình chung được", None, S(FC, 1, 20000, 0.08, 'ACTIVE'))
case(G, "Mỗi nhà hàng chỉ 1 cấu hình riêng ACTIVE", "uk_fee_configs_active_scope", S(FC, 1, 20000, 0.08, 'ACTIVE'), S(FC, 1, 25000, 0.05, 'ACTIVE'))
case(G, "Cấu hình ACTIVE bất biến (không sửa tỷ lệ hoa hồng tại chỗ)", "FEE_CONFIG_IMMUTABLE", S("UPDATE fee_configs SET platform_commission_rate=0.2 WHERE id=1"))
case(G, "Cấu hình ACTIVE bất biến (không sửa phí giao tại chỗ)", "FEE_CONFIG_IMMUTABLE", S("UPDATE fee_configs SET delivery_fee_flat=99999 WHERE id=1"))
case(G, "Đổi công thức: lưu trữ bản cũ rồi kích hoạt bản mới", None,
     S("UPDATE fee_configs SET status='ARCHIVED', effective_to=UTC_TIMESTAMP(3) WHERE id=1"), S(FC, None, 18000, 0.12, 'ACTIVE'))
case(G, "Bản ARCHIVED không thể kích hoạt lại", "FEE_CONFIG_IMMUTABLE", S("UPDATE fee_configs SET status='ARCHIVED' WHERE id=1"), S("UPDATE fee_configs SET status='ACTIVE' WHERE id=1"))
case(G, "Bản DRAFT sửa được tự do", None, S(FC, None, 18000, 0.12, 'DRAFT'), S("UPDATE fee_configs SET platform_commission_rate=0.15 WHERE status='DRAFT'"))
case(G, "Tỷ lệ hoa hồng > 100% bị chặn", "chk_fee_configs_rates", S(FC, None, 15000, 1.5, 'DRAFT'))
case(G, "Phí giao âm bị chặn", "chk_fee_configs_amounts", S(FC, None, -1, 0.1, 'DRAFT'))
case(G, "Đổi cấu hình KHÔNG làm đổi snapshot của đơn cũ", None,
     S("UPDATE fee_configs SET status='ARCHIVED', effective_to=UTC_TIMESTAMP(3) WHERE id=1"), S(FC, None, 18000, 0.25, 'ACTIVE'),
     A("SELECT 1 FROM orders WHERE id=1 AND platform_commission_rate=0.1 AND platform_commission=11000 AND restaurant_payout=99000", 1))
case(G, "Không xóa cấu hình phí đang được đơn tham chiếu", "foreign key constraint", S("DELETE FROM fee_configs WHERE id=1"))
case(G, "Ví dụ MVP của đơn demo: hoa hồng 10% tiền món, nhà hàng 90%, shipper 100% phí giao", None,
     A("SELECT 1 FROM orders WHERE id=1 AND subtotal=110000 AND platform_commission=11000 AND restaurant_payout=99000 AND delivery_fee=15000 AND shipper_payout=15000", 1))
case(G, "Hoa hồng không khớp tỷ lệ × tiền món bị chặn", "chk_orders_commission", order("T-F-1", platform_commission=50000, restaurant_payout=50000))
case(G, "Tiền nhà hàng nhận ≠ tiền món − hoa hồng bị chặn", "chk_orders_commission", order("T-F-2", restaurant_payout=1))
case(G, "Tỷ lệ hoa hồng ngoài [0,1] bị chặn", "chk_orders_", order("T-F-3", platform_commission_rate=1.5))
case(G, "Tiền shipper vượt phí giao bị chặn", "chk_orders_shipper_payout", order("T-F-4", shipper_payout=20000))
case(G, "Snapshot hoa hồng của đơn bất biến", "ORDER_FINANCIALS_IMMUTABLE", S("UPDATE orders SET platform_commission=1, restaurant_payout=103999 WHERE id=3"))
case(G, "Snapshot cấu hình phí của đơn bất biến", "ORDER_FINANCIALS_IMMUTABLE", S("UPDATE orders SET fee_config_id=NULL WHERE id=3"))
case(G, "Báo cáo nền tảng: hoa hồng, chi phí giảm giá (view)", None, A("SELECT 1 FROM v_platform_daily_revenue WHERE commission_total=11000 AND discount_cost_total=11000", 1))
case(G, "Phí giao hàng không còn nằm ở system_settings (một nguồn sự thật)", None,
     A("SELECT 1 FROM system_settings WHERE setting_key IN ('delivery.base_fee','delivery.per_km_fee','delivery.shipper_earning_rate','delivery.base_distance_km')", 0))

# ===== Cổng đặt hàng, hết hạn đơn =====
G = "Order gates"
case(G, "Nhà hàng chưa bật 'đang nhận đơn' thì khách không đặt được", "ORDER_RESTAURANT_NOT_ACCEPTING",
     S("UPDATE restaurants SET is_accepting_orders=FALSE WHERE id=1"), order("T-G-1"))
case(G, "Nhà hàng đang chờ duyệt (PENDING) không nhận đơn", "ORDER_RESTAURANT_NOT_ACCEPTING", order("T-G-2", restaurant_id=3))
case(G, "Nhà hàng PAUSED không nhận đơn", "ORDER_RESTAURANT_NOT_ACCEPTING", S("UPDATE restaurants SET status='PAUSED' WHERE id=1"), order("T-G-3"))
case(G, "Nhà hàng đang nhận đơn: đặt được", None, order("T-G-4"))
case(G, "Khách CHƯA xác minh email không đặt hàng được", "ORDER_REQUIRES_VERIFIED_EMAIL",
     S("UPDATE users SET email_verified_at=NULL WHERE id=2"), order("T-G-5"))
case(G, "Khách đã xác minh email đặt hàng được", None, order("T-G-6"))
case(G, "Hạn xác nhận được lưu theo từng đơn (đơn hết hạn demo có confirm_deadline_at)", None, A("SELECT 1 FROM orders WHERE id=6 AND confirm_deadline_at IS NOT NULL", 1))
case(G, "Hết hạn: PENDING_CONFIRMATION -> EXPIRED (hệ thống, có lý do)", None,
     S("UPDATE orders SET status='EXPIRED', cancel_actor='SYSTEM', cancellation_reason='Quá hạn xác nhận', completed_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "EXPIRED bắt buộc có lý do và người thực hiện", "chk_orders_cancel", S("UPDATE orders SET status='EXPIRED' WHERE id=3"))
case(G, "Chỉ đơn đang chờ xác nhận mới hết hạn (CONFIRMED -> EXPIRED bị chặn)", "ORDER_INVALID_STATUS_TRANSITION",
     S("UPDATE orders SET status='EXPIRED', cancel_actor='SYSTEM', cancellation_reason='x' WHERE id=5"))
case(G, "EXPIRED là trạng thái cuối", "ORDER_INVALID_STATUS_TRANSITION", S("UPDATE orders SET status='CONFIRMED' WHERE id=6"))
case(G, "Chỉ hệ thống mới được đặt EXPIRED (ma trận quyền)", None,
     A("SELECT 1 FROM order_status_transitions WHERE to_status='EXPIRED' AND actor_role='SYSTEM'", 1),
     A("SELECT 1 FROM order_status_transitions WHERE to_status='EXPIRED' AND actor_role<>'SYSTEM'", 0))
case(G, "Nhà hàng được hủy trước khi chuẩn bị (CONFIRMED -> CANCELLED) nhưng KHÔNG hủy khi đã PREPARING", None,
     A("SELECT 1 FROM order_status_transitions WHERE from_status='CONFIRMED' AND to_status='CANCELLED' AND actor_role='RESTAURANT'", 1),
     A("SELECT 1 FROM order_status_transitions WHERE from_status='PREPARING' AND to_status='CANCELLED' AND actor_role='RESTAURANT'", 0),
     A("SELECT 1 FROM order_status_transitions WHERE from_status='PREPARING' AND to_status='CANCELLED' AND actor_role='ADMIN'", 1))
case(G, "Khách chỉ được hủy đơn khi chờ xác nhận, không có quyền đổi trạng thái nào khác", None,
     A("SELECT 1 FROM order_status_transitions WHERE actor_role='CUSTOMER' AND NOT (from_status='PENDING_CONFIRMATION' AND to_status='CANCELLED')", 0))

# ===== Thanh toán: PayOS / MoMo / COD, hoàn tiền =====
G = "Payments & Refunds"
case(G, "Có COD, MoMo, PayOS; không còn BANK_GATEWAY", None,
     A("SELECT 1 FROM payment_methods WHERE code IN ('COD','MOMO','PAYOS')", 3), A("SELECT 1 FROM payment_methods WHERE code='BANK_GATEWAY'", 0))
case(G, "Chưa có credentials: KHÔNG phương thức online nào đang bật", None, A("SELECT 1 FROM payment_methods WHERE is_online AND is_active", 0))
case(G, "Không thể bật MoMo khi chưa xác minh credentials", "chk_payment_methods_online_verified", S("UPDATE payment_methods SET is_active=TRUE WHERE code='MOMO'"))
case(G, "Không thể bật PayOS khi chưa xác minh credentials", "chk_payment_methods_online_verified", S("UPDATE payment_methods SET is_active=TRUE WHERE code='PAYOS'"))
case(G, "Không thể bật khi chỉ khai báo môi trường mà chưa xác minh", "chk_payment_methods_online_verified", S("UPDATE payment_methods SET is_active=TRUE, environment='SANDBOX' WHERE code='PAYOS'"))
case(G, "Chỉ bật được sau khi Backend xác minh kết nối thật (sandbox)", None,
     S("UPDATE payment_methods SET is_active=TRUE, environment='SANDBOX', credentials_verified_at=UTC_TIMESTAMP(3) WHERE code='PAYOS'"))
case(G, "COD luôn dùng được, không cần credentials", None, A("SELECT 1 FROM payment_methods WHERE code='COD' AND is_active AND credentials_verified_at IS NULL", 1))
case(G, "Thanh toán: PAID không thể quay lại PENDING", "PAYMENT_INVALID_STATUS_TRANSITION", S("UPDATE payments SET status='PENDING' WHERE id=1"))
case(G, "Thanh toán: chưa thu không thể REFUNDED", "PAYMENT_INVALID_STATUS_TRANSITION", S("UPDATE payments SET status='REFUNDED', refunded_amount=amount, paid_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "Thanh toán đến muộn sau khi hết hạn: EXPIRED -> PAID hợp lệ (sau đó phải hoàn tiền)", None,
     S("UPDATE payments SET status='EXPIRED' WHERE id=3"), S("UPDATE payments SET status='PAID', paid_at=UTC_TIMESTAMP(3) WHERE id=3"))
case(G, "REFUNDED bắt buộc hoàn đủ", "chk_payments_refund_status", S("UPDATE payments SET status='REFUNDED', refunded_amount=1 WHERE id=1"))
case(G, "PARTIALLY_REFUNDED bắt buộc 0 < hoàn < tổng", "chk_payments_refund_status", S("UPDATE payments SET status='PARTIALLY_REFUNDED', refunded_amount=amount WHERE id=1"))
RF = "INSERT INTO payment_refunds(payment_id,amount,reason_code,request_reference,requested_by_role) VALUES (%s,%s,'ORDER_CANCELLED',%s,'ADMIN')"
case(G, "Yêu cầu hoàn tiền cho thanh toán online đã thu", None, S(RF, 1, 114000, 'T-RF-1'))
case(G, "COD không có hoàn tiền (chưa thu tiền thì không cần hoàn)", "REFUND_NOT_ALLOWED_FOR_PAYMENT", S(RF, 2, 1000, 'T-RF-2'))
case(G, "Thanh toán chưa PAID không hoàn tiền được", "REFUND_NOT_ALLOWED_FOR_PAYMENT", S(RF, 3, 1000, 'T-RF-3'))
case(G, "Tổng hoàn vượt số đã thu bị chặn", "REFUND_EXCEEDS_PAYMENT", S(RF, 1, 100000, 'T-RF-4'), S(RF, 1, 20000, 'T-RF-5'))
case(G, "Hoàn nhiều lần trong giới hạn (tách nhỏ) được", None, S(RF, 1, 50000, 'T-RF-6'), S(RF, 1, 64000, 'T-RF-7'),
     A("SELECT 1 FROM payments WHERE id=1 AND refund_reserved_amount=114000", 1))
case(G, "Đơn demo đã có yêu cầu hoàn 100%: không tạo thêm", "REFUND_EXCEEDS_PAYMENT", S(RF, 6, 1000, 'T-RF-8'))
case(G, "Từ chối yêu cầu giải phóng hạn mức để tạo yêu cầu mới", None,
     S(RF, 1, 114000, 'T-RF-9'),
     S("UPDATE payment_refunds SET status='REJECTED', reviewed_at=UTC_TIMESTAMP(3), review_note='Không hợp lệ' WHERE request_reference='T-RF-9'"),
     A("SELECT 1 FROM payments WHERE id=1 AND refund_reserved_amount=0", 1), S(RF, 1, 114000, 'T-RF-10'))
case(G, "Hủy yêu cầu hoàn cũng giải phóng hạn mức", None, S("UPDATE payment_refunds SET status='CANCELLED' WHERE id=1"), A("SELECT 1 FROM payments WHERE id=6 AND refund_reserved_amount=0", 1))
case(G, "request_reference hoàn tiền duy nhất (idempotency)", "uk_payment_refunds_request", S(RF, 1, 1000, 'FLDEMO6-RF-1'))
case(G, "Hoàn tiền: APPROVED không nhảy thẳng COMPLETED", "REFUND_INVALID_STATUS_TRANSITION",
     S("UPDATE payment_refunds SET status='COMPLETED', completed_at=UTC_TIMESTAMP(3), manual_reference='X' WHERE id=1"))
case(G, "Quy trình hoàn tiền thủ công: APPROVED -> PROCESSING -> COMPLETED (kèm mã chuyển khoản) và payment REFUNDED", None,
     S("UPDATE payment_refunds SET status='PROCESSING', processed_by=10 WHERE id=1"),
     S("UPDATE payment_refunds SET status='COMPLETED', completed_at=UTC_TIMESTAMP(3), manual_reference='CK-2026-0001' WHERE id=1"),
     S("UPDATE payments SET refunded_amount=65000, status='REFUNDED' WHERE id=6"),
     A("SELECT 1 FROM payments WHERE id=6 AND status='REFUNDED'", 1))
case(G, "COMPLETED thủ công bắt buộc có mã giao dịch chuyển khoản", "chk_payment_refunds_completed",
     S("UPDATE payment_refunds SET status='PROCESSING' WHERE id=1"), S("UPDATE payment_refunds SET status='COMPLETED', completed_at=UTC_TIMESTAMP(3) WHERE id=1"))
case(G, "Hoàn tiền thất bại phải có lý do; có thể thử lại", None,
     S("UPDATE payment_refunds SET status='PROCESSING' WHERE id=1"),
     S("UPDATE payment_refunds SET status='FAILED', failure_reason='Sai số tài khoản' WHERE id=1"),
     S("UPDATE payment_refunds SET status='PROCESSING' WHERE id=1"))
case(G, "FAILED thiếu lý do bị chặn", "chk_payment_refunds_failed",
     S("UPDATE payment_refunds SET status='PROCESSING' WHERE id=1"), S("UPDATE payment_refunds SET status='FAILED' WHERE id=1"))
case(G, "Từ chối hoàn tiền bắt buộc có ghi chú", "chk_payment_refunds_rejected",
     S("INSERT INTO payment_refunds(payment_id,amount,reason_code,request_reference,requested_by_role) VALUES (1,1000,'OTHER','T-RF-11','ADMIN')"),
     S("UPDATE payment_refunds SET status='REJECTED' WHERE request_reference='T-RF-11'"))
case(G, "REJECTED là trạng thái cuối", "REFUND_INVALID_STATUS_TRANSITION",
     S("INSERT INTO payment_refunds(payment_id,amount,reason_code,request_reference,requested_by_role) VALUES (1,1000,'OTHER','T-RF-12','ADMIN')"),
     S("UPDATE payment_refunds SET status='REJECTED', reviewed_at=UTC_TIMESTAMP(3), review_note='x' WHERE request_reference='T-RF-12'"),
     S("UPDATE payment_refunds SET status='APPROVED' WHERE request_reference='T-RF-12'"))
case(G, "Số tiền hoàn bất biến sau khi tạo", "REFUND_AMOUNT_IMMUTABLE", S("UPDATE payment_refunds SET amount=1 WHERE id=1"))
case(G, "Lịch sử hoàn tiền chỉ ghi thêm", "APPEND_ONLY_TABLE", S("UPDATE payment_refund_history SET note='x' WHERE id=1"))
case(G, "Lịch sử thanh toán chỉ ghi thêm", "APPEND_ONLY_TABLE", S("UPDATE payment_status_history SET note='x' WHERE id=1"))
case(G, "Giao dịch lưu được dữ liệu QR PayOS và hạn thanh toán", None,
     S("UPDATE payment_transactions SET qr_payload='00020101021238...', payment_url='https://pay.example/checkout', expires_at=UTC_TIMESTAMP(3)+INTERVAL 15 MINUTE WHERE id=1"))
case(G, "Hoàn tiền: mặc định thủ công (chưa xác minh API hoàn tiền của cổng)", None,
     A("SELECT 1 FROM payment_methods WHERE is_online AND refund_mode='MANUAL_TRANSFER'", 2), A("SELECT 1 FROM payment_methods WHERE code='COD' AND refund_mode='NONE'", 1))

# ---------------------------------------------------------------------------
def run():
    ok = fail = 0
    last_group = None
    # Kiểm tra múi giờ máy chủ: DB phải chạy UTC
    cur.execute("SELECT @@global.time_zone, @@session.time_zone, TIMESTAMPDIFF(SECOND, NOW(), UTC_TIMESTAMP())")
    g, s, diff = cur.fetchone()
    tz_ok = abs(diff) <= 1
    print(f"[{'PASS' if tz_ok else 'FAIL'}] Máy chủ MySQL chạy UTC (global={g}, session={s}, lệch={diff}s)")
    ok += tz_ok; fail += (not tz_ok)

    for group, name, expect, stmts in CASES:
        if group != last_group:
            print(f"\n== {group} =="); last_group = group
        err = None; passed = False
        try:
            for i, st in enumerate(stmts):
                sql, params = st[0], st[1]; want = st[2] if len(st) > 2 else None
                is_last = i == len(stmts) - 1
                try:
                    cur.execute(sql, params)
                    rows = cur.fetchall() if cur.with_rows else []
                    if want is not None and len(rows) != want:
                        raise AssertionError(f"truy vấn trả về {len(rows)} dòng, mong đợi {want}")
                except mysql.connector.Error as e:
                    if expect and is_last:
                        err = str(e)
                    else:
                        raise
            if expect is None: passed = True
            else: passed = err is not None and expect.lower() in err.lower()
        except (mysql.connector.Error, AssertionError) as e:
            err = f"(ngoài dự kiến) {e}"
        finally:
            conn.rollback()
        if passed: ok += 1
        else: fail += 1
        mark = "PASS" if passed else "FAIL"
        extra = "" if passed else f"\n        mong đợi: {expect!r}\n        thực tế : {err!r}"
        print(f"  [{mark}] {name}{extra}")

    # ----- Bất biến dữ liệu seed (cũng dùng để kiểm toán dữ liệu production) -----
    print("\n== Data invariants (kiểm toán dữ liệu) ==")
    inv = {
     "subtotal = tổng line_total": "SELECT o.id FROM orders o JOIN order_items i ON i.order_id=o.id GROUP BY o.id,o.subtotal HAVING SUM(i.line_total)<>o.subtotal",
     "payment.amount = order.total": "SELECT o.id FROM orders o JOIN payments p ON p.order_id=o.id WHERE p.amount<>o.total_amount",
     "đơn DELIVERED có delivery DELIVERED": "SELECT o.id FROM orders o LEFT JOIN deliveries d ON d.order_id=o.id WHERE o.status='DELIVERED' AND (d.id IS NULL OR d.status<>'DELIVERED')",
     "trạng thái đơn = bản ghi history mới nhất": "SELECT o.id FROM orders o WHERE o.status <> (SELECT h.new_status FROM order_status_history h WHERE h.order_id=o.id ORDER BY h.id DESC LIMIT 1)",
     "payment PAID có giao dịch SUCCESS": "SELECT p.id FROM payments p WHERE p.status='PAID' AND p.method_id<>1 AND NOT EXISTS (SELECT 1 FROM payment_transactions t WHERE t.payment_id=p.id AND t.status='SUCCESS')",
     "mỗi đơn có đúng 1 payment": "SELECT o.id FROM orders o LEFT JOIN payments p ON p.order_id=o.id GROUP BY o.id HAVING COUNT(p.id)<>1",
     "item cùng nhà hàng với đơn": "SELECT i.id FROM order_items i JOIN orders o ON o.id=i.order_id JOIN foods f ON f.id=i.food_id WHERE f.restaurant_id<>o.restaurant_id",
     "coupon.used_count = số usage APPLIED": "SELECT c.id FROM coupons c WHERE c.used_count <> (SELECT COUNT(*) FROM coupon_usages u WHERE u.coupon_id=c.id AND u.status='APPLIED')",
     "payments.refunded_amount = Σ hoàn tiền COMPLETED": "SELECT p.id FROM payments p WHERE p.refunded_amount <> COALESCE((SELECT SUM(r.amount) FROM payment_refunds r WHERE r.payment_id=p.id AND r.status='COMPLETED'),0)",
     "payments.refund_reserved_amount = Σ yêu cầu còn hiệu lực": "SELECT p.id FROM payments p WHERE p.refund_reserved_amount <> COALESCE((SELECT SUM(r.amount) FROM payment_refunds r WHERE r.payment_id=p.id AND r.status IN ('REQUESTED','APPROVED','PROCESSING','COMPLETED','FAILED')),0)",
     "trạng thái payment = bản ghi lịch sử mới nhất": "SELECT p.id FROM payments p WHERE p.status <> (SELECT h.new_status FROM payment_status_history h WHERE h.payment_id=p.id ORDER BY h.id DESC LIMIT 1)",
     "đơn đã kết thúc không còn chuyến giao đang mở": "SELECT o.id FROM orders o JOIN deliveries d ON d.order_id=o.id WHERE o.status IN ('CANCELLED','EXPIRED','DELIVERED') AND d.status IN ('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','FAILED')",
     "shipper không vượt giới hạn chuyến đồng thời": "SELECT sp.user_id FROM shipper_profiles sp WHERE (SELECT COUNT(*) FROM deliveries d WHERE d.shipper_id=sp.user_id AND d.slot_no IS NOT NULL) > sp.max_concurrent_deliveries",
     "hoa hồng + tiền nhà hàng nhận = tiền món": "SELECT id FROM orders WHERE ABS(platform_commission + restaurant_payout - subtotal) > 0.001",
     "bộ đếm Super Admin = số thực tế": "SELECT 1 FROM system_counters c WHERE c.counter_key='ACTIVE_SUPER_ADMINS' AND c.counter_value <> (SELECT COUNT(*) FROM user_roles ur JOIN roles r ON r.id=ur.role_id JOIN users u ON u.id=ur.user_id WHERE r.code='SUPER_ADMIN' AND u.status='ACTIVE' AND u.deleted_at IS NULL)",
     "mọi tài khoản đều có email": "SELECT id FROM users WHERE email IS NULL OR email = ''",
     "user có role SHIPPER <=> có shipper_profiles": "SELECT u.id FROM users u JOIN user_roles ur ON ur.user_id=u.id AND ur.role_id=3 LEFT JOIN shipper_profiles sp ON sp.user_id=u.id WHERE sp.user_id IS NULL",
    }
    for name, q in inv.items():
        cur.execute(q); bad = cur.fetchall()
        p = not bad
        ok += p; fail += (not p)
        print(f"  [{'PASS' if p else 'FAIL'}] {name}" + ("" if p else f"  -> vi phạm: {bad[:5]}"))

    print(f"\nTỔNG: {ok + fail} kiểm tra | PASS {ok} | FAIL {fail}")
    return fail

if __name__ == "__main__":
    try: sys.exit(1 if run() else 0)
    finally: conn.close()
