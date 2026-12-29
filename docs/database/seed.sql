-- ============================================================
-- FEALEN DELIVERY - seed (TỰ SINH từ seeds/ bởi scripts/build_schema.sh - KHÔNG sửa tay)
-- Phần 1: dữ liệu tham chiếu (production-safe). Phần 2: dữ liệu demo (CHỈ dev/test).
-- ============================================================
SET NAMES utf8mb4; SET time_zone = '+00:00'; USE fealen_delivery;

-- >>>>>>>> 001_reference.sql
-- ============================================================
-- SEED 001 - Dữ liệu tham chiếu BẮT BUỘC (an toàn cho production, chạy lại được/idempotent)
-- migrate.sh tự chạy lại file này sau khi áp migration mới.
-- KHÔNG chứa tài khoản nào. SUPER_ADMIN đầu tiên tạo bằng CLI/seed bảo mật riêng (xem docs), không nằm trong repo.
-- ============================================================

INSERT INTO roles (id, code, name) VALUES
(1,'CUSTOMER','Khách hàng'),
(2,'RESTAURANT','Nhà hàng'),
(3,'SHIPPER','Shipper'),
(4,'SUPER_ADMIN','Siêu quản trị viên'),
(5,'ADMIN_OPERATIONS','Quản trị vận hành'),
(6,'ADMIN_FINANCE','Quản trị tài chính')
ON DUPLICATE KEY UPDATE name = VALUES(name);

-- ---------- Quyền của nhóm Admin (RBAC) ----------
INSERT INTO permissions (code, module, description) VALUES
('DASHBOARD_VIEW','dashboard','Xem dashboard tổng quan'),
('USER_VIEW','users','Xem danh sách/chi tiết tài khoản và khách hàng'),
('USER_MANAGE','users','Khóa/mở khóa tài khoản khách hàng'),
('ROLE_ASSIGN','rbac','Gán/thu hồi vai trò Admin cho tài khoản'),
('ADMIN_ACCOUNT_MANAGE','rbac','Tạo/khóa tài khoản Admin'),
('RESTAURANT_VIEW','restaurants','Xem nhà hàng và hồ sơ'),
('RESTAURANT_MANAGE','restaurants','Duyệt/từ chối/đình chỉ nhà hàng'),
('SHIPPER_VIEW','shippers','Xem shipper và hồ sơ'),
('SHIPPER_MANAGE','shippers','Duyệt/từ chối/đình chỉ shipper, đặt giới hạn số chuyến đồng thời'),
('CATALOG_MANAGE','catalog','Quản lý danh mục hệ thống, kiểm duyệt món ăn'),
('ORDER_VIEW','orders','Xem đơn hàng và lịch sử'),
('ORDER_MANAGE','orders','Hủy đơn theo ma trận, xử lý đơn giao thất bại (giao lại/kết thúc)'),
('DELIVERY_VIEW','deliveries','Xem giao hàng, lịch sử phân công'),
('DELIVERY_ASSIGN','deliveries','Phân công/phân công lại shipper, xác nhận đóng chuyến'),
('COUPON_MANAGE','promotions','Quản lý khuyến mãi'),
('REVIEW_MODERATE','reviews','Ẩn/hiện đánh giá'),
('PAYMENT_VIEW','payments','Xem thanh toán và giao dịch'),
('REFUND_VIEW','payments','Xem yêu cầu hoàn tiền'),
('REFUND_REQUEST','payments','Tạo yêu cầu hoàn tiền'),
('REFUND_APPROVE','payments','Duyệt/từ chối yêu cầu hoàn tiền'),
('REFUND_PROCESS','payments','Xử lý hoàn tiền (gọi cổng hoặc ghi chuyển khoản thủ công)'),
('FINANCE_REPORT_VIEW','finance','Xem báo cáo tài chính, doanh thu, hoa hồng'),
('FEE_CONFIG_VIEW','finance','Xem cấu hình phí và hoa hồng'),
('FEE_CONFIG_MANAGE','finance','Tạo/kích hoạt phiên bản cấu hình phí và hoa hồng'),
('PAYMENT_METHOD_MANAGE','payments','Bật/tắt phương thức thanh toán, cấu hình môi trường cổng'),
('SETTINGS_MANAGE','system','Chỉnh tham số hệ thống (system_settings)'),
('AUDIT_VIEW','system','Xem nhật ký hoạt động')
ON DUPLICATE KEY UPDATE module = VALUES(module), description = VALUES(description);

-- SUPER_ADMIN: toàn quyền
INSERT IGNORE INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM roles r JOIN permissions p WHERE r.code = 'SUPER_ADMIN';
-- ADMIN_OPERATIONS: đơn hàng, nhà hàng, shipper, giao hàng (+ vận hành liên quan)
INSERT IGNORE INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM roles r JOIN permissions p
 WHERE r.code = 'ADMIN_OPERATIONS' AND p.code IN ('DASHBOARD_VIEW','USER_VIEW','USER_MANAGE','RESTAURANT_VIEW','RESTAURANT_MANAGE',
   'SHIPPER_VIEW','SHIPPER_MANAGE','CATALOG_MANAGE','ORDER_VIEW','ORDER_MANAGE','DELIVERY_VIEW','DELIVERY_ASSIGN',
   'COUPON_MANAGE','REVIEW_MODERATE','REFUND_REQUEST');
-- ADMIN_FINANCE: thanh toán, hoàn tiền, báo cáo tài chính
INSERT IGNORE INTO role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM roles r JOIN permissions p
 WHERE r.code = 'ADMIN_FINANCE' AND p.code IN ('DASHBOARD_VIEW','ORDER_VIEW','PAYMENT_VIEW','REFUND_VIEW','REFUND_REQUEST',
   'REFUND_APPROVE','REFUND_PROCESS','FINANCE_REPORT_VIEW','FEE_CONFIG_VIEW');

