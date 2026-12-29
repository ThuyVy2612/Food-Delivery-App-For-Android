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
