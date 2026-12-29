-- ============================================================
-- 004 - Coupons, orders, order items, status machine, history
-- Quy tắc: đơn hàng KHÔNG BAO GIỜ bị xóa cứng; tiền & món là bất biến sau khi tạo.
-- ============================================================

CREATE TABLE coupons (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(40) NOT NULL COMMENT 'Mã nhập bởi khách; so sánh không phân biệt hoa thường/dấu',
    description VARCHAR(300) NULL,
    discount_type ENUM('PERCENT','FIXED_AMOUNT') NOT NULL,
    discount_value DECIMAL(12,2) NOT NULL COMMENT 'PERCENT: 0-100; FIXED_AMOUNT: số tiền VND',
    max_discount_amount DECIMAL(12,2) NULL COMMENT 'Trần giảm giá khi dùng PERCENT',
    min_order_amount DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Áp dụng khi subtotal >= giá trị này',
    restaurant_id BIGINT UNSIGNED NULL COMMENT 'NULL: dùng cho mọi nhà hàng',
    usage_limit_total INT UNSIGNED NULL COMMENT 'NULL: không giới hạn tổng lượt',
    usage_limit_per_user INT UNSIGNED NOT NULL DEFAULT 1,
    used_count INT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Bộ đếm lượt dùng (tăng nguyên tử: UPDATE ... WHERE used_count < usage_limit_total)',
    starts_at DATETIME(3) NOT NULL,
    ends_at DATETIME(3) NOT NULL,
    status ENUM('DRAFT','ACTIVE','DISABLED') NOT NULL DEFAULT 'DRAFT',
    created_by BIGINT UNSIGNED NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_coupons_code UNIQUE (code),
    CONSTRAINT chk_coupons_value CHECK (
        discount_value > 0 AND (discount_type <> 'PERCENT' OR discount_value <= 100)),
    CONSTRAINT chk_coupons_amounts CHECK (
        min_order_amount >= 0 AND (max_discount_amount IS NULL OR max_discount_amount >= 0)),
    CONSTRAINT chk_coupons_period CHECK (ends_at > starts_at),
    CONSTRAINT chk_coupons_usage CHECK (
        usage_limit_per_user >= 1
        AND (usage_limit_total IS NULL OR used_count <= usage_limit_total)),
    CONSTRAINT fk_coupons_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    CONSTRAINT fk_coupons_created_by FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_coupons_status_period (status, starts_at, ends_at)
) ENGINE=InnoDB COMMENT='Khuyến mãi do Admin quản lý';

CREATE TABLE orders (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_code VARCHAR(40) NOT NULL COMMENT 'Mã hiển thị, vd FL20261209-000123',
    customer_id BIGINT UNSIGNED NOT NULL,
    restaurant_id BIGINT UNSIGNED NOT NULL COMMENT 'v1: mỗi đơn đúng 1 nhà hàng',
    restaurant_name_snapshot VARCHAR(180) NOT NULL,
    address_id BIGINT UNSIGNED NULL COMMENT 'Tham chiếu sổ địa chỉ (chỉ để tra cứu); dữ liệu giao hàng thật nằm ở các cột snapshot',
    recipient_name VARCHAR(120) NOT NULL,
    recipient_phone VARCHAR(20) NOT NULL,
    delivery_address_snapshot VARCHAR(600) NOT NULL,
    delivery_latitude DECIMAL(10,7) NULL,
    delivery_longitude DECIMAL(10,7) NULL,
    coupon_id BIGINT UNSIGNED NULL,
    subtotal DECIMAL(12,2) NOT NULL COMMENT 'Tổng line_total của order_items - Backend tính',
    delivery_fee DECIMAL(12,2) NOT NULL DEFAULT 0,
    discount_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
    total_amount DECIMAL(12,2) NOT NULL COMMENT '= subtotal + delivery_fee - discount_amount (được CHECK)',
    note VARCHAR(1000) NULL,
    status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
                'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED')
        NOT NULL DEFAULT 'PENDING_CONFIRMATION',
    cancel_actor ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NULL,
    cancellation_reason VARCHAR(500) NULL,
    idempotency_key VARCHAR(64) NULL COMMENT 'Client gửi header Idempotency-Key để chống tạo trùng đơn khi retry',
    placed_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    confirmed_at DATETIME(3) NULL,
    completed_at DATETIME(3) NULL COMMENT 'Thời điểm đạt trạng thái cuối: DELIVERED / CANCELLED / DELIVERY_FAILED',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_orders_code UNIQUE (order_code),
    CONSTRAINT uk_orders_customer_idem UNIQUE (customer_id, idempotency_key),
    CONSTRAINT chk_orders_amounts CHECK (
        subtotal >= 0 AND delivery_fee >= 0 AND discount_amount >= 0 AND total_amount >= 0
        AND discount_amount <= subtotal),
    CONSTRAINT chk_orders_total CHECK (total_amount = subtotal + delivery_fee - discount_amount),
    CONSTRAINT chk_orders_cancel CHECK (
        status <> 'CANCELLED' OR (cancellation_reason IS NOT NULL AND cancel_actor IS NOT NULL)),
    CONSTRAINT chk_orders_geo CHECK (
        (delivery_latitude IS NULL OR delivery_latitude BETWEEN -90 AND 90)
        AND (delivery_longitude IS NULL OR delivery_longitude BETWEEN -180 AND 180)),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_orders_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    CONSTRAINT fk_orders_address FOREIGN KEY (address_id) REFERENCES user_addresses(id) ON DELETE SET NULL,
    CONSTRAINT fk_orders_coupon FOREIGN KEY (coupon_id) REFERENCES coupons(id) ON DELETE RESTRICT,
    INDEX idx_orders_customer_date (customer_id, placed_at),
    INDEX idx_orders_restaurant_status (restaurant_id, status, placed_at),
    INDEX idx_orders_status_date (status, placed_at),
    INDEX idx_orders_completed (restaurant_id, status, completed_at)
) ENGINE=InnoDB COMMENT='Đơn hàng. Bất biến về tiền/khách/nhà hàng sau khi tạo; chỉ trạng thái thay đổi theo order_status_transitions';

