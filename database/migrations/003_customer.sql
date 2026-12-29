-- ============================================================
-- 003 - Customer addresses, cart, favorites
-- ============================================================

CREATE TABLE user_addresses (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    label VARCHAR(50) NULL COMMENT 'Nhãn: Nhà, Công ty...',
    recipient_name VARCHAR(120) NOT NULL,
    recipient_phone VARCHAR(20) NOT NULL,
    address_line VARCHAR(255) NOT NULL,
    ward VARCHAR(120) NULL,
    district VARCHAR(120) NULL,
    city VARCHAR(120) NOT NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    delivery_note VARCHAR(500) NULL,
    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    default_owner_id BIGINT UNSIGNED GENERATED ALWAYS AS
        (IF(is_default AND deleted_at IS NULL, user_id, NULL)) VIRTUAL
        COMMENT 'Cột sinh tự động: UNIQUE đảm bảo mỗi user tối đa 1 địa chỉ mặc định',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL,
    CONSTRAINT uk_user_addresses_default UNIQUE (default_owner_id),
    CONSTRAINT chk_user_addresses_geo CHECK (
        (latitude IS NULL OR latitude BETWEEN -90 AND 90)
        AND (longitude IS NULL OR longitude BETWEEN -180 AND 180)),
    CONSTRAINT fk_user_addresses_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_user_addresses_user (user_id, deleted_at)
) ENGINE=InnoDB COMMENT='Sổ địa chỉ giao hàng. Đơn hàng snapshot địa chỉ nên sửa/xóa địa chỉ không ảnh hưởng đơn cũ';

CREATE TABLE carts (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    restaurant_id BIGINT UNSIGNED NULL COMMENT 'Nhà hàng của giỏ; NULL khi giỏ trống. Mọi item phải thuộc nhà hàng này',
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_carts_user UNIQUE (user_id),
    CONSTRAINT fk_carts_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_carts_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE SET NULL
) ENGINE=InnoDB COMMENT='Giỏ hàng đang hoạt động: mỗi user đúng 1 giỏ (xóa item thay vì tạo giỏ mới)';

CREATE TABLE cart_items (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    cart_id BIGINT UNSIGNED NOT NULL,
    food_id BIGINT UNSIGNED NOT NULL,
    quantity SMALLINT UNSIGNED NOT NULL,
    note VARCHAR(255) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT chk_cart_items_quantity CHECK (quantity BETWEEN 1 AND 99),
    CONSTRAINT uk_cart_items_cart_food UNIQUE (cart_id, food_id),
    CONSTRAINT fk_cart_items_cart FOREIGN KEY (cart_id) REFERENCES carts(id) ON DELETE CASCADE,
    CONSTRAINT fk_cart_items_food FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE RESTRICT
) ENGINE=InnoDB COMMENT='Món trong giỏ. Không lưu giá: giá luôn lấy từ foods.price tại thời điểm xem/đặt';

CREATE TABLE favorites (
    user_id BIGINT UNSIGNED NOT NULL,
    food_id BIGINT UNSIGNED NOT NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (user_id, food_id),
    CONSTRAINT fk_favorites_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_favorites_food FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE CASCADE,
    INDEX idx_favorites_food (food_id)
) ENGINE=InnoDB COMMENT='Món ăn yêu thích của khách hàng (N-N)';

DELIMITER $$
CREATE TRIGGER trg_cart_items_bi_same_restaurant BEFORE INSERT ON cart_items FOR EACH ROW
BEGIN
    DECLARE v_cart_restaurant BIGINT UNSIGNED;
    DECLARE v_food_restaurant BIGINT UNSIGNED;
    SELECT restaurant_id INTO v_cart_restaurant FROM carts WHERE id = NEW.cart_id;
    SELECT restaurant_id INTO v_food_restaurant FROM foods WHERE id = NEW.food_id;
    IF v_cart_restaurant IS NULL OR v_cart_restaurant <> v_food_restaurant THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CART_RESTAURANT_CONFLICT';
    END IF;
END$$
DELIMITER ;
