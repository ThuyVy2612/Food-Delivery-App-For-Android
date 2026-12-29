-- ============================================================
-- 007 - Reviews (1 đánh giá / đơn) + đánh giá từng món
-- ============================================================

CREATE TABLE reviews (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_id BIGINT UNSIGNED NOT NULL,
    customer_id BIGINT UNSIGNED NOT NULL,
    restaurant_id BIGINT UNSIGNED NOT NULL,
    shipper_id BIGINT UNSIGNED NULL COMMENT 'Shipper đã giao đơn (nếu khách đánh giá shipper)',
    restaurant_rating TINYINT UNSIGNED NOT NULL,
    shipper_rating TINYINT UNSIGNED NULL,
    comment VARCHAR(1500) NULL,
    restaurant_reply VARCHAR(1500) NULL,
    replied_at DATETIME(3) NULL,
    status ENUM('VISIBLE','HIDDEN') NOT NULL DEFAULT 'VISIBLE' COMMENT 'HIDDEN: admin kiểm duyệt ẩn đi',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_reviews_order UNIQUE (order_id),
    CONSTRAINT chk_reviews_restaurant_rating CHECK (restaurant_rating BETWEEN 1 AND 5),
    CONSTRAINT chk_reviews_shipper_rating CHECK (
        shipper_rating IS NULL OR (shipper_rating BETWEEN 1 AND 5 AND shipper_id IS NOT NULL)),
    CONSTRAINT fk_reviews_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    CONSTRAINT fk_reviews_customer FOREIGN KEY (customer_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_reviews_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    CONSTRAINT fk_reviews_shipper FOREIGN KEY (shipper_id) REFERENCES shipper_profiles(user_id) ON DELETE RESTRICT,
    INDEX idx_reviews_restaurant (restaurant_id, status, created_at),
    INDEX idx_reviews_shipper (shipper_id, status, created_at),
    INDEX idx_reviews_customer (customer_id)
) ENGINE=InnoDB COMMENT='Đánh giá đơn: nhà hàng (bắt buộc) và shipper (tùy chọn). Chỉ tạo khi đơn DELIVERED';

CREATE TABLE review_items (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    review_id BIGINT UNSIGNED NOT NULL,
    order_item_id BIGINT UNSIGNED NOT NULL,
    food_id BIGINT UNSIGNED NULL COMMENT 'Sao chép từ order_items để thống kê điểm theo món',
    rating TINYINT UNSIGNED NOT NULL,
    comment VARCHAR(1000) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_review_items_order_item UNIQUE (order_item_id),
    CONSTRAINT chk_review_items_rating CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT fk_review_items_review FOREIGN KEY (review_id) REFERENCES reviews(id) ON DELETE CASCADE,
    CONSTRAINT fk_review_items_order_item FOREIGN KEY (order_item_id) REFERENCES order_items(id) ON DELETE RESTRICT,
    CONSTRAINT fk_review_items_food FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE SET NULL,
    INDEX idx_review_items_review (review_id),
    INDEX idx_review_items_food (food_id)
) ENGINE=InnoDB COMMENT='Đánh giá từng món trong đơn';

DELIMITER $$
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
        SELECT shipper_id INTO v_shipper FROM deliveries WHERE order_id = NEW.order_id;
        IF v_shipper IS NULL OR v_shipper <> NEW.shipper_id THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REVIEW_SHIPPER_MISMATCH';
        END IF;
    END IF;
END$$
CREATE TRIGGER trg_review_items_bi_validate BEFORE INSERT ON review_items FOR EACH ROW
BEGIN
    DECLARE v_review_order BIGINT UNSIGNED;
    DECLARE v_item_order BIGINT UNSIGNED;
    DECLARE v_item_food BIGINT UNSIGNED;
    SELECT order_id INTO v_review_order FROM reviews WHERE id = NEW.review_id;
    SELECT order_id, food_id INTO v_item_order, v_item_food FROM order_items WHERE id = NEW.order_item_id;
    IF v_review_order IS NULL OR v_item_order IS NULL OR v_review_order <> v_item_order THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REVIEW_ITEM_ORDER_MISMATCH';
    END IF;
END$$
DELIMITER ;
