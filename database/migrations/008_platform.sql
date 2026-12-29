-- ============================================================
-- 008 - Notifications, realtime outbox, audit log, append-only guards, views
-- ============================================================

CREATE TABLE notifications (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    type VARCHAR(50) NOT NULL COMMENT 'ORDER_STATUS, PAYMENT, PROMOTION, SYSTEM...',
    title VARCHAR(200) NOT NULL,
    body VARCHAR(1000) NOT NULL,
    data JSON NULL COMMENT 'Dữ liệu điều hướng, vd {"orderId": 12}',
    read_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_notifications_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_notifications_user (user_id, read_at, created_at)
) ENGINE=InnoDB COMMENT='Thông báo trong ứng dụng (đọc qua REST)';

CREATE TABLE realtime_events (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Số thứ tự sự kiện toàn cục, tăng đơn điệu',
    event_type VARCHAR(40) NOT NULL COMMENT 'ORDER_CONFIRMED, DELIVERY_ASSIGNED, PAYMENT_UPDATED...',
    order_id BIGINT UNSIGNED NOT NULL COMMENT 'Phòng (room) theo dõi = đơn hàng',
    payload JSON NOT NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    published_at DATETIME(3) NULL COMMENT 'NULL: chưa phát qua TCP. Ghi CÙNG transaction với thay đổi trạng thái (outbox)',
    CONSTRAINT fk_realtime_events_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    INDEX idx_realtime_events_order (order_id, id),
    INDEX idx_realtime_events_unpublished (published_at, id)
) ENGINE=InnoDB COMMENT='Outbox: sự kiện chỉ tồn tại nếu transaction commit -> không bao giờ phát sự kiện "ma"; dùng để replay sau reconnect';

CREATE TABLE activity_logs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    actor_user_id BIGINT UNSIGNED NULL,
    actor_role VARCHAR(30) NULL,
    action VARCHAR(80) NOT NULL COMMENT 'vd USER_LOCKED, RESTAURANT_APPROVED, ORDER_CANCELLED',
    entity_type VARCHAR(50) NOT NULL,
    entity_id BIGINT UNSIGNED NULL,
    ip_address VARCHAR(45) NULL,
    user_agent VARCHAR(255) NULL,
    before_data JSON NULL,
    after_data JSON NULL COMMENT 'Không ghi password/token/secret',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_activity_logs_actor FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_activity_logs_actor (actor_user_id, created_at),
    INDEX idx_activity_logs_entity (entity_type, entity_id, created_at),
    INDEX idx_activity_logs_action (action, created_at)
) ENGINE=InnoDB COMMENT='Nhật ký hoạt động/audit trail - chỉ ghi thêm';

-- Bảng nhật ký không được sửa (xóa chỉ cho phép qua job lưu trữ có kiểm soát)
DELIMITER $$
CREATE TRIGGER trg_order_history_bu_append_only BEFORE UPDATE ON order_status_history FOR EACH ROW
BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE'; END$$
CREATE TRIGGER trg_delivery_history_bu_append_only BEFORE UPDATE ON delivery_status_history FOR EACH ROW
BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE'; END$$
CREATE TRIGGER trg_activity_logs_bu_append_only BEFORE UPDATE ON activity_logs FOR EACH ROW
BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE'; END$$
DELIMITER ;

-- ---------- Views thống kê ----------
-- Ngày báo cáo tính theo giờ Việt Nam (UTC+7) bằng offset cố định (không cần bảng timezone của MySQL).

CREATE VIEW v_restaurant_ratings AS
SELECT restaurant_id, COUNT(*) AS rating_count, ROUND(AVG(restaurant_rating), 2) AS rating_avg
FROM reviews WHERE status = 'VISIBLE' GROUP BY restaurant_id;

CREATE VIEW v_shipper_ratings AS
SELECT shipper_id, COUNT(*) AS rating_count, ROUND(AVG(shipper_rating), 2) AS rating_avg
FROM reviews WHERE status = 'VISIBLE' AND shipper_id IS NOT NULL AND shipper_rating IS NOT NULL
GROUP BY shipper_id;

CREATE VIEW v_food_ratings AS
SELECT ri.food_id, COUNT(*) AS rating_count, ROUND(AVG(ri.rating), 2) AS rating_avg
FROM review_items ri JOIN reviews r ON r.id = ri.review_id
WHERE r.status = 'VISIBLE' AND ri.food_id IS NOT NULL GROUP BY ri.food_id;

CREATE VIEW v_restaurant_daily_revenue AS
SELECT restaurant_id,
       DATE(CONVERT_TZ(completed_at, '+00:00', '+07:00')) AS report_date,
       COUNT(*) AS orders_count,
       SUM(subtotal) AS gross_food_revenue,
       SUM(discount_amount) AS discount_total
FROM orders WHERE status = 'DELIVERED' GROUP BY restaurant_id, report_date;

CREATE VIEW v_shipper_daily_earnings AS
SELECT shipper_id,
       DATE(CONVERT_TZ(delivered_at, '+00:00', '+07:00')) AS report_date,
       COUNT(*) AS deliveries_count,
       SUM(shipper_earning) AS earnings_total
FROM deliveries WHERE status = 'DELIVERED' GROUP BY shipper_id, report_date;
