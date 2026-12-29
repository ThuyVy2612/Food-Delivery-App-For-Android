-- ============================================================
-- 002 - Restaurants, documents, categories, foods
-- ============================================================

CREATE TABLE restaurants (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(180) NOT NULL,
    description TEXT NULL,
    phone VARCHAR(20) NULL,
    email VARCHAR(190) NULL,
    logo_url VARCHAR(1000) NULL,
    cover_url VARCHAR(1000) NULL,
    address_line VARCHAR(255) NOT NULL,
    ward VARCHAR(120) NULL,
    district VARCHAR(120) NULL,
    city VARCHAR(120) NOT NULL,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    opening_time TIME NULL COMMENT 'Giờ mở cửa (giờ địa phương VN, không phải UTC)',
    closing_time TIME NULL COMMENT 'Giờ đóng cửa (giờ địa phương VN). closing < opening nghĩa là qua nửa đêm',
    min_order_amount DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Giá trị đơn tối thiểu (subtotal)',
    status ENUM('PENDING','ACTIVE','PAUSED','REJECTED','SUSPENDED') NOT NULL DEFAULT 'PENDING'
        COMMENT 'PENDING: chờ admin duyệt; ACTIVE: hoạt động; PAUSED: nhà hàng tạm nghỉ; REJECTED: bị từ chối duyệt; SUSPENDED: admin đình chỉ',
    status_reason VARCHAR(255) NULL,
    approved_by BIGINT UNSIGNED NULL,
    approved_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL,
    CONSTRAINT chk_restaurants_geo CHECK (
        (latitude IS NULL OR latitude BETWEEN -90 AND 90)
        AND (longitude IS NULL OR longitude BETWEEN -180 AND 180)),
    CONSTRAINT chk_restaurants_min_order CHECK (min_order_amount >= 0),
    CONSTRAINT fk_restaurants_approved_by FOREIGN KEY (approved_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_restaurants_status_city (status, city),
    INDEX idx_restaurants_name (name),
    INDEX idx_restaurants_deleted (deleted_at)
) ENGINE=InnoDB COMMENT='Nhà hàng/cửa hàng bán món ăn';

CREATE TABLE restaurant_members (
    restaurant_id BIGINT UNSIGNED NOT NULL,
    user_id BIGINT UNSIGNED NOT NULL,
    member_role ENUM('OWNER','MANAGER','STAFF') NOT NULL DEFAULT 'STAFF',
    status ENUM('ACTIVE','INACTIVE') NOT NULL DEFAULT 'ACTIVE',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (restaurant_id, user_id),
    CONSTRAINT fk_restaurant_members_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE,
    CONSTRAINT fk_restaurant_members_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_restaurant_members_user (user_id)
) ENGINE=InnoDB COMMENT='Nhân sự của nhà hàng: xác định user nào được quản lý nhà hàng nào';

CREATE TABLE restaurant_documents (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    restaurant_id BIGINT UNSIGNED NOT NULL,
    doc_type ENUM('BUSINESS_LICENSE','FOOD_SAFETY_CERTIFICATE','OWNER_ID_CARD','OTHER') NOT NULL,
    file_url VARCHAR(1000) NOT NULL COMMENT 'URL file hồ sơ trong kho lưu trữ riêng tư (không công khai)',
    status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
    reviewed_by BIGINT UNSIGNED NULL,
    reviewed_at DATETIME(3) NULL,
    review_note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_restaurant_documents_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE,
    CONSTRAINT fk_restaurant_documents_reviewer FOREIGN KEY (reviewed_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_restaurant_documents_restaurant (restaurant_id, doc_type),
    INDEX idx_restaurant_documents_status (status)
) ENGINE=InnoDB COMMENT='Hồ sơ pháp lý để admin duyệt đăng ký nhà hàng';

CREATE TABLE categories (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    restaurant_id BIGINT UNSIGNED NULL COMMENT 'NULL: danh mục hệ thống do Admin quản lý; có giá trị: danh mục riêng của nhà hàng',
    name VARCHAR(120) NOT NULL,
    description VARCHAR(500) NULL,
    image_url VARCHAR(1000) NULL,
    sort_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    scope_key BIGINT UNSIGNED GENERATED ALWAYS AS (IFNULL(restaurant_id, 0)) VIRTUAL
        COMMENT 'Cột sinh tự động để UNIQUE(name) theo phạm vi (NULL không tham gia UNIQUE)',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL,
    CONSTRAINT uk_categories_scope_name UNIQUE (scope_key, name),
    CONSTRAINT fk_categories_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    INDEX idx_categories_active_sort (is_active, sort_order),
    INDEX idx_categories_restaurant (restaurant_id)
) ENGINE=InnoDB COMMENT='Danh mục món: hệ thống (restaurant_id NULL) hoặc riêng của nhà hàng';

CREATE TABLE foods (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    restaurant_id BIGINT UNSIGNED NOT NULL,
    category_id BIGINT UNSIGNED NOT NULL,
    name VARCHAR(200) NOT NULL,
    description TEXT NULL,
    price DECIMAL(12,2) NOT NULL COMMENT 'Giá hiện tại (VND). Đơn hàng dùng snapshot ở order_items.unit_price',
    image_url VARCHAR(1000) NULL COMMENT 'Ảnh đại diện; ảnh bổ sung ở food_images',
    is_available BOOLEAN NOT NULL DEFAULT TRUE COMMENT 'Còn món/hết món - nhà hàng bật tắt hằng ngày',
    preparation_minutes SMALLINT UNSIGNED NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL COMMENT 'Xóa mềm (món đã có trong đơn không bao giờ bị xóa cứng)',
    CONSTRAINT chk_foods_price CHECK (price >= 0),
    CONSTRAINT fk_foods_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    CONSTRAINT fk_foods_category FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT,
    INDEX idx_foods_restaurant_available (restaurant_id, is_available, deleted_at),
    INDEX idx_foods_category_available (category_id, is_available),
    INDEX idx_foods_name (name)
) ENGINE=InnoDB COMMENT='Món ăn thuộc đúng 1 nhà hàng và 1 danh mục';

CREATE TABLE food_images (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    food_id BIGINT UNSIGNED NOT NULL,
    image_url VARCHAR(1000) NOT NULL,
    sort_order INT NOT NULL DEFAULT 0,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_food_images_food FOREIGN KEY (food_id) REFERENCES foods(id) ON DELETE CASCADE,
    INDEX idx_food_images_food_sort (food_id, sort_order)
) ENGINE=InnoDB COMMENT='Ảnh bổ sung của món ăn';

DELIMITER $$
CREATE TRIGGER trg_foods_bi_category_scope BEFORE INSERT ON foods FOR EACH ROW
BEGIN
    DECLARE v_cat_restaurant BIGINT UNSIGNED;
    SELECT restaurant_id INTO v_cat_restaurant FROM categories WHERE id = NEW.category_id;
    IF v_cat_restaurant IS NOT NULL AND v_cat_restaurant <> NEW.restaurant_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT';
    END IF;
END$$
CREATE TRIGGER trg_foods_bu_category_scope BEFORE UPDATE ON foods FOR EACH ROW
BEGIN
    DECLARE v_cat_restaurant BIGINT UNSIGNED;
    IF NEW.category_id <> OLD.category_id OR NEW.restaurant_id <> OLD.restaurant_id THEN
        SELECT restaurant_id INTO v_cat_restaurant FROM categories WHERE id = NEW.category_id;
        IF v_cat_restaurant IS NOT NULL AND v_cat_restaurant <> NEW.restaurant_id THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT';
        END IF;
    END IF;
END$$
DELIMITER ;