-- ---------- Phương thức thanh toán ----------
-- MoMo và PayOS TẮT cho tới khi có credentials và Backend xác minh kết nối thật (DB chặn bật khi chưa verified).
INSERT INTO payment_methods (id, code, name, provider, is_online, refund_mode, is_active, sort_order) VALUES
(1,'COD','Thanh toán khi nhận hàng (COD)', NULL, FALSE, 'NONE', TRUE, 1),
(2,'MOMO','Ví MoMo','MOMO', TRUE, 'MANUAL_TRANSFER', FALSE, 2),
(3,'PAYOS','Chuyển khoản ngân hàng qua QR (PayOS)','PAYOS', TRUE, 'MANUAL_TRANSFER', FALSE, 3)
ON DUPLICATE KEY UPDATE name = VALUES(name), provider = VALUES(provider);

-- ---------- Máy trạng thái ĐƠN HÀNG ----------
INSERT IGNORE INTO order_status_transitions (from_status, to_status, actor_role) VALUES
('PENDING_CONFIRMATION','CONFIRMED','RESTAURANT'),
('PENDING_CONFIRMATION','CONFIRMED','ADMIN'),
('PENDING_CONFIRMATION','CANCELLED','CUSTOMER'),
('PENDING_CONFIRMATION','CANCELLED','RESTAURANT'),
('PENDING_CONFIRMATION','CANCELLED','ADMIN'),
('PENDING_CONFIRMATION','EXPIRED','SYSTEM'),
('CONFIRMED','PREPARING','RESTAURANT'),
('CONFIRMED','PREPARING','ADMIN'),
('CONFIRMED','CANCELLED','RESTAURANT'),
('CONFIRMED','CANCELLED','ADMIN'),
('PREPARING','READY_FOR_PICKUP','RESTAURANT'),
('PREPARING','READY_FOR_PICKUP','ADMIN'),
('PREPARING','CANCELLED','ADMIN'),
('READY_FOR_PICKUP','PICKED_UP','SHIPPER'),
('READY_FOR_PICKUP','CANCELLED','ADMIN'),
('PICKED_UP','DELIVERING','SHIPPER'),
('PICKED_UP','DELIVERY_FAILED','SHIPPER'),
('PICKED_UP','DELIVERY_FAILED','ADMIN'),
('DELIVERING','DELIVERED','SHIPPER'),
('DELIVERING','DELIVERY_FAILED','SHIPPER'),
('DELIVERING','DELIVERY_FAILED','ADMIN'),
('DELIVERY_FAILED','READY_FOR_PICKUP','ADMIN'),
('DELIVERY_FAILED','CANCELLED','ADMIN');

-- ---------- Máy trạng thái GIAO HÀNG (mỗi lần giao) ----------
INSERT IGNORE INTO delivery_status_transitions (from_status, to_status, actor_role) VALUES
('WAITING_FOR_ASSIGNMENT','ASSIGNED','ADMIN'),
('WAITING_FOR_ASSIGNMENT','ASSIGNED','SYSTEM'),
('WAITING_FOR_ASSIGNMENT','CANCELLED','ADMIN'),
('WAITING_FOR_ASSIGNMENT','CANCELLED','SYSTEM'),
('ASSIGNED','ACCEPTED','SHIPPER'),
('ASSIGNED','WAITING_FOR_ASSIGNMENT','SHIPPER'),
('ASSIGNED','WAITING_FOR_ASSIGNMENT','ADMIN'),
('ASSIGNED','WAITING_FOR_ASSIGNMENT','SYSTEM'),
('ASSIGNED','CANCELLED','ADMIN'),
('ASSIGNED','CANCELLED','SYSTEM'),
('ACCEPTED','PICKED_UP','SHIPPER'),
('ACCEPTED','WAITING_FOR_ASSIGNMENT','ADMIN'),
('ACCEPTED','CANCELLED','ADMIN'),
('ACCEPTED','CANCELLED','SYSTEM'),
('PICKED_UP','DELIVERING','SHIPPER'),
('PICKED_UP','FAILED','SHIPPER'),
('PICKED_UP','FAILED','ADMIN'),
('DELIVERING','DELIVERED','SHIPPER'),
('DELIVERING','FAILED','SHIPPER'),
('DELIVERING','FAILED','ADMIN'),
('FAILED','RETURNED','RESTAURANT'),
('FAILED','RETURNED','ADMIN');

-- ---------- Máy trạng thái THANH TOÁN ----------
INSERT IGNORE INTO payment_status_transitions (from_status, to_status, actor_role) VALUES
('PENDING','PROCESSING','CUSTOMER'),
('PENDING','PROCESSING','SYSTEM'),
('PENDING','PAID','SHIPPER'),
('PENDING','PAID','ADMIN'),
('PENDING','EXPIRED','SYSTEM'),
('PENDING','CANCELLED','SYSTEM'),
('PENDING','CANCELLED','ADMIN'),
('PROCESSING','PAID','SYSTEM'),
('PROCESSING','FAILED','SYSTEM'),
('PROCESSING','EXPIRED','SYSTEM'),
('PROCESSING','CANCELLED','SYSTEM'),
('PROCESSING','CANCELLED','ADMIN'),
('FAILED','PROCESSING','CUSTOMER'),
('FAILED','PROCESSING','SYSTEM'),
('FAILED','EXPIRED','SYSTEM'),
('FAILED','CANCELLED','SYSTEM'),
('FAILED','CANCELLED','ADMIN'),
('EXPIRED','PAID','SYSTEM'),
('CANCELLED','PAID','SYSTEM'),
('PAID','PARTIALLY_REFUNDED','SYSTEM'),
('PAID','PARTIALLY_REFUNDED','ADMIN'),
('PAID','REFUNDED','SYSTEM'),
('PAID','REFUNDED','ADMIN'),
('PARTIALLY_REFUNDED','REFUNDED','SYSTEM'),
('PARTIALLY_REFUNDED','REFUNDED','ADMIN');

