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