CREATE TABLE order_items (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_id BIGINT UNSIGNED NOT NULL,
    food_id BIGINT UNSIGNED NULL COMMENT 'Tham chiếu món gốc (tra cứu); dữ liệu hiển thị lấy từ snapshot',
    food_name_snapshot VARCHAR(200) NOT NULL,
    food_image_snapshot VARCHAR(1000) NULL,
    unit_price DECIMAL(12,2) NOT NULL COMMENT 'Giá tại thời điểm đặt (snapshot)',
    quantity SMALLINT UNSIGNED NOT NULL,
    line_total DECIMAL(12,2) NOT NULL COMMENT '= unit_price * quantity (được CHECK)',
    note VARCHAR(255) NULL,
    CONSTRAINT chk_order_items_values CHECK (
        unit_price >= 0 AND quantity BETWEEN 1 AND 99 AND line_total = unit_price * quantity),
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE,
    CONSTRAINT fk_order_items_food FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE SET NULL,
    INDEX idx_order_items_order (order_id),
    INDEX idx_order_items_food (food_id)
) ENGINE=InnoDB COMMENT='Chi tiết đơn - snapshot tên/giá món';

CREATE TABLE coupon_usages (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    coupon_id BIGINT UNSIGNED NOT NULL,
    user_id BIGINT UNSIGNED NOT NULL,
    order_id BIGINT UNSIGNED NOT NULL,
    discount_amount DECIMAL(12,2) NOT NULL,
    status ENUM('APPLIED','RELEASED') NOT NULL DEFAULT 'APPLIED'
        COMMENT 'RELEASED: đơn bị hủy nên hoàn lại lượt dùng',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    released_at DATETIME(3) NULL,
    CONSTRAINT uk_coupon_usages_order UNIQUE (order_id),
    CONSTRAINT chk_coupon_usages_amount CHECK (discount_amount >= 0),
    CONSTRAINT fk_coupon_usages_coupon FOREIGN KEY (coupon_id) REFERENCES coupons(id) ON DELETE RESTRICT,
    CONSTRAINT fk_coupon_usages_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_coupon_usages_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    INDEX idx_coupon_usages_coupon_user (coupon_id, user_id, status)
) ENGINE=InnoDB COMMENT='Lịch sử dùng mã: mỗi đơn tối đa 1 mã (v1)';

CREATE TABLE order_status_transitions (
    from_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
                     'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED') NOT NULL,
    to_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
                   'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED') NOT NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    PRIMARY KEY (from_status, to_status, actor_role)
) ENGINE=InnoDB COMMENT='Máy trạng thái đơn hàng dạng dữ liệu: ai được chuyển từ trạng thái nào sang trạng thái nào. Backend đọc để phân quyền; trigger DB dùng làm chốt chặn cuối';

CREATE TABLE order_status_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY COMMENT 'Tăng đơn điệu: dùng làm số thứ tự sự kiện khi đồng bộ sau reconnect',
    order_id BIGINT UNSIGNED NOT NULL,
    old_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
                    'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED') NULL
        COMMENT 'NULL khi tạo đơn',
    new_status ENUM('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP',
                    'PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED') NOT NULL,
    actor_user_id BIGINT UNSIGNED NULL COMMENT 'NULL khi do hệ thống (timeout/auto)',
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_order_history_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    CONSTRAINT fk_order_history_user FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_order_history_order (order_id, id)
) ENGINE=InnoDB COMMENT='Nhật ký trạng thái đơn - chỉ ghi thêm (append-only)';

DELIMITER $$
CREATE TRIGGER trg_order_items_bi_same_restaurant BEFORE INSERT ON order_items FOR EACH ROW
BEGIN
    DECLARE v_order_restaurant BIGINT UNSIGNED;
    DECLARE v_food_restaurant BIGINT UNSIGNED;
    SELECT restaurant_id INTO v_order_restaurant FROM orders WHERE id = NEW.order_id;
    IF NEW.food_id IS NOT NULL THEN
        SELECT restaurant_id INTO v_food_restaurant FROM foods WHERE id = NEW.food_id;
        IF v_food_restaurant IS NULL OR v_food_restaurant <> v_order_restaurant THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_ITEM_DIFFERENT_RESTAURANT';
        END IF;
    END IF;
END$$
CREATE TRIGGER trg_order_items_bu_immutable BEFORE UPDATE ON order_items FOR EACH ROW
BEGIN
    IF NOT (NEW.order_id <=> OLD.order_id AND NEW.unit_price <=> OLD.unit_price
            AND NEW.quantity <=> OLD.quantity AND NEW.line_total <=> OLD.line_total
            AND NEW.food_name_snapshot <=> OLD.food_name_snapshot) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_ITEMS_IMMUTABLE';
    END IF;
END$$
CREATE TRIGGER trg_order_items_bd_immutable BEFORE DELETE ON order_items FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_ITEMS_IMMUTABLE';
END$$
CREATE TRIGGER trg_orders_bd_forbidden BEFORE DELETE ON orders FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_HARD_DELETE_FORBIDDEN';
END$$
DELIMITER ;