-- ---------- Máy trạng thái HOÀN TIỀN ----------
INSERT IGNORE INTO refund_status_transitions (from_status, to_status, actor_role) VALUES
('REQUESTED','APPROVED','ADMIN'),
('REQUESTED','APPROVED','SYSTEM'),
('REQUESTED','REJECTED','ADMIN'),
('REQUESTED','CANCELLED','ADMIN'),
('REQUESTED','CANCELLED','SYSTEM'),
('APPROVED','PROCESSING','ADMIN'),
('APPROVED','PROCESSING','SYSTEM'),
('APPROVED','CANCELLED','ADMIN'),
('PROCESSING','COMPLETED','ADMIN'),
('PROCESSING','COMPLETED','SYSTEM'),
('PROCESSING','FAILED','ADMIN'),
('PROCESSING','FAILED','SYSTEM'),
('FAILED','PROCESSING','ADMIN'),
('FAILED','PROCESSING','SYSTEM'),
('FAILED','CANCELLED','ADMIN');

-- ---------- Tham số nghiệp vụ (giá trị MẶC ĐỊNH ĐỀ XUẤT; seed không ghi đè giá trị Admin đã chỉnh) ----------
INSERT INTO system_settings (setting_key, setting_value, value_type, description) VALUES
('delivery.max_distance_km','15','DECIMAL','Khoảng cách tối đa nhà hàng - khách; vượt thì không cho đặt'),
('delivery.max_attempts_per_order','2','INT','Số lần giao tối đa cho 1 đơn (1 lần đầu + giao lại). DB hỗ trợ tới 10 lần'),
('dispatch.mode','MANUAL','STRING','Chế độ phân công shipper: MANUAL (Admin chọn tay, v1). Mở rộng: AUTO_NEAREST... (chưa hiện thực)'),
('order.restaurant_confirm_timeout_minutes','5','INT','Nhà hàng có tối đa số phút này để xác nhận đơn; quá hạn đơn chuyển EXPIRED và hoàn tiền nếu đã thanh toán online'),
('assignment.offer_timeout_seconds','60','INT','Thời gian shipper xác nhận sau khi Admin phân công; quá hạn chuyến quay về chờ phân công để Admin phân công lại'),
('assignment.max_attempts','5','INT','Sau số lần phân công không thành công này, hệ thống cảnh báo Admin ưu tiên xử lý'),
('payment.online_expiry_minutes','15','INT','Hạn thanh toán online; quá hạn payment EXPIRED, đơn hết hạn'),
('refund.auto_approve_system','true','BOOL','Yêu cầu hoàn tiền do hệ thống tạo (hết hạn/hủy đơn đã thanh toán online) tự động được duyệt; ADMIN_FINANCE vẫn theo dõi và xử lý'),
('map.distance_method','HAVERSINE','STRING','Cách ước lượng khoảng cách: HAVERSINE (đường chim bay). Mở rộng: OSRM (tuyến thực tế)'),
('review.window_days','7','INT','Số ngày sau khi giao thành công vẫn được đánh giá'),
('otp.length','6','INT','Số chữ số của mã OTP gửi qua email'),
('otp.ttl_minutes','5','INT','Thời hạn hiệu lực của OTP (phút)'),
('otp.max_attempts','5','INT','Số lần nhập sai tối đa; vượt thì OTP bị khóa, phải xin mã mới'),
('otp.resend_cooldown_seconds','60','INT','Khoảng chờ tối thiểu giữa 2 lần gửi OTP cho cùng tài khoản/mục đích'),
('otp.max_sends_per_hour','5','INT','Số OTP tối đa gửi cho 1 tài khoản/mục đích trong 1 giờ'),
('media.max_image_bytes','5242880','INT','Dung lượng ảnh tối đa (5 MiB)'),
('media.max_document_bytes','10485760','INT','Dung lượng hồ sơ tối đa (10 MiB)'),
('media.allowed_image_mime','image/jpeg,image/png,image/webp','STRING','Định dạng ảnh được phép'),
('media.allowed_document_mime','application/pdf,image/jpeg,image/png','STRING','Định dạng hồ sơ được phép'),
('media.private_url_ttl_seconds','300','INT','Hiệu lực của URL ký để xem file riêng tư (giây)'),
('media.upload_signature_ttl_seconds','300','INT','Hiệu lực của chữ ký tải lên trực tiếp lên Cloudinary do Backend cấp (giây)')
ON DUPLICATE KEY UPDATE description = VALUES(description);

-- ---------- Cấu hình phí / hoa hồng MVP (giả định ban đầu để kiểm thử, KHÔNG phải giá cố định) ----------
INSERT INTO fee_configs (id, name, formula_code, delivery_fee_flat, delivery_fee_per_km, free_distance_km,
                         shipper_share_rate, platform_commission_rate, status, effective_from, note) VALUES
(1,'MVP mặc định (giả định kiểm thử)','FLAT_FEE_PERCENT_COMMISSION',15000,0,0,1.0000,0.1000,'ACTIVE','2026-01-01 00:00:00.000',
 'Phí giao 15.000đ cố định; shipper nhận 100% phí giao; nền tảng thu 10% hoa hồng trên tiền món; nhà hàng nhận 90%. Đổi bằng cách tạo phiên bản mới.')
ON DUPLICATE KEY UPDATE name = VALUES(name), note = VALUES(note);

