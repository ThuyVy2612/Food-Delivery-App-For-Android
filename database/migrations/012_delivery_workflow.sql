-- ============================================================
-- 012 - Quy trình giao hàng mới
--   A2  Admin phân công thủ công -> shipper xác nhận; từ chối/quá hạn -> Admin phân công lại; thiết kế sẵn cho điều phối tự động
--   A4/N5 Giao thất bại KHÔNG phải trạng thái cuối: shipper báo lý do -> trả món -> nhà hàng xác nhận nhận lại (đóng chuyến)
--        -> Admin quyết định giao lại hoặc kết thúc đơn; hỗ trợ nhiều lần giao (attempt_no)
--   N3  Hết hạn xác nhận của nhà hàng (EXPIRED); chỉ đặt hàng tại nhà hàng đang mở cửa và đang nhận đơn
--   N2  Chỉ khách đã xác minh email mới đặt hàng được
-- ============================================================

-- ---------------- 1. orders: EXPIRED + hạn xác nhận ----------------
ALTER TABLE orders DROP CHECK chk_orders_cancel;
ALTER TABLE orders MODIFY COLUMN status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
    'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED') NOT NULL DEFAULT 'PENDING_CONFIRMATION';
ALTER TABLE orders
    ADD CONSTRAINT chk_orders_cancel CHECK (
        status NOT IN ('CANCELLED','EXPIRED') OR (cancellation_reason IS NOT NULL AND cancel_actor IS NOT NULL)),
    ADD COLUMN confirm_deadline_at DATETIME(3) NULL
        COMMENT 'Hạn nhà hàng phải xác nhận (snapshot từ order.restaurant_confirm_timeout_minutes, mặc định 5 phút). Đơn online: đặt khi thanh toán PAID (lúc nhà hàng thấy đơn). Job chuyển PENDING_CONFIRMATION -> EXPIRED khi quá hạn'
        AFTER placed_at,
    ADD INDEX idx_orders_confirm_deadline (status, confirm_deadline_at);

ALTER TABLE order_status_transitions
    MODIFY COLUMN from_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED') NOT NULL,
    MODIFY COLUMN to_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED') NOT NULL;
ALTER TABLE order_status_history
    MODIFY COLUMN old_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED') NULL,
    MODIFY COLUMN new_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED') NOT NULL;

-- Hết hạn do hệ thống dùng EXPIRED thay vì CANCELLED; DELIVERY_FAILED không còn là trạng thái cuối (seed 001 giữ danh sách đầy đủ)
DELETE FROM order_status_transitions WHERE from_status = 'PENDING_CONFIRMATION' AND to_status = 'CANCELLED' AND actor_role = 'SYSTEM';

-- Cấu hình: nhà hàng có 5 phút để xác nhận (chỉ đổi nếu còn là giá trị mặc định cũ 10)
UPDATE system_settings SET setting_value = '5' WHERE setting_key = 'order.restaurant_confirm_timeout_minutes' AND setting_value = '10';

-- ---------------- 2. restaurants: đang nhận đơn ----------------
ALTER TABLE restaurants
    ADD COLUMN is_accepting_orders BOOLEAN NOT NULL DEFAULT FALSE
        COMMENT 'Nhà hàng bật “đang nhận đơn”. Khách chỉ đặt được khi status=ACTIVE AND is_accepting_orders AND trong giờ mở cửa (giờ mở cửa do Backend kiểm tra)'
        AFTER min_order_amount,
    ADD COLUMN accepting_updated_at DATETIME(3) NULL AFTER is_accepting_orders;
UPDATE restaurants SET is_accepting_orders = TRUE WHERE status = 'ACTIVE' AND deleted_at IS NULL;   -- giữ hành vi cũ cho nhà hàng đang hoạt động

-- ---------------- 3. deliveries: nhiều lần giao, giao thất bại -> hoàn trả ----------------
ALTER TABLE deliveries
    DROP CHECK chk_deliveries_waiting_no_shipper,
    DROP CHECK chk_deliveries_active_has_shipper,
    DROP CHECK chk_deliveries_failed_reason,
    DROP CHECK chk_deliveries_slot_matches_status;

