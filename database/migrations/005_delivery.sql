-- ============================================================
-- 005 - Shipper profiles/documents, deliveries, assignment, location
-- ============================================================

CREATE TABLE shipper_profiles (
    user_id BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    vehicle_type ENUM('MOTORBIKE','BICYCLE','CAR') NOT NULL DEFAULT 'MOTORBIKE',
    vehicle_plate VARCHAR(30) NULL,
    is_available BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'Shipper bật/tắt nhận đơn. Chỉ được bật khi đã APPROVED',
    verification_status ENUM('PENDING','APPROVED','REJECTED','SUSPENDED') NOT NULL DEFAULT 'PENDING',
    verification_note VARCHAR(500) NULL,
    reviewed_by BIGINT UNSIGNED NULL,
    reviewed_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT chk_shipper_profiles_available CHECK (NOT is_available OR verification_status = 'APPROVED'),
    CONSTRAINT fk_shipper_profiles_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_shipper_profiles_reviewer FOREIGN KEY (reviewed_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_shipper_profiles_dispatch (verification_status, is_available)
) ENGINE=InnoDB COMMENT='Hồ sơ shipper 1-1 với users (user có role SHIPPER)';

CREATE TABLE shipper_documents (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    shipper_id BIGINT UNSIGNED NOT NULL,
    doc_type ENUM('NATIONAL_ID','DRIVER_LICENSE','VEHICLE_REGISTRATION','PORTRAIT','OTHER') NOT NULL,
    file_url VARCHAR(1000) NOT NULL COMMENT 'URL file trong kho riêng tư',
    status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
    reviewed_by BIGINT UNSIGNED NULL,
    reviewed_at DATETIME(3) NULL,
    review_note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_shipper_documents_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE CASCADE,
    CONSTRAINT fk_shipper_documents_reviewer FOREIGN KEY (reviewed_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_shipper_documents_shipper (shipper_id, doc_type),
    INDEX idx_shipper_documents_status (status)
) ENGINE=InnoDB COMMENT='Hồ sơ để admin duyệt shipper';

CREATE TABLE deliveries (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_id BIGINT UNSIGNED NOT NULL,
    shipper_id BIGINT UNSIGNED NULL COMMENT 'Shipper đang/đã được phân công; NULL khi chưa có',
    status ENUM('WAITING_FOR_SHIPPER','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED')
        NOT NULL DEFAULT 'WAITING_FOR_SHIPPER',
    shipper_earning DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Thu nhập của shipper cho chuyến này (snapshot lúc phân công)',
    assigned_at DATETIME(3) NULL,
    accepted_at DATETIME(3) NULL,
    picked_up_at DATETIME(3) NULL,
    delivered_at DATETIME(3) NULL,
    failure_reason VARCHAR(500) NULL,
    active_shipper_key BIGINT UNSIGNED GENERATED ALWAYS AS
        (IF(status IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING'), shipper_id, NULL)) VIRTUAL
        COMMENT 'UNIQUE: quy tắc v1 - mỗi shipper tối đa 1 chuyến đang hoạt động. Muốn cho giao ghép: DROP unique này bằng migration mới',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_deliveries_order UNIQUE (order_id),
    CONSTRAINT uk_deliveries_active_shipper UNIQUE (active_shipper_key),
    CONSTRAINT chk_deliveries_earning CHECK (shipper_earning >= 0),
    CONSTRAINT chk_deliveries_waiting_no_shipper CHECK (status <> 'WAITING_FOR_SHIPPER' OR shipper_id IS NULL),
    CONSTRAINT chk_deliveries_active_has_shipper CHECK (
        status NOT IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED') OR shipper_id IS NOT NULL),
    CONSTRAINT chk_deliveries_failed_reason CHECK (status <> 'FAILED' OR failure_reason IS NOT NULL),
    CONSTRAINT fk_deliveries_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    CONSTRAINT fk_deliveries_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE RESTRICT,
    INDEX idx_deliveries_shipper_status (shipper_id, status, created_at),
    INDEX idx_deliveries_status (status, created_at)
) ENGINE=InnoDB COMMENT='Giao hàng 1-1 với đơn. Tạo khi nhà hàng xác nhận đơn. Chỉ shipper_id mới được cập nhật tiến trình';

CREATE TABLE delivery_assignment_attempts (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    delivery_id BIGINT UNSIGNED NOT NULL,
    shipper_id BIGINT UNSIGNED NOT NULL,
    status ENUM('OFFERED','ACCEPTED','REJECTED','EXPIRED','CANCELLED') NOT NULL DEFAULT 'OFFERED',
    offered_by ENUM('SYSTEM','ADMIN') NOT NULL DEFAULT 'SYSTEM',
    offered_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    expires_at DATETIME(3) NOT NULL COMMENT 'Quá hạn không phản hồi -> EXPIRED -> mời shipper khác',
    responded_at DATETIME(3) NULL,
    reject_reason VARCHAR(300) NULL,
    open_offer_key BIGINT UNSIGNED GENERATED ALWAYS AS (IF(status = 'OFFERED', delivery_id, NULL)) VIRTUAL
        COMMENT 'UNIQUE: mỗi giao hàng tối đa 1 lời mời đang chờ phản hồi',
    CONSTRAINT uk_assignment_open_offer UNIQUE (open_offer_key),
    CONSTRAINT fk_assignment_delivery FOREIGN KEY (delivery_id) REFERENCES deliveries(id) ON DELETE RESTRICT,
    CONSTRAINT fk_assignment_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE RESTRICT,
    INDEX idx_assignment_delivery (delivery_id, status),
    INDEX idx_assignment_shipper (shipper_id, status, offered_at),
    INDEX idx_assignment_expiry (status, expires_at)
) ENGINE=InnoDB COMMENT='Lịch sử mời/nhận/từ chối của shipper: tránh mời lại shipper đã từ chối, tính tỷ lệ nhận đơn';

CREATE TABLE delivery_status_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    delivery_id BIGINT UNSIGNED NOT NULL,
    shipper_id BIGINT UNSIGNED NULL,
    old_status ENUM('WAITING_FOR_SHIPPER','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED') NULL,
    new_status ENUM('WAITING_FOR_SHIPPER','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','CANCELLED') NOT NULL,
    actor_user_id BIGINT UNSIGNED NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_delivery_history_delivery FOREIGN KEY (delivery_id) REFERENCES deliveries(id) ON DELETE RESTRICT,
    CONSTRAINT fk_delivery_history_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE SET NULL,
    CONSTRAINT fk_delivery_history_actor FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_delivery_history_delivery (delivery_id, id)
) ENGINE=InnoDB COMMENT='Nhật ký trạng thái giao hàng - chỉ ghi thêm (append-only)';

-- [Tùy chọn - v1.1] Theo dõi vị trí shipper (giữ từ schema gốc). Chưa có API/UI ở v1.
CREATE TABLE shipper_current_locations (
    shipper_id BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    latitude DECIMAL(10,7) NOT NULL,
    longitude DECIMAL(10,7) NOT NULL,
    heading SMALLINT UNSIGNED NULL COMMENT 'Hướng 0-359 độ',
    speed_kmh DECIMAL(6,2) NULL,
    recorded_at DATETIME(3) NOT NULL,
    CONSTRAINT chk_shipper_loc_geo CHECK (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180),
    CONSTRAINT chk_shipper_loc_heading CHECK (heading IS NULL OR heading < 360),
    CONSTRAINT fk_shipper_loc_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='Vị trí mới nhất của shipper (1 dòng/shipper, UPSERT)';

CREATE TABLE shipper_location_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    shipper_id BIGINT UNSIGNED NOT NULL,
    order_id BIGINT UNSIGNED NULL,
    latitude DECIMAL(10,7) NOT NULL,
    longitude DECIMAL(10,7) NOT NULL,
    recorded_at DATETIME(3) NOT NULL,
    CONSTRAINT chk_shipper_hist_geo CHECK (latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180),
    CONSTRAINT fk_shipper_hist_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE CASCADE,
    CONSTRAINT fk_shipper_hist_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE SET NULL,
    INDEX idx_shipper_hist_shipper_time (shipper_id, recorded_at),
    INDEX idx_shipper_hist_order_time (order_id, recorded_at)
) ENGINE=InnoDB COMMENT='Lịch sử vị trí theo đơn (cần chính sách xóa dữ liệu cũ)';

-- Chốt chặn cuối của máy trạng thái đơn hàng (đặt ở đây vì tham chiếu deliveries)
DELIMITER $$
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
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id AND d.shipper_id IS NOT NULL) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_REQUIRES_ASSIGNED_SHIPPER';
        END IF;
        IF NEW.status = 'DELIVERED' AND NOT EXISTS (
            SELECT 1 FROM deliveries d WHERE d.order_id = OLD.id AND d.status = 'DELIVERED') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_DELIVERED_REQUIRES_DELIVERY_DELIVERED';
        END IF;
    END IF;
END$$
DELIMITER ;