INSERT INTO categories (id, restaurant_id, name, description, sort_order, is_active) VALUES
(1, NULL,'Cơm','Cơm tấm, cơm gà, cơm phần', 1, TRUE),
(2, NULL,'Phở & Bún','Phở, bún, miến, hủ tiếu', 2, TRUE),
(3, NULL,'Bánh mì','Bánh mì các loại', 3, TRUE),
(4, NULL,'Đồ ăn nhanh','Gà rán, burger, khoai tây', 4, TRUE),
(5, NULL,'Pizza & Mì Ý','Pizza, spaghetti', 5, TRUE),
(6, NULL,'Trà sữa & Đồ uống','Trà sữa, cà phê, nước ép', 6, TRUE),
(7, NULL,'Tráng miệng','Chè, bánh ngọt, kem', 7, TRUE),
(8, NULL,'Món chay','Món ăn chay', 8, TRUE)
ON DUPLICATE KEY UPDATE description = VALUES(description);

-- >>>>>>>> 002_demo.sql
-- ============================================================
-- SEED 002 - DỮ LIỆU DEMO (CHỈ DÙNG DEV/TEST - KHÔNG CHẠY TRÊN PRODUCTION)
-- Mật khẩu mọi tài khoản demo: Fealen@123  (đã băm bcrypt cost 12)
-- Yêu cầu đã chạy 001_reference.sql. Chạy lại cần DB sạch (dùng scripts/reset_db.sh).
-- ============================================================