ALTER TABLE deliveries
    ADD COLUMN attempt_no TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT 'Lần giao thứ mấy của đơn (1 = lần đầu). Hỗ trợ giao lại nhiều lần, giới hạn ở system_settings delivery.max_attempts_per_order' AFTER order_id,
    ADD COLUMN failed_at DATETIME(3) NULL AFTER delivered_at,
    ADD COLUMN returned_at DATETIME(3) NULL COMMENT 'Nhà hàng/Admin xác nhận đã nhận lại món: chuyến được ĐÓNG, shipper mới được nhận đơn mới' AFTER failed_at,
    ADD COLUMN return_confirmed_by BIGINT UNSIGNED NULL AFTER returned_at,
    ADD COLUMN return_note VARCHAR(500) NULL AFTER failure_reason,
    ADD CONSTRAINT chk_deliveries_attempt_no CHECK (attempt_no BETWEEN 1 AND 10),
    ADD CONSTRAINT fk_deliveries_return_confirmed_by FOREIGN KEY (return_confirmed_by) REFERENCES users(id) ON DELETE SET NULL;

-- Đổi tên trạng thái WAITING_FOR_SHIPPER -> WAITING_FOR_ASSIGNMENT (chờ Admin phân công); thêm RETURNED
ALTER TABLE deliveries MODIFY COLUMN status ENUM('WAITING_FOR_SHIPPER','WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED','RETURNED')
    NOT NULL DEFAULT 'WAITING_FOR_SHIPPER';
ALTER TABLE delivery_status_history
    MODIFY COLUMN old_status ENUM('WAITING_FOR_SHIPPER','WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED','RETURNED') NULL,
    MODIFY COLUMN new_status ENUM('WAITING_FOR_SHIPPER','WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED','RETURNED') NOT NULL;

DROP TRIGGER trg_delivery_history_bu_append_only;     -- cho phép đổi nhãn trạng thái lịch sử đúng 1 lần trong migration
UPDATE delivery_status_history SET old_status = 'WAITING_FOR_ASSIGNMENT' WHERE old_status = 'WAITING_FOR_SHIPPER';
UPDATE delivery_status_history SET new_status = 'WAITING_FOR_ASSIGNMENT' WHERE new_status = 'WAITING_FOR_SHIPPER';
UPDATE deliveries SET status = 'WAITING_FOR_ASSIGNMENT' WHERE status = 'WAITING_FOR_SHIPPER';
-- Chuyến FAILED cũ (khi FAILED còn là trạng thái cuối) coi như đã đóng (lịch sử sự kiện FAILED được giữ nguyên)
UPDATE deliveries SET status = 'RETURNED', returned_at = COALESCE(updated_at, UTC_TIMESTAMP(3)) WHERE status = 'FAILED';

ALTER TABLE deliveries MODIFY COLUMN status ENUM('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')
    NOT NULL DEFAULT 'WAITING_FOR_ASSIGNMENT';
ALTER TABLE delivery_status_history
    MODIFY COLUMN old_status ENUM('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED') NULL,
    MODIFY COLUMN new_status ENUM('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED') NOT NULL;
CREATE TRIGGER trg_delivery_history_bu_append_only BEFORE UPDATE ON delivery_status_history FOR EACH ROW
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE';

