-- ============================================================
-- PERF SMOKE (tùy chọn): nạp dữ liệu GIẢ LẬP lớn rồi chạy EXPLAIN ANALYZE các truy vấn chính.
-- Chạy trên DB test sau seed (KHÔNG chạy trên production). Số liệu thời gian phụ thuộc máy -> chỉ để xem
-- index có được dùng và độ lớn tương đối, KHÔNG phải cam kết hiệu năng.
-- ============================================================
SET SESSION cte_max_recursion_depth = 100000;
SET @t0 = NOW(3);

INSERT INTO users (id, full_name, email, phone, password_hash, status, email_verified_at)
SELECT 1000+n, CONCAT('KH ', n), CONCAT('kh', n, '@perf.test'), CONCAT('07', LPAD(n, 8, '0')), 'x', 'ACTIVE', UTC_TIMESTAMP(3)
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<2000) SELECT n FROM s) t;

INSERT INTO users (id, full_name, email, phone, password_hash, status, email_verified_at)
SELECT 3000+n, CONCAT('SP ', n), CONCAT('sp', n, '@perf.test'), CONCAT('08', LPAD(n, 8, '0')), 'x', 'ACTIVE', UTC_TIMESTAMP(3)
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<50) SELECT n FROM s) t;
INSERT INTO shipper_profiles (user_id, verification_status) SELECT id, 'APPROVED' FROM users WHERE id BETWEEN 3001 AND 3050;

INSERT INTO restaurants (id, name, address_line, city, status, is_accepting_orders)
SELECT 1000+n, CONCAT('Quán ', n), 'x', 'TP. Hồ Chí Minh', 'ACTIVE', TRUE
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<100) SELECT n FROM s) t;

-- 40 món / nhà hàng: id = 2000 + (r-1001)*40 + k  (k = 0..39)
INSERT INTO foods (id, restaurant_id, category_id, name, price)
SELECT 2000 + (r.n-1)*40 + k.n, 1000 + r.n, 1 + (k.n % 8), CONCAT('Món ', r.n, '-', k.n, IF(k.n%5=0,' phở',' cơm')), 30000 + k.n*1000
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<100) SELECT n FROM s) r
JOIN (WITH RECURSIVE s(n) AS (SELECT 0 UNION ALL SELECT n+1 FROM s WHERE n<39) SELECT n FROM s) k;

-- 50.000 đơn trải 180 ngày
INSERT INTO orders (id, order_code, customer_id, restaurant_id, restaurant_name_snapshot, recipient_name, recipient_phone,
                    delivery_address_snapshot, subtotal, delivery_fee, discount_amount, total_amount, status, cancel_actor, cancellation_reason,
                    placed_at, completed_at, platform_commission_rate, platform_commission, restaurant_payout, shipper_share_rate, shipper_payout)
SELECT 10000+n, CONCAT('P', n), 1001 + (n % 2000), 1001 + (n % 100), 'Quán', 'KH', '0900000000', 'x', 100000, 15000, 0, 115000,
       CASE WHEN n%20=0 THEN 'CANCELLED' WHEN n%20=1 THEN 'PENDING_CONFIRMATION' ELSE 'DELIVERED' END,
       IF(n%20=0,'CUSTOMER',NULL), IF(n%20=0,'x',NULL),
       UTC_TIMESTAMP(3) - INTERVAL (n % 180) DAY - INTERVAL (n % 1440) MINUTE,
       IF(n%20 IN (0,1), NULL, UTC_TIMESTAMP(3) - INTERVAL (n % 180) DAY - INTERVAL (n % 1440) MINUTE + INTERVAL 40 MINUTE),
       0.1, 10000, 90000, 1, 15000
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<50000) SELECT n FROM s) t;

INSERT INTO order_items (order_id, food_id, food_name_snapshot, unit_price, quantity, line_total)
SELECT o.id, 2000 + (o.restaurant_id-1001)*40 + (o.id % 40), 'Món', 50000, 1, 50000 FROM orders o WHERE o.id >= 10001;
INSERT INTO order_items (order_id, food_id, food_name_snapshot, unit_price, quantity, line_total)
SELECT o.id, 2000 + (o.restaurant_id-1001)*40 + ((o.id+7) % 40), 'Món', 50000, 1, 50000 FROM orders o WHERE o.id >= 10001;

INSERT INTO payments (order_id, method_id, amount, status, paid_at)
SELECT id, 1, 115000, IF(status='DELIVERED','PAID','PENDING'), IF(status='DELIVERED', completed_at, NULL) FROM orders WHERE id >= 10001;

INSERT INTO deliveries (order_id, shipper_id, status, shipper_earning, delivered_at)
SELECT id, 3001 + (id % 50), 'DELIVERED', 12000, completed_at FROM orders WHERE id >= 10001 AND status='DELIVERED';

INSERT INTO notifications (user_id, type, title, body, read_at)
SELECT 1001 + (n % 2000), 'ORDER_STATUS', 't', 'b', IF(n%3=0, NOW(3), NULL)
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<100000) SELECT n FROM s) t;

INSERT INTO realtime_events (event_type, order_id, payload, published_at)
SELECT 'ORDER_CONFIRMED', 10000 + (n % 50000) + 1, JSON_OBJECT('n', n), IF(n > 49990, NULL, NOW(3))
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM s WHERE n<50000) SELECT n FROM s) t;

ANALYZE TABLE orders, order_items, foods, notifications, realtime_events, deliveries, payments;
SELECT CONCAT('Nạp dữ liệu giả lập xong sau ', TIMESTAMPDIFF(SECOND, @t0, NOW(3)), ' giây') AS info;