-- ---------- Người dùng ----------
INSERT INTO users (id, full_name, email, phone, password_hash, status, email_verified_at, phone_verified_at) VALUES
(1,'Quản Trị Viên','admin@fealen.local','0900000001','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(2,'Nguyễn Văn An','an@fealen.local','0900000002','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(3,'Trần Thị Bình','binh@fealen.local','0900000003','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(4,'Lê Hoàng Phở (chủ Phở Hà Nội)','pho@fealen.local','0900000004','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(5,'Phạm Cơm Tấm (chủ Cơm Tấm Sài Gòn)','comtam@fealen.local','0900000005','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(6,'Đỗ Văn Cường (shipper)','cuong@fealen.local','0900000006','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(7,'Hoàng Minh Dũng (shipper chờ duyệt)','dung@fealen.local','0900000007','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3)),
(8,'Võ Thị Huế (chủ quán chờ duyệt)','hue@fealen.local','0900000008','$2a$12$8EEGw9YcRJNaUF4UcnaSbOjWuOl1HCbwtMduv4286inYNeoBr0nZC','ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3));

INSERT INTO user_roles (user_id, role_id, assigned_by) VALUES
(1,4,NULL),(2,1,NULL),(3,1,NULL),(4,2,1),(5,2,1),(6,3,1),(7,3,1),(8,2,1);

INSERT INTO shipper_profiles (user_id, vehicle_type, vehicle_plate, is_available, verification_status, reviewed_by, reviewed_at) VALUES
(6,'MOTORBIKE','59X1-123.45',TRUE,'APPROVED',1,UTC_TIMESTAMP(3) - INTERVAL 30 DAY),
(7,'MOTORBIKE','59X2-678.90',FALSE,'PENDING',NULL,NULL);

INSERT INTO shipper_documents (shipper_id, doc_type, file_url, status) VALUES
(6,'NATIONAL_ID','private://shipper/6/national_id.jpg','APPROVED'),
(7,'NATIONAL_ID','private://shipper/7/national_id.jpg','PENDING'),
(7,'DRIVER_LICENSE','private://shipper/7/license.jpg','PENDING');

-- ---------- Nhà hàng ----------
INSERT INTO restaurants (id, name, description, phone, address_line, ward, district, city, latitude, longitude,
                         opening_time, closing_time, min_order_amount, status, approved_by, approved_at) VALUES
(1,'Phở Hà Nội 24','Phở bò truyền thống, nước dùng hầm 12 tiếng','02873000001','12 Lê Lợi','Bến Nghé','Quận 1','TP. Hồ Chí Minh',10.7769000,106.7009000,'06:00:00','22:00:00',30000,'ACTIVE',1,UTC_TIMESTAMP(3) - INTERVAL 60 DAY),
(2,'Cơm Tấm Sài Gòn','Cơm tấm sườn bì chả đúng vị','02873000002','88 Nguyễn Đình Chiểu','Võ Thị Sáu','Quận 3','TP. Hồ Chí Minh',10.7828000,106.6934000,'07:00:00','21:30:00',40000,'ACTIVE',1,UTC_TIMESTAMP(3) - INTERVAL 45 DAY),
(3,'Bún Bò Huế Cô Ba','Bún bò Huế cay chuẩn vị','02873000003','5 Trần Hưng Đạo','Cầu Ông Lãnh','Quận 1','TP. Hồ Chí Minh',10.7690000,106.6950000,'06:30:00','20:00:00',0,'PENDING',NULL,NULL);

INSERT INTO restaurant_members (restaurant_id, user_id, member_role) VALUES (1,4,'OWNER'),(2,5,'OWNER'),(3,8,'OWNER');
INSERT INTO restaurant_documents (restaurant_id, doc_type, file_url, status, reviewed_by, reviewed_at) VALUES
(1,'BUSINESS_LICENSE','private://restaurant/1/license.pdf','APPROVED',1,UTC_TIMESTAMP(3) - INTERVAL 60 DAY),
(2,'BUSINESS_LICENSE','private://restaurant/2/license.pdf','APPROVED',1,UTC_TIMESTAMP(3) - INTERVAL 45 DAY),
(3,'BUSINESS_LICENSE','private://restaurant/3/license.pdf','PENDING',NULL,NULL),
(3,'FOOD_SAFETY_CERTIFICATE','private://restaurant/3/fsc.pdf','PENDING',NULL,NULL);

UPDATE restaurants SET is_accepting_orders = TRUE, accepting_updated_at = UTC_TIMESTAMP(3) WHERE id IN (1,2);

-- ---------- Danh mục riêng & món ăn ----------
INSERT INTO categories (id, restaurant_id, name, description, sort_order) VALUES
(9, 1, 'Món đặc biệt của quán', 'Combo phở + quẩy', 0);

INSERT INTO foods (id, restaurant_id, category_id, name, description, price, is_available, preparation_minutes) VALUES
(1,1,2,'Phở bò tái','Bò tái mềm, nước dùng đậm đà',55000,TRUE,10),
(2,1,2,'Phở gà','Phở gà ta xé phay',50000,TRUE,10),
(3,1,2,'Bún chả Hà Nội','Chả nướng than hoa, nước chấm chua ngọt',60000,TRUE,15),
(4,1,4,'Nem rán (2 cái)','Nem rán giòn',40000,TRUE,8),
(5,1,9,'Combo phở + quẩy','Phở bò tái kèm 2 quẩy',65000,TRUE,12),
(6,2,1,'Cơm tấm sườn bì chả','Sườn nướng, bì, chả trứng',55000,TRUE,12),
(7,2,1,'Cơm tấm sườn trứng','Sườn nướng, trứng ốp la',50000,TRUE,12),
(8,2,1,'Cơm gà xối mỡ','Gà chiên giòn xối mỡ hành',52000,TRUE,15),
(9,2,6,'Trà sữa trân châu','Trà sữa truyền thống',35000,TRUE,5),
(10,2,7,'Chè khúc bạch','Chè khúc bạch (hết hàng hôm nay)',25000,FALSE,5);

INSERT INTO food_images (food_id, image_url, sort_order) VALUES
(1,'https://example.com/img/pho-bo-tai-1.jpg',1),(1,'https://example.com/img/pho-bo-tai-2.jpg',2);

-- ---------- Khách hàng: địa chỉ, giỏ, yêu thích ----------
INSERT INTO user_addresses (id, user_id, label, recipient_name, recipient_phone, address_line, ward, district, city, latitude, longitude, is_default) VALUES
(1,2,'Nhà','Nguyễn Văn An','0900000002','25 Pasteur','Bến Nghé','Quận 1','TP. Hồ Chí Minh',10.7740000,106.7040000,TRUE),
(2,2,'Công ty','Nguyễn Văn An','0900000002','100 Nguyễn Huệ','Bến Nghé','Quận 1','TP. Hồ Chí Minh',10.7745000,106.7035000,FALSE),
(3,3,'Nhà','Trần Thị Bình','0900000003','45 Võ Văn Tần','Võ Thị Sáu','Quận 3','TP. Hồ Chí Minh',10.7800000,106.6920000,TRUE);

INSERT INTO carts (id, user_id, restaurant_id) VALUES (1,2,NULL),(2,3,1);
INSERT INTO cart_items (cart_id, food_id, quantity) VALUES (2,1,1);
INSERT INTO favorites (user_id, food_id) VALUES (2,1),(2,6),(3,8);

-- ---------- Khuyến mãi ----------
INSERT INTO coupons (id, code, description, discount_type, discount_value, max_discount_amount, min_order_amount,
                     restaurant_id, usage_limit_total, usage_limit_per_user, used_count, starts_at, ends_at, status, created_by) VALUES
(1,'WELCOME10','Giảm 10% (tối đa 30.000đ) cho đơn từ 50.000đ','PERCENT',10,30000,50000,NULL,1000,1,1,
   UTC_TIMESTAMP(3) - INTERVAL 30 DAY, UTC_TIMESTAMP(3) + INTERVAL 335 DAY,'ACTIVE',1),
(2,'COMTAM20K','Giảm 20.000đ cho Cơm Tấm Sài Gòn','FIXED_AMOUNT',20000,NULL,80000,2,NULL,3,0,
   UTC_TIMESTAMP(3) - INTERVAL 1 DAY, UTC_TIMESTAMP(3) + INTERVAL 30 DAY,'ACTIVE',1);

-- ============ Đơn #1: DELIVERED (An - Phở Hà Nội, MoMo đã thanh toán, có đánh giá) ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, delivery_latitude, delivery_longitude, coupon_id, subtotal, delivery_fee, discount_amount, total_amount,
    status, placed_at, confirmed_at, completed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout, distance_km, distance_source) VALUES
(1,'FL-DEMO-000001',2,1,'Phở Hà Nội 24',1,'Nguyễn Văn An','0900000002','25 Pasteur, Bến Nghé, Quận 1, TP. Hồ Chí Minh',10.7740000,106.7040000,1,
 110000,15000,11000,114000,'DELIVERED',
 UTC_TIMESTAMP(3) - INTERVAL 3 DAY, UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 2 MINUTE, UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 45 MINUTE, 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,11000,99000,1.0000,15000,1.80,'HAVERSINE');
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES
(1,1,1,'Phở bò tái',55000,2,110000);
INSERT INTO coupon_usages (coupon_id, user_id, order_id, discount_amount, status) VALUES (1,2,1,11000,'APPLIED');
INSERT INTO payments (id, order_id, method_id, amount, status, provider_order_code, paid_at) VALUES
(1,1,2,114000,'PAID','FLDEMO1-MOMO',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 1 MINUTE);
INSERT INTO payment_transactions (payment_id, type, provider, request_reference, provider_transaction_id, amount, status, response_code, response_message) VALUES
(1,'CHARGE','MOMO','FLDEMO1-REQ-1','MOMO-TX-0001',114000,'SUCCESS','0','[DỮ LIỆU DEMO - không phải giao dịch thật]');
INSERT INTO payment_webhook_events (provider, event_id, request_reference, signature_valid, process_status, payload, processed_at) VALUES
('MOMO','MOMO-TX-0001','FLDEMO1-REQ-1',TRUE,'PROCESSED',JSON_OBJECT('resultCode',0,'note','demo'),UTC_TIMESTAMP(3) - INTERVAL 3 DAY);
INSERT INTO deliveries (id, order_id, shipper_id, status, shipper_earning, assigned_at, accepted_at, picked_up_at, delivered_at) VALUES
(1,1,6,'DELIVERED',15000,UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 12 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 13 MINUTE,
   UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 25 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 45 MINUTE);
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(1,NULL,'PENDING_CONFIRMATION',2,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY),
(1,'PENDING_CONFIRMATION','CONFIRMED',4,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 2 MINUTE),
(1,'CONFIRMED','PREPARING',4,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 5 MINUTE),
(1,'PREPARING','READY_FOR_PICKUP',4,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 22 MINUTE),
(1,'READY_FOR_PICKUP','PICKED_UP',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 25 MINUTE),
(1,'PICKED_UP','DELIVERING',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 26 MINUTE),
(1,'DELIVERING','DELIVERED',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 45 MINUTE);
INSERT INTO delivery_assignment_attempts (delivery_id, shipper_id, status, offered_by, assigned_by_user_id, strategy, offered_at, expires_at, responded_at) VALUES
(1,6,'ACCEPTED','ADMIN',1,'MANUAL_ADMIN',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 12 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 13 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 13 MINUTE);
INSERT INTO delivery_status_history (delivery_id, shipper_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(1,NULL,NULL,'WAITING_FOR_ASSIGNMENT',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 2 MINUTE),
(1,6,'WAITING_FOR_ASSIGNMENT','ASSIGNED',1,'ADMIN',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 12 MINUTE),
(1,6,'ASSIGNED','ACCEPTED',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 13 MINUTE),
(1,6,'ACCEPTED','PICKED_UP',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 25 MINUTE),
(1,6,'PICKED_UP','DELIVERING',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 26 MINUTE),
(1,6,'DELIVERING','DELIVERED',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 45 MINUTE);
INSERT INTO reviews (id, order_id, customer_id, restaurant_id, shipper_id, restaurant_rating, shipper_rating, comment) VALUES
(1,1,2,1,6,5,5,'Phở ngon, giao nhanh, shipper thân thiện!');
INSERT INTO review_items (review_id, order_item_id, food_id, rating, comment) VALUES (1,1,1,5,'Nước dùng rất đậm đà');

-- ============ Đơn #2: DELIVERING (Bình - Cơm Tấm, COD, shipper Cường đang giao) ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, delivery_latitude, delivery_longitude, subtotal, delivery_fee, discount_amount, total_amount,
    status, placed_at, confirmed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout, distance_km, distance_source) VALUES
(2,'FL-DEMO-000002',3,2,'Cơm Tấm Sài Gòn',3,'Trần Thị Bình','0900000003','45 Võ Văn Tần, Võ Thị Sáu, Quận 3, TP. Hồ Chí Minh',10.7800000,106.6920000,
 90000,15000,0,105000,'DELIVERING',UTC_TIMESTAMP(3) - INTERVAL 40 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 38 MINUTE, 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,9000,81000,1.0000,15000,2.40,'HAVERSINE');
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES
(2,2,6,'Cơm tấm sườn bì chả',55000,1,55000),(3,2,9,'Trà sữa trân châu',35000,1,35000);
INSERT INTO payments (id, order_id, method_id, amount, status) VALUES (2,2,1,105000,'PENDING');
INSERT INTO deliveries (id, order_id, shipper_id, slot_no, status, shipper_earning, assigned_at, accepted_at, picked_up_at) VALUES
(2,2,6,1,'DELIVERING',15000,UTC_TIMESTAMP(3) - INTERVAL 30 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 29 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 12 MINUTE);
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(2,NULL,'PENDING_CONFIRMATION',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 40 MINUTE),
(2,'PENDING_CONFIRMATION','CONFIRMED',5,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 38 MINUTE),
(2,'CONFIRMED','PREPARING',5,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 35 MINUTE),
(2,'PREPARING','READY_FOR_PICKUP',5,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 14 MINUTE),
(2,'READY_FOR_PICKUP','PICKED_UP',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 12 MINUTE),
(2,'PICKED_UP','DELIVERING',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 11 MINUTE);
INSERT INTO delivery_assignment_attempts (delivery_id, shipper_id, status, offered_by, assigned_by_user_id, strategy, offered_at, expires_at, responded_at) VALUES
(2,6,'ACCEPTED','ADMIN',1,'MANUAL_ADMIN',UTC_TIMESTAMP(3) - INTERVAL 30 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 29 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 29 MINUTE);
INSERT INTO delivery_status_history (delivery_id, shipper_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(2,NULL,NULL,'WAITING_FOR_ASSIGNMENT',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 38 MINUTE),
(2,6,'WAITING_FOR_ASSIGNMENT','ASSIGNED',1,'ADMIN',UTC_TIMESTAMP(3) - INTERVAL 30 MINUTE),
(2,6,'ASSIGNED','ACCEPTED',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 29 MINUTE),
(2,6,'ACCEPTED','PICKED_UP',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 12 MINUTE),
(2,6,'PICKED_UP','DELIVERING',6,'SHIPPER',UTC_TIMESTAMP(3) - INTERVAL 11 MINUTE);

-- ============ Đơn #3: PENDING_CONFIRMATION (An - Cơm Tấm, MoMo chờ thanh toán) ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, delivery_latitude, delivery_longitude, subtotal, delivery_fee, discount_amount, total_amount, status, placed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout, distance_km, distance_source) VALUES
(3,'FL-DEMO-000003',2,2,'Cơm Tấm Sài Gòn',2,'Nguyễn Văn An','0900000002','100 Nguyễn Huệ, Bến Nghé, Quận 1, TP. Hồ Chí Minh',10.7745000,106.7035000,
 104000,15000,0,119000,'PENDING_CONFIRMATION',UTC_TIMESTAMP(3) - INTERVAL 2 MINUTE, 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,10400,93600,1.0000,15000,0.90,'HAVERSINE');
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES
(4,3,8,'Cơm gà xối mỡ',52000,2,104000);
INSERT INTO payments (id, order_id, method_id, amount, status, provider_order_code, expires_at) VALUES
(3,3,2,119000,'PENDING','FLDEMO3-MOMO',UTC_TIMESTAMP(3) + INTERVAL 13 MINUTE);
INSERT INTO payment_transactions (payment_id, type, provider, request_reference, amount, status) VALUES
(3,'CHARGE','MOMO','FLDEMO3-REQ-1',119000,'INITIATED');
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(3,NULL,'PENDING_CONFIRMATION',2,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 2 MINUTE);

-- ============ Đơn #4: CANCELLED (Bình hủy, COD) ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, subtotal, delivery_fee, discount_amount, total_amount, status, cancel_actor, cancellation_reason, placed_at, completed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout, distance_km, distance_source) VALUES
(4,'FL-DEMO-000004',3,1,'Phở Hà Nội 24',3,'Trần Thị Bình','0900000003','45 Võ Văn Tần, Võ Thị Sáu, Quận 3, TP. Hồ Chí Minh',
 50000,15000,0,65000,'CANCELLED','CUSTOMER','Đặt nhầm món',UTC_TIMESTAMP(3) - INTERVAL 1 DAY,UTC_TIMESTAMP(3) - INTERVAL 1 DAY + INTERVAL 1 MINUTE, 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,5000,45000,1.0000,15000,NULL,NULL);
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES
(5,4,2,'Phở gà',50000,1,50000);
INSERT INTO payments (id, order_id, method_id, amount, status) VALUES (4,4,1,65000,'CANCELLED');
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, note, created_at) VALUES
(4,NULL,'PENDING_CONFIRMATION',3,'CUSTOMER',NULL,UTC_TIMESTAMP(3) - INTERVAL 1 DAY),
(4,'PENDING_CONFIRMATION','CANCELLED',3,'CUSTOMER','Đặt nhầm món',UTC_TIMESTAMP(3) - INTERVAL 1 DAY + INTERVAL 1 MINUTE);

-- ============ Đơn #5: PREPARING, chưa có shipper (Bình - Phở Hà Nội, COD) ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, delivery_latitude, delivery_longitude, subtotal, delivery_fee, discount_amount, total_amount, status, placed_at, confirmed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout, distance_km, distance_source) VALUES
(5,'FL-DEMO-000005',3,1,'Phở Hà Nội 24',3,'Trần Thị Bình','0900000003','45 Võ Văn Tần, Võ Thị Sáu, Quận 3, TP. Hồ Chí Minh',10.7800000,106.6920000,
 140000,15000,0,155000,'PREPARING',UTC_TIMESTAMP(3) - INTERVAL 8 MINUTE,UTC_TIMESTAMP(3) - INTERVAL 6 MINUTE, 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,14000,126000,1.0000,15000,3.10,'HAVERSINE');
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES
(6,5,3,'Bún chả Hà Nội',60000,1,60000),(7,5,4,'Nem rán (2 cái)',40000,2,80000);
INSERT INTO payments (id, order_id, method_id, amount, status) VALUES (5,5,1,155000,'PENDING');
INSERT INTO deliveries (id, order_id, status) VALUES (3,5,'WAITING_FOR_ASSIGNMENT');
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(5,NULL,'PENDING_CONFIRMATION',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 8 MINUTE),
(5,'PENDING_CONFIRMATION','CONFIRMED',4,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 6 MINUTE),
(5,'CONFIRMED','PREPARING',4,'RESTAURANT',UTC_TIMESTAMP(3) - INTERVAL 5 MINUTE);
INSERT INTO delivery_status_history (delivery_id, shipper_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(3,NULL,NULL,'WAITING_FOR_ASSIGNMENT',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 6 MINUTE);

-- ---------- Thông báo & nhật ký ----------
INSERT INTO notifications (user_id, type, title, body, data) VALUES
(2,'ORDER_STATUS','Đơn hàng đã giao','Đơn FL-DEMO-000001 đã giao thành công. Hãy đánh giá nhé!',JSON_OBJECT('orderId',1)),
(4,'ORDER_STATUS','Đơn hàng mới','Bạn có đơn FL-DEMO-000005',JSON_OBJECT('orderId',5));
INSERT INTO activity_logs (actor_user_id, actor_role, action, entity_type, entity_id, ip_address, after_data) VALUES
(1,'ADMIN','RESTAURANT_APPROVED','restaurant',1,'127.0.0.1',JSON_OBJECT('status','ACTIVE')),
(1,'ADMIN','SHIPPER_APPROVED','shipper',6,'127.0.0.1',JSON_OBJECT('verification_status','APPROVED'));

-- ---------- Metadata file (MINH HỌA: provider EXTERNAL = URL giả, không phải file thật trên Cloudinary/Object Storage) ----------
INSERT INTO media_assets (id, owner_user_id, provider, purpose, visibility, storage_key, url, mime_type, size_bytes, width, height, status) VALUES
(1, 4, 'EXTERNAL', 'FOOD_IMAGE', 'PUBLIC', 'demo/food/pho-bo-tai.jpg', 'https://example.com/img/pho-bo-tai-1.jpg', 'image/jpeg', 184320, 1024, 768, 'READY'),
(2, 4, 'EXTERNAL', 'RESTAURANT_DOCUMENT', 'PRIVATE', 'demo/private/restaurant-1-license.pdf', NULL, 'application/pdf', 524288, NULL, NULL, 'READY'),
(3, 6, 'EXTERNAL', 'SHIPPER_DOCUMENT', 'PRIVATE', 'demo/private/shipper-6-national-id.jpg', NULL, 'image/jpeg', 301000, 1200, 800, 'READY');
UPDATE foods SET image_asset_id = 1, image_url = 'https://example.com/img/pho-bo-tai-1.jpg' WHERE id = 1;
UPDATE restaurant_documents SET asset_id = 2 WHERE restaurant_id = 1 AND doc_type = 'BUSINESS_LICENSE';
UPDATE shipper_documents SET asset_id = 3 WHERE shipper_id = 6 AND doc_type = 'NATIONAL_ID';

-- ---------- Admin phân cấp (mật khẩu demo như các tài khoản khác) ----------
INSERT INTO users (id, full_name, email, phone, password_hash, status, email_verified_at, phone_verified_at)
SELECT 9,'Admin Vận hành','ops@fealen.local','0900000009',password_hash,'ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3) FROM users WHERE id = 1;
INSERT INTO users (id, full_name, email, phone, password_hash, status, email_verified_at, phone_verified_at)
SELECT 10,'Admin Tài chính','finance@fealen.local','0900000010',password_hash,'ACTIVE',UTC_TIMESTAMP(3),UTC_TIMESTAMP(3) FROM users WHERE id = 1;
INSERT INTO user_roles (user_id, role_id, assigned_by) VALUES (9,5,1),(10,6,1);

-- ============ Đơn #6: EXPIRED (nhà hàng không xác nhận trong 5 phút) - MoMo đã thanh toán -> yêu cầu hoàn tiền ============
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, address_id, recipient_name, recipient_phone,
    delivery_address_snapshot, subtotal, delivery_fee, discount_amount, total_amount, status, cancel_actor, cancellation_reason,
    placed_at, confirm_deadline_at, completed_at, fee_config_id, fee_formula_code, platform_commission_rate, platform_commission,
    restaurant_payout, shipper_share_rate, shipper_payout) VALUES
(6,'FL-DEMO-000006',3,2,'Cơm Tấm Sài Gòn',3,'Trần Thị Bình','0900000003','45 Võ Văn Tần, Võ Thị Sáu, Quận 3, TP. Hồ Chí Minh',
 50000,15000,0,65000,'EXPIRED','SYSTEM','Nhà hàng không xác nhận trong thời hạn',
 UTC_TIMESTAMP(3) - INTERVAL 2 HOUR, UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 5 MINUTE, UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 5 MINUTE,
 1,'FLAT_FEE_PERCENT_COMMISSION',0.1000,5000,45000,1.0000,15000);
INSERT INTO order_items (id, order_id, food_id, food_name_snapshot, unit_price, quantity, line_total) VALUES (8,6,7,'Cơm tấm sườn trứng',50000,1,50000);
INSERT INTO payments (id, order_id, method_id, amount, status, provider_order_code, paid_at) VALUES
(6,6,2,65000,'PAID','FLDEMO6-MOMO',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 1 MINUTE);
INSERT INTO payment_transactions (payment_id, type, provider, request_reference, provider_transaction_id, amount, status, response_code, response_message) VALUES
(6,'CHARGE','MOMO','FLDEMO6-REQ-1','MOMO-TX-0006',65000,'SUCCESS','0','[DỮ LIỆU DEMO - không phải giao dịch thật]');
INSERT INTO order_status_history (order_id, old_status, new_status, actor_user_id, actor_role, note, created_at) VALUES
(6,NULL,'PENDING_CONFIRMATION',3,'CUSTOMER',NULL,UTC_TIMESTAMP(3) - INTERVAL 2 HOUR),
(6,'PENDING_CONFIRMATION','EXPIRED',NULL,'SYSTEM','Quá hạn xác nhận 5 phút',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 5 MINUTE);
INSERT INTO payment_refunds (id, payment_id, amount, reason_code, reason_note, status, processing_mode, request_reference,
                             requested_by_role, reviewed_at, review_note) VALUES
(1,6,65000,'ORDER_EXPIRED','Đơn hết hạn do nhà hàng không xác nhận, hoàn toàn bộ','APPROVED','MANUAL_TRANSFER','FLDEMO6-RF-1',
 'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 6 MINUTE,'Tự động duyệt (refund.auto_approve_system)');
INSERT INTO payment_refund_history (refund_id, old_status, new_status, actor_user_id, actor_role, note, created_at) VALUES
(1,NULL,'REQUESTED',NULL,'SYSTEM','Hệ thống tạo khi đơn hết hạn',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 5 MINUTE),
(1,'REQUESTED','APPROVED',NULL,'SYSTEM','Tự động duyệt',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 6 MINUTE);

-- ---------- Lịch sử trạng thái thanh toán (mọi payment demo) ----------
INSERT INTO payment_status_history (payment_id, old_status, new_status, actor_user_id, actor_role, created_at) VALUES
(1,NULL,'PENDING',2,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 3 DAY),
(1,'PENDING','PROCESSING',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 3 DAY),
(1,'PROCESSING','PAID',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 3 DAY + INTERVAL 1 MINUTE),
(2,NULL,'PENDING',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 40 MINUTE),
(3,NULL,'PENDING',2,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 2 MINUTE),
(4,NULL,'PENDING',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 1 DAY),
(4,'PENDING','CANCELLED',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 1 DAY + INTERVAL 1 MINUTE),
(5,NULL,'PENDING',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 8 MINUTE),
(6,NULL,'PENDING',3,'CUSTOMER',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR),
(6,'PENDING','PROCESSING',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR),
(6,'PROCESSING','PAID',NULL,'SYSTEM',UTC_TIMESTAMP(3) - INTERVAL 2 HOUR + INTERVAL 1 MINUTE);