-- Nhiều lần giao / đơn; tại một thời điểm chỉ 1 lần giao còn mở
ALTER TABLE deliveries ADD CONSTRAINT uk_deliveries_order_attempt UNIQUE (order_id, attempt_no), DROP INDEX uk_deliveries_order;
ALTER TABLE deliveries
    ADD COLUMN open_attempt_key BIGINT UNSIGNED GENERATED ALWAYS AS
        (IF(status IN ('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','FAILED'), order_id, NULL)) VIRTUAL
        COMMENT 'UNIQUE: mỗi đơn tối đa 1 lần giao đang mở (chưa DELIVERED/RETURNED/CANCELLED)',
    ADD CONSTRAINT uk_deliveries_open_attempt UNIQUE (open_attempt_key),
    ADD CONSTRAINT chk_deliveries_waiting_no_shipper CHECK (status <> 'WAITING_FOR_ASSIGNMENT' OR shipper_id IS NULL),
    ADD CONSTRAINT chk_deliveries_active_has_shipper CHECK (
        status NOT IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED') OR shipper_id IS NOT NULL),
    ADD CONSTRAINT chk_deliveries_failed_reason CHECK (status NOT IN ('FAILED','RETURNED') OR failure_reason IS NOT NULL),
    -- Ô (slot) được giữ cho tới khi chuyến ĐÓNG: FAILED vẫn giữ ô (shipper còn đang mang đơn về), chỉ RETURNED/DELIVERED/CANCELLED mới trả ô
    ADD CONSTRAINT chk_deliveries_slot_matches_status CHECK (
        (status IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','FAILED')) = (slot_no IS NOT NULL)),
    ADD CONSTRAINT chk_deliveries_returned CHECK (status <> 'RETURNED' OR returned_at IS NOT NULL);

ALTER TABLE delivery_assignment_attempts
    ADD COLUMN assigned_by_user_id BIGINT UNSIGNED NULL COMMENT 'Admin đã chọn shipper (NULL khi do hệ thống điều phối tự động trong tương lai)' AFTER offered_by,
    ADD COLUMN strategy VARCHAR(40) NOT NULL DEFAULT 'MANUAL_ADMIN' COMMENT 'Chiến lược chọn shipper: MANUAL_ADMIN (v1), mở rộng AUTO_NEAREST... không cần đổi schema' AFTER assigned_by_user_id,
    ADD COLUMN note VARCHAR(300) NULL AFTER reject_reason,
    ADD CONSTRAINT fk_assignment_assigned_by FOREIGN KEY (assigned_by_user_id) REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE delivery_assignment_attempts COMMENT='Lịch sử mỗi lần Admin (hoặc điều phối tự động) giao cho shipper xác nhận; từ chối/quá hạn thì Admin phân công lại';

CREATE TABLE delivery_status_transitions (
    from_status ENUM('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED') NOT NULL,
    to_status ENUM('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED') NOT NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    PRIMARY KEY (from_status, to_status, actor_role)
) ENGINE=InnoDB COMMENT='Máy trạng thái giao hàng dạng dữ liệu (ai chuyển từ đâu sang đâu); trigger deliveries làm chốt chặn cuối';

DELIMITER $$
CREATE TRIGGER trg_deliveries_bu_transition BEFORE UPDATE ON deliveries FOR EACH ROW
BEGIN
    IF NEW.status <> OLD.status AND NOT EXISTS (SELECT 1 FROM delivery_status_transitions t
                                                 WHERE t.from_status = OLD.status AND t.to_status = NEW.status) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DELIVERY_INVALID_STATUS_TRANSITION';
    END IF;
END$$
CREATE TRIGGER trg_deliveries_bi_attempt BEFORE INSERT ON deliveries FOR EACH ROW
BEGIN
    DECLARE v_max INT;
    SELECT CAST(setting_value AS UNSIGNED) INTO v_max FROM system_settings WHERE setting_key = 'delivery.max_attempts_per_order';
    IF v_max IS NOT NULL AND NEW.attempt_no > v_max THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DELIVERY_ATTEMPT_LIMIT_REACHED';
    END IF;
END$$

-- ---------------- 4. Chốt chặn cuối của đơn hàng (thay trigger cũ) ----------------
DROP TRIGGER trg_orders_bu_guard$$
CREATE TRIGGER trg_orders_bu_guard BEFORE UPDATE ON orders FOR EACH ROW
BEGIN
    IF NOT (NEW.customer_id <=> OLD.customer_id AND NEW.restaurant_id <=> OLD.restaurant_id
            AND NEW.subtotal <=> OLD.subtotal AND NEW.delivery_fee <=> OLD.delivery_fee
            AND NEW.discount_amount <=> OLD.discount_amount AND NEW.total_amount <=> OLD.total_amount
            AND NEW.order_code <=> OLD.order_code) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_FINANCIALS_IMMUTABLE';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF NOT EXISTS (SELECT 1 FROM order_status_transitions t
                       WHERE t.from_status = OLD.status AND t.to_status = NEW.status) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_INVALID_STATUS_TRANSITION';
        END IF;
        IF OLD.status = 'PENDING_CONFIRMATION' AND NEW.status = 'CONFIRMED' AND NOT EXISTS (
            SELECT 1 FROM payments p JOIN payment_methods m ON m.id = p.method_id
            WHERE p.order_id = OLD.id AND (m.is_online = FALSE OR p.status = 'PAID')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_REQUIRES_PAYMENT';
        END IF;
        IF NEW.status IN ('PICKED_UP','DELIVERING','DELIVERED') AND NOT EXISTS (
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id AND d.shipper_id IS NOT NULL
               AND d.status IN ('ACCEPTED','PICKED_UP','DELIVERING','DELIVERED')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_REQUIRES_ASSIGNED_SHIPPER';
        END IF;
        IF NEW.status = 'DELIVERED' AND NOT EXISTS (
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id AND d.status = 'DELIVERED') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_DELIVERED_REQUIRES_DELIVERY_DELIVERED';
        END IF;
        IF NEW.status = 'DELIVERY_FAILED' AND NOT EXISTS (
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id AND d.status = 'FAILED') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_FAILED_REQUIRES_DELIVERY_FAILED';
        END IF;
        -- Kết thúc đơn (hủy/hết hạn) hoặc giao lại sau thất bại: mọi chuyến giao phải đã đóng (shipper đã được trả ô)
        IF (NEW.status IN ('CANCELLED','EXPIRED') OR (OLD.status = 'DELIVERY_FAILED' AND NEW.status = 'READY_FOR_PICKUP')) AND EXISTS (
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id
               AND d.status IN ('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','FAILED')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_REQUIRES_DELIVERY_CLOSED';
        END IF;
    END IF;
END$$

-- Cổng đặt hàng: nhà hàng phải ACTIVE + đang nhận đơn; khách phải đã xác minh email
CREATE TRIGGER trg_orders_bi_gate BEFORE INSERT ON orders FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_accepting TINYINT;
    DECLARE v_deleted DATETIME(3);
    DECLARE v_verified DATETIME(3);
    SELECT status, is_accepting_orders, deleted_at INTO v_status, v_accepting, v_deleted FROM restaurants WHERE id = NEW.restaurant_id;
    IF v_status IS NULL OR v_status <> 'ACTIVE' OR v_accepting = 0 OR v_deleted IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_RESTAURANT_NOT_ACCEPTING';
    END IF;
    SELECT email_verified_at INTO v_verified FROM users WHERE id = NEW.customer_id;
    IF v_verified IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_REQUIRES_VERIFIED_EMAIL';
    END IF;
END$$

-- Đánh giá: shipper là người của chuyến DELIVERED (đơn có thể có nhiều lần giao)
DROP TRIGGER trg_reviews_bi_validate$$
CREATE TRIGGER trg_reviews_bi_validate BEFORE INSERT ON reviews FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(30);
    DECLARE v_customer BIGINT UNSIGNED;
    DECLARE v_restaurant BIGINT UNSIGNED;
    DECLARE v_shipper BIGINT UNSIGNED;
    SELECT status, customer_id, restaurant_id INTO v_status, v_customer, v_restaurant
      FROM orders WHERE id = NEW.order_id;
    IF v_status IS NULL OR v_status <> 'DELIVERED' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REVIEW_ORDER_NOT_DELIVERED';
    END IF;
    IF v_customer <> NEW.customer_id OR v_restaurant <> NEW.restaurant_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REVIEW_ORDER_MISMATCH';
    END IF;
    IF NEW.shipper_id IS NOT NULL THEN
        SELECT shipper_id INTO v_shipper FROM deliveries WHERE order_id = NEW.order_id AND status = 'DELIVERED' LIMIT 1;
        IF v_shipper IS NULL OR v_shipper <> NEW.shipper_id THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REVIEW_SHIPPER_MISMATCH';
        END IF;
    END IF;
END$$
DELIMITER ;
