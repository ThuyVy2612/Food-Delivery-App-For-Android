-- ============================================================
-- FEALEN DELIVERY - schema đầy đủ (TỰ SINH từ migrations/ bởi scripts/build_schema.sh - KHÔNG sửa tay)
-- MySQL 8.0+ | InnoDB | utf8mb4 | thời gian lưu UTC
-- Nạp bằng:  mysql -u root -p --default-character-set=utf8mb4 < schema.sql
-- (file dùng lệnh DELIMITER nên phải nạp bằng mysql client, không dán vào công cụ không hỗ trợ)
-- ============================================================
SET NAMES utf8mb4;
SET time_zone = '+00:00';
CREATE DATABASE IF NOT EXISTS fealen_delivery CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE fealen_delivery;

-- >>>>>>>> 001_identity_auth.sql
-- ============================================================
-- 001 - Identity, authorization, authentication, system settings
-- MySQL 8.0 | InnoDB | utf8mb4 | Mọi DATETIME lưu UTC
-- ============================================================

CREATE TABLE roles (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(40) NOT NULL COMMENT 'Mã role: CUSTOMER, RESTAURANT, SHIPPER, ADMIN',
    name VARCHAR(100) NOT NULL COMMENT 'Tên hiển thị tiếng Việt',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_roles_code UNIQUE (code)
) ENGINE=InnoDB COMMENT='Danh mục vai trò hệ thống';

CREATE TABLE users (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email VARCHAR(190) NULL,
    phone VARCHAR(20) NOT NULL COMMENT 'Chuẩn hóa chỉ gồm chữ số (có thể có + đầu). Dùng để đăng nhập',
    password_hash VARCHAR(255) NOT NULL COMMENT 'Hash Argon2id/bcrypt. Tuyệt đối không lưu plaintext',
    avatar_url VARCHAR(1000) NULL,
    status ENUM('PENDING','ACTIVE','LOCKED','DELETED') NOT NULL DEFAULT 'PENDING'
        COMMENT 'PENDING: chưa kích hoạt; ACTIVE: dùng được; LOCKED: bị admin khóa; DELETED: xóa mềm',
    status_reason VARCHAR(255) NULL COMMENT 'Lý do khóa/xóa do admin nhập',
    email_verified_at DATETIME(3) NULL,
    phone_verified_at DATETIME(3) NULL,
    failed_login_count SMALLINT UNSIGNED NOT NULL DEFAULT 0 COMMENT 'Số lần đăng nhập sai liên tiếp',
    locked_until DATETIME(3) NULL COMMENT 'Khóa tạm thời chống brute-force (khác LOCKED do admin)',
    last_login_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL COMMENT 'Xóa mềm. Số điện thoại/email vẫn bị giữ chỗ',
    CONSTRAINT uk_users_phone UNIQUE (phone),
    CONSTRAINT uk_users_email UNIQUE (email),
    CONSTRAINT chk_users_phone CHECK (phone REGEXP '^[+]?[0-9]{8,15}$'),
    INDEX idx_users_status (status),
    INDEX idx_users_deleted (deleted_at)
) ENGINE=InnoDB COMMENT='Tài khoản của mọi nhóm người dùng; vai trò nằm ở user_roles';

CREATE TABLE user_roles (
    user_id BIGINT UNSIGNED NOT NULL,
    role_id BIGINT UNSIGNED NOT NULL,
    assigned_by BIGINT UNSIGNED NULL COMMENT 'Admin thực hiện phân quyền',
    assigned_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    PRIMARY KEY (user_id, role_id),
    CONSTRAINT fk_user_roles_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_user_roles_role FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE RESTRICT,
    CONSTRAINT fk_user_roles_assigned_by FOREIGN KEY (assigned_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_user_roles_role (role_id)
) ENGINE=InnoDB COMMENT='Quan hệ N-N người dùng - vai trò';

CREATE TABLE refresh_tokens (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    family_id CHAR(36) NOT NULL COMMENT 'UUID chuỗi rotation. Phát hiện reuse -> thu hồi cả family',
    token_hash CHAR(64) NOT NULL COMMENT 'SHA-256 (hex) của refresh token ngẫu nhiên. Không lưu token gốc',
    device_name VARCHAR(150) NULL,
    ip_address VARCHAR(45) NULL,
    user_agent VARCHAR(255) NULL,
    expires_at DATETIME(3) NOT NULL,
    last_used_at DATETIME(3) NULL,
    revoked_at DATETIME(3) NULL,
    revoke_reason ENUM('ROTATED','LOGOUT','REUSE_DETECTED','ADMIN','PASSWORD_CHANGED') NULL,
    replaced_by_id BIGINT UNSIGNED NULL COMMENT 'Token mới sinh ra khi rotation',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_refresh_tokens_hash UNIQUE (token_hash),
    CONSTRAINT fk_refresh_tokens_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT fk_refresh_tokens_replaced FOREIGN KEY (replaced_by_id) REFERENCES refresh_tokens(id) ON DELETE SET NULL,
    INDEX idx_refresh_tokens_user (user_id),
    INDEX idx_refresh_tokens_family (family_id),
    INDEX idx_refresh_tokens_expiry (expires_at)
) ENGINE=InnoDB COMMENT='Refresh token rotation (access token JWT không lưu DB)';

CREATE TABLE verification_tokens (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    purpose ENUM('PASSWORD_RESET','EMAIL_VERIFY','PHONE_VERIFY') NOT NULL,
    token_hash CHAR(64) NOT NULL COMMENT 'SHA-256 của token/OTP; OTP ngắn phải kèm giới hạn attempt_count',
    attempt_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
    expires_at DATETIME(3) NOT NULL,
    consumed_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_verification_tokens_hash UNIQUE (token_hash),
    CONSTRAINT fk_verification_tokens_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_verification_tokens_user_purpose (user_id, purpose, expires_at)
) ENGINE=InnoDB COMMENT='Token quên mật khẩu / xác minh email / OTP điện thoại';

CREATE TABLE system_settings (
    setting_key VARCHAR(80) NOT NULL PRIMARY KEY,
    setting_value VARCHAR(500) NOT NULL,
    value_type ENUM('INT','DECIMAL','BOOL','STRING') NOT NULL,
    description VARCHAR(300) NULL,
    updated_by BIGINT UNSIGNED NULL,
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_system_settings_user FOREIGN KEY (updated_by) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB COMMENT='Tham số nghiệp vụ cấu hình được (phí ship, timeout...) - tránh hardcode';

-- >>>>>>>> 002_restaurants_catalog.sql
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

-- >>>>>>>> 003_customer.sql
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

-- >>>>>>>> 004_orders_promotions.sql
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

-- >>>>>>>> 005_delivery.sql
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

-- >>>>>>>> 006_payments.sql
-- ============================================================
-- 006 - Payments. KHÔNG lưu số thẻ, mật khẩu ngân hàng, API secret.
-- raw_response / payload chỉ chứa dữ liệu callback đã loại bỏ thông tin nhạy cảm.
-- ============================================================

CREATE TABLE payment_methods (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(30) NOT NULL COMMENT 'COD, MOMO, BANK_GATEWAY',
    name VARCHAR(100) NOT NULL,
    provider VARCHAR(50) NULL COMMENT 'Nhà cung cấp cổng (MOMO, ...). NULL với COD. Khóa bí mật nằm ở .env, KHÔNG ở DB',
    is_online BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    sort_order INT NOT NULL DEFAULT 0,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_payment_methods_code UNIQUE (code)
) ENGINE=InnoDB COMMENT='Danh mục phương thức thanh toán';

CREATE TABLE payments (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    order_id BIGINT UNSIGNED NOT NULL,
    method_id BIGINT UNSIGNED NOT NULL,
    amount DECIMAL(12,2) NOT NULL COMMENT 'Phải bằng orders.total_amount (trigger kiểm tra)',
    status ENUM('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')
        NOT NULL DEFAULT 'PENDING',
    refunded_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
    provider_order_code VARCHAR(120) NULL COMMENT 'Mã đơn gửi sang cổng thanh toán',
    collected_by BIGINT UNSIGNED NULL COMMENT 'COD: shipper thu tiền mặt',
    expires_at DATETIME(3) NULL COMMENT 'Hạn thanh toán online; quá hạn -> EXPIRED',
    paid_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_payments_order UNIQUE (order_id),
    CONSTRAINT uk_payments_provider_order UNIQUE (provider_order_code),
    CONSTRAINT chk_payments_amount CHECK (amount >= 0),
    CONSTRAINT chk_payments_refund CHECK (refunded_amount >= 0 AND refunded_amount <= amount),
    CONSTRAINT chk_payments_paid_at CHECK (
        status NOT IN ('PAID','PARTIALLY_REFUNDED','REFUNDED') OR paid_at IS NOT NULL),
    CONSTRAINT fk_payments_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE RESTRICT,
    CONSTRAINT fk_payments_method FOREIGN KEY (method_id) REFERENCES payment_methods(id) ON DELETE RESTRICT,
    CONSTRAINT fk_payments_collected_by FOREIGN KEY (collected_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_payments_status (status, created_at),
    INDEX idx_payments_pending_expiry (status, expires_at)
) ENGINE=InnoDB COMMENT='Thanh toán 1-1 với đơn (thử lại thanh toán = thêm payment_transactions, không tạo payments mới)';

CREATE TABLE payment_transactions (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    payment_id BIGINT UNSIGNED NOT NULL,
    type ENUM('CHARGE','REFUND') NOT NULL DEFAULT 'CHARGE',
    provider VARCHAR(50) NULL,
    request_reference VARCHAR(150) NOT NULL COMMENT 'Mã yêu cầu do Backend sinh (idempotency key gửi cổng thanh toán)',
    provider_transaction_id VARCHAR(150) NULL,
    amount DECIMAL(12,2) NOT NULL,
    status ENUM('INITIATED','SUCCESS','FAILED','EXPIRED','REVERSED') NOT NULL DEFAULT 'INITIATED',
    response_code VARCHAR(80) NULL,
    response_message VARCHAR(500) NULL,
    raw_response JSON NULL COMMENT 'Đã loại dữ liệu nhạy cảm/chữ ký',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_payment_tx_request UNIQUE (request_reference),
    CONSTRAINT uk_payment_tx_provider_tx UNIQUE (provider, provider_transaction_id, type),
    CONSTRAINT chk_payment_tx_amount CHECK (amount > 0),
    CONSTRAINT fk_payment_tx_payment FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE RESTRICT,
    INDEX idx_payment_tx_payment (payment_id, created_at)
) ENGINE=InnoDB COMMENT='Từng lần gọi cổng thanh toán (thu tiền/hoàn tiền)';

CREATE TABLE payment_webhook_events (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    provider VARCHAR(50) NOT NULL,
    event_id VARCHAR(150) NOT NULL COMMENT 'Mã giao dịch/sự kiện duy nhất do cổng gửi',
    request_reference VARCHAR(150) NULL,
    signature_valid BOOLEAN NOT NULL,
    process_status ENUM('RECEIVED','PROCESSED','IGNORED_DUPLICATE','REJECTED_BAD_SIGNATURE','FAILED')
        NOT NULL DEFAULT 'RECEIVED',
    payload JSON NULL COMMENT 'Đã loại dữ liệu nhạy cảm',
    error_message VARCHAR(500) NULL,
    dedupe_key VARCHAR(150) GENERATED ALWAYS AS (IF(signature_valid, event_id, NULL)) VIRTUAL
        COMMENT 'Chỉ sự kiện có chữ ký hợp lệ mới tham gia UNIQUE: kẻ tấn công không thể chặn callback thật bằng event_id giả',
    received_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    processed_at DATETIME(3) NULL,
    CONSTRAINT uk_webhook_provider_event UNIQUE (provider, dedupe_key),
    INDEX idx_webhook_request (request_reference),
    INDEX idx_webhook_received (received_at)
) ENGINE=InnoDB COMMENT='Nhật ký callback cổng thanh toán - nền tảng của idempotency';

DELIMITER $$
CREATE TRIGGER trg_payments_bi_amount BEFORE INSERT ON payments FOR EACH ROW
BEGIN
    DECLARE v_total DECIMAL(12,2);
    SELECT total_amount INTO v_total FROM orders WHERE id = NEW.order_id;
    IF v_total IS NULL OR v_total <> NEW.amount THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAYMENT_AMOUNT_MISMATCH';
    END IF;
END$$
CREATE TRIGGER trg_payments_bd_forbidden BEFORE DELETE ON payments FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAYMENT_HARD_DELETE_FORBIDDEN';
END$$
CREATE TRIGGER trg_payment_tx_bd_forbidden BEFORE DELETE ON payment_transactions FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAYMENT_HARD_DELETE_FORBIDDEN';
END$$
DELIMITER ;

-- >>>>>>>> 007_reviews.sql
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

-- >>>>>>>> 008_platform.sql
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

-- >>>>>>>> 009_otp_media_slots.sql
-- ============================================================
-- 009 - Hiện thực quyết định của chủ dự án (Phase 1.1)
--   D1  Shipper: v1 giới hạn 1 chuyến hoạt động, nhưng DB cho phép nâng giới hạn không cần đổi cấu trúc (slot)
--   D2  OTP qua Email: lưu OTP an toàn (HMAC + salt), hạn dùng, giới hạn thử, giới hạn gửi lại, trạng thái gửi
--   D3  Ảnh/hồ sơ trên Cloudinary hoặc Object Storage: MySQL chỉ lưu URL + metadata (bảng media_assets)
--   D5  Admin app riêng: phiên đăng nhập gắn với ứng dụng (client_app) để cô lập RBAC theo app
-- Migration chỉ THÊM/THAY THẾ ràng buộc; không xóa dữ liệu nghiệp vụ.
-- ============================================================

-- ---------------------------------------------------------------
-- D1. Shipper "slot": giới hạn đồng thời cấu hình được theo từng shipper
-- ---------------------------------------------------------------
ALTER TABLE shipper_profiles
    ADD COLUMN max_concurrent_deliveries TINYINT UNSIGNED NOT NULL DEFAULT 1
        COMMENT 'Số chuyến hoạt động tối đa cùng lúc. v1 = 1 cho mọi shipper; nâng lên N để cho giao ghép, không cần đổi schema'
        AFTER vehicle_plate,
    ADD CONSTRAINT chk_shipper_profiles_max_concurrent CHECK (max_concurrent_deliveries BETWEEN 1 AND 10);

-- Thay UNIQUE cứng "1 chuyến/shipper" bằng UNIQUE theo (shipper, slot)
ALTER TABLE deliveries DROP INDEX uk_deliveries_active_shipper, DROP COLUMN active_shipper_key;

ALTER TABLE deliveries
    ADD COLUMN slot_no TINYINT UNSIGNED NULL
        COMMENT 'Ô (slot) mà chuyến đang chiếm của shipper, 1..max_concurrent_deliveries. NULL khi chưa nhận hoặc đã kết thúc (DELIVERED/FAILED/CANCELLED) = giải phóng ô'
        AFTER shipper_id;

-- Dữ liệu cũ: mọi chuyến đang hoạt động chiếm ô số 1 (đúng quy tắc v1 trước đó)
UPDATE deliveries SET slot_no = 1 WHERE status IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING');

ALTER TABLE deliveries
    ADD CONSTRAINT uk_deliveries_shipper_slot UNIQUE (shipper_id, slot_no),
    ADD CONSTRAINT chk_deliveries_slot_matches_status CHECK (
        (status IN ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING')) = (slot_no IS NOT NULL)),
    ADD CONSTRAINT chk_deliveries_slot_range CHECK (slot_no IS NULL OR slot_no BETWEEN 1 AND 10);

DELIMITER $$
CREATE TRIGGER trg_deliveries_bi_slot BEFORE INSERT ON deliveries FOR EACH ROW
BEGIN
    DECLARE v_max TINYINT UNSIGNED;
    IF NEW.slot_no IS NOT NULL THEN
        SELECT max_concurrent_deliveries INTO v_max FROM shipper_profiles WHERE user_id = NEW.shipper_id;
        IF v_max IS NOT NULL AND NEW.slot_no > v_max THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT';
        END IF;
    END IF;
END$$
CREATE TRIGGER trg_deliveries_bu_slot BEFORE UPDATE ON deliveries FOR EACH ROW
BEGIN
    DECLARE v_max TINYINT UNSIGNED;
    IF NEW.slot_no IS NOT NULL AND NOT (NEW.slot_no <=> OLD.slot_no AND NEW.shipper_id <=> OLD.shipper_id) THEN
        SELECT max_concurrent_deliveries INTO v_max FROM shipper_profiles WHERE user_id = NEW.shipper_id;
        IF v_max IS NOT NULL AND NEW.slot_no > v_max THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT';
        END IF;
    END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------
-- D2. OTP qua Email (bảng verification_tokens được nâng cấp)
-- ---------------------------------------------------------------
ALTER TABLE verification_tokens DROP INDEX uk_verification_tokens_hash;

ALTER TABLE verification_tokens
    CHANGE COLUMN token_hash code_hash CHAR(64) NOT NULL
        COMMENT 'HMAC-SHA256 (hex) của (salt|user_id|purpose|mã OTP) với khóa bí mật phía server. KHÔNG lưu OTP; không dùng SHA-256 trần vì OTP 6 số dò ngược được ngay',
    ADD COLUMN code_salt CHAR(32) NOT NULL COMMENT 'Muối ngẫu nhiên 16 byte (hex) riêng từng lần gửi' AFTER code_hash,
    ADD COLUMN target_email VARCHAR(190) NOT NULL COMMENT 'Email nhận OTP tại thời điểm gửi (snapshot; đổi email sau đó không làm OTP cũ gửi nhầm)' AFTER purpose,
    ADD COLUMN max_attempts TINYINT UNSIGNED NOT NULL DEFAULT 5 COMMENT 'Số lần nhập sai tối đa (snapshot từ system_settings otp.max_attempts)' AFTER attempt_count,
    ADD COLUMN send_status ENUM('PENDING','SENT','FAILED') NOT NULL DEFAULT 'PENDING' COMMENT 'Kết quả gửi email: PENDING chờ gửi; SENT đã gửi; FAILED lỗi nhà cung cấp email' AFTER expires_at,
    ADD COLUMN sent_at DATETIME(3) NULL AFTER send_status,
    ADD COLUMN send_error VARCHAR(300) NULL COMMENT 'Lý do gửi lỗi (không chứa OTP)' AFTER sent_at,
    ADD COLUMN invalidated_at DATETIME(3) NULL COMMENT 'Bị thay thế (gửi lại) hoặc bị hủy; khác consumed_at (đã dùng thành công)' AFTER consumed_at,
    ADD COLUMN requested_ip VARCHAR(45) NULL AFTER invalidated_at;

-- Mã cũ (trước migration này) chưa từng được Backend sử dụng: thu hồi để không vi phạm ràng buộc "1 mã đang hiệu lực"
UPDATE verification_tokens SET invalidated_at = UTC_TIMESTAMP(3) WHERE consumed_at IS NULL AND invalidated_at IS NULL;

ALTER TABLE verification_tokens
    ADD COLUMN active_otp_key VARCHAR(40) GENERATED ALWAYS AS
        (IF(consumed_at IS NULL AND invalidated_at IS NULL, CONCAT(user_id, ':', purpose), NULL)) VIRTUAL
        COMMENT 'UNIQUE: mỗi (user, mục đích) tối đa 1 mã đang hiệu lực. Gửi lại = vô hiệu mã cũ rồi tạo mã mới trong cùng transaction',
    ADD CONSTRAINT uk_verification_tokens_active UNIQUE (active_otp_key),
    ADD CONSTRAINT chk_verification_tokens_attempts CHECK (max_attempts BETWEEN 1 AND 10 AND attempt_count <= max_attempts),
    ADD CONSTRAINT chk_verification_tokens_expiry CHECK (expires_at > created_at),
    ADD CONSTRAINT chk_verification_tokens_sent CHECK (send_status <> 'SENT' OR sent_at IS NOT NULL),
    ADD INDEX idx_verification_tokens_rate (user_id, purpose, created_at);

ALTER TABLE verification_tokens COMMENT='OTP gửi qua Email (quên mật khẩu / xác minh email). Lưu HMAC, có hạn, giới hạn thử và gửi lại';

-- ---------------------------------------------------------------
-- D3. Metadata file (Cloudinary / Object Storage). MySQL KHÔNG lưu nội dung file.
-- ---------------------------------------------------------------
CREATE TABLE media_assets (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    owner_user_id BIGINT UNSIGNED NULL COMMENT 'Người tải lên',
    provider ENUM('CLOUDINARY','OBJECT_STORAGE','EXTERNAL') NOT NULL
        COMMENT 'EXTERNAL: URL không do hệ thống quản lý (dữ liệu demo/di trú), không bao giờ bị hệ thống xóa trên nhà cung cấp',
    purpose ENUM('USER_AVATAR','RESTAURANT_LOGO','RESTAURANT_COVER','CATEGORY_IMAGE','FOOD_IMAGE',
                 'RESTAURANT_DOCUMENT','SHIPPER_DOCUMENT','OTHER') NOT NULL,
    visibility ENUM('PUBLIC','PRIVATE') NOT NULL
        COMMENT 'PUBLIC: ảnh hiển thị công khai qua CDN. PRIVATE: hồ sơ pháp lý, chỉ truy cập bằng URL ký có thời hạn',
    storage_key VARCHAR(500) NOT NULL COMMENT 'Cloudinary public_id hoặc object key',
    bucket VARCHAR(120) NULL COMMENT 'Tên bucket/cloud (không phải bí mật). Khóa API nằm ở .env của server',
    url VARCHAR(1000) NULL COMMENT 'URL công khai/CDN. NULL với PRIVATE (dùng URL ký sinh theo yêu cầu)',
    original_filename VARCHAR(255) NULL,
    mime_type VARCHAR(100) NOT NULL,
    size_bytes BIGINT UNSIGNED NOT NULL,
    width INT UNSIGNED NULL,
    height INT UNSIGNED NULL,
    checksum_sha256 CHAR(64) NULL COMMENT 'Phát hiện trùng/hỏng file',
    status ENUM('PENDING','READY','DELETED') NOT NULL DEFAULT 'PENDING'
        COMMENT 'PENDING: đã xin quyền tải lên, chưa xác nhận; READY: dùng được; DELETED: đã xóa mềm (job dọn file trên nhà cung cấp)',
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    deleted_at DATETIME(3) NULL,
    CONSTRAINT uk_media_assets_provider_key UNIQUE (provider, storage_key),
    CONSTRAINT chk_media_assets_size CHECK (size_bytes > 0),
    CONSTRAINT chk_media_assets_public_url CHECK (status <> 'READY' OR visibility = 'PRIVATE' OR url IS NOT NULL),
    CONSTRAINT chk_media_assets_dims CHECK ((width IS NULL OR width > 0) AND (height IS NULL OR height > 0)),
    CONSTRAINT fk_media_assets_owner FOREIGN KEY (owner_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_media_assets_owner (owner_user_id, purpose),
    INDEX idx_media_assets_cleanup (status, created_at)
) ENGINE=InnoDB COMMENT='Metadata file lưu ở Cloudinary/Object Storage; job dọn các bản ghi PENDING quá hạn và DELETED';

ALTER TABLE users
    ADD COLUMN avatar_asset_id BIGINT UNSIGNED NULL COMMENT 'Ảnh đại diện (metadata ở media_assets)' AFTER avatar_url,
    ADD CONSTRAINT fk_users_avatar_asset FOREIGN KEY (avatar_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL;
ALTER TABLE restaurants
    ADD COLUMN logo_asset_id BIGINT UNSIGNED NULL AFTER logo_url,
    ADD COLUMN cover_asset_id BIGINT UNSIGNED NULL AFTER cover_url,
    ADD CONSTRAINT fk_restaurants_logo_asset FOREIGN KEY (logo_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL,
    ADD CONSTRAINT fk_restaurants_cover_asset FOREIGN KEY (cover_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL;
ALTER TABLE categories
    ADD COLUMN image_asset_id BIGINT UNSIGNED NULL AFTER image_url,
    ADD CONSTRAINT fk_categories_image_asset FOREIGN KEY (image_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL;
ALTER TABLE foods
    ADD COLUMN image_asset_id BIGINT UNSIGNED NULL AFTER image_url,
    ADD CONSTRAINT fk_foods_image_asset FOREIGN KEY (image_asset_id) REFERENCES media_assets(id) ON DELETE SET NULL;
ALTER TABLE food_images
    ADD COLUMN asset_id BIGINT UNSIGNED NULL AFTER image_url,
    ADD CONSTRAINT fk_food_images_asset FOREIGN KEY (asset_id) REFERENCES media_assets(id) ON DELETE SET NULL;
ALTER TABLE restaurant_documents
    ADD COLUMN asset_id BIGINT UNSIGNED NULL COMMENT 'Hồ sơ PHẢI là asset PRIVATE (trigger kiểm tra)' AFTER file_url,
    ADD CONSTRAINT fk_restaurant_documents_asset FOREIGN KEY (asset_id) REFERENCES media_assets(id) ON DELETE RESTRICT;
ALTER TABLE shipper_documents
    ADD COLUMN asset_id BIGINT UNSIGNED NULL COMMENT 'Hồ sơ PHẢI là asset PRIVATE (trigger kiểm tra)' AFTER file_url,
    ADD CONSTRAINT fk_shipper_documents_asset FOREIGN KEY (asset_id) REFERENCES media_assets(id) ON DELETE RESTRICT;

DELIMITER $$
CREATE TRIGGER trg_restaurant_documents_bi_private BEFORE INSERT ON restaurant_documents FOR EACH ROW
BEGIN
    DECLARE v_vis VARCHAR(10);
    IF NEW.asset_id IS NOT NULL THEN
        SELECT visibility INTO v_vis FROM media_assets WHERE id = NEW.asset_id;
        IF v_vis <> 'PRIVATE' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DOCUMENT_ASSET_MUST_BE_PRIVATE'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_restaurant_documents_bu_private BEFORE UPDATE ON restaurant_documents FOR EACH ROW
BEGIN
    DECLARE v_vis VARCHAR(10);
    IF NEW.asset_id IS NOT NULL AND NOT (NEW.asset_id <=> OLD.asset_id) THEN
        SELECT visibility INTO v_vis FROM media_assets WHERE id = NEW.asset_id;
        IF v_vis <> 'PRIVATE' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DOCUMENT_ASSET_MUST_BE_PRIVATE'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_shipper_documents_bi_private BEFORE INSERT ON shipper_documents FOR EACH ROW
BEGIN
    DECLARE v_vis VARCHAR(10);
    IF NEW.asset_id IS NOT NULL THEN
        SELECT visibility INTO v_vis FROM media_assets WHERE id = NEW.asset_id;
        IF v_vis <> 'PRIVATE' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DOCUMENT_ASSET_MUST_BE_PRIVATE'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_shipper_documents_bu_private BEFORE UPDATE ON shipper_documents FOR EACH ROW
BEGIN
    DECLARE v_vis VARCHAR(10);
    IF NEW.asset_id IS NOT NULL AND NOT (NEW.asset_id <=> OLD.asset_id) THEN
        SELECT visibility INTO v_vis FROM media_assets WHERE id = NEW.asset_id;
        IF v_vis <> 'PRIVATE' THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DOCUMENT_ASSET_MUST_BE_PRIVATE'; END IF;
    END IF;
END$$
-- Không cho "công khai hóa" một file đang là hồ sơ pháp lý
CREATE TRIGGER trg_media_assets_bu_visibility BEFORE UPDATE ON media_assets FOR EACH ROW
BEGIN
    IF OLD.visibility = 'PRIVATE' AND NEW.visibility = 'PUBLIC' AND (
        EXISTS (SELECT 1 FROM restaurant_documents WHERE asset_id = OLD.id)
        OR EXISTS (SELECT 1 FROM shipper_documents WHERE asset_id = OLD.id)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'DOCUMENT_ASSET_MUST_BE_PRIVATE';
    END IF;
END$$
DELIMITER ;

-- ---------------------------------------------------------------
-- D5. Phiên đăng nhập gắn với ứng dụng (4 app, RBAC riêng cho Admin app)
-- ---------------------------------------------------------------
ALTER TABLE refresh_tokens
    ADD COLUMN client_app ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN') NOT NULL
        COMMENT 'Ứng dụng đã đăng nhập. Refresh token chỉ dùng được cho đúng app; thu hồi phiên theo app. (Hàng cũ nếu có được gán CUSTOMER)'
        AFTER family_id,
    ADD INDEX idx_refresh_tokens_user_app (user_id, client_app);

-- >>>>>>>> 010_email_rbac.sql
-- ============================================================
-- 010 - Email bắt buộc + phân cấp Admin (RBAC theo quyền)
--   N2: email bắt buộc khi đăng ký; OTP email cho xác minh email, quên mật khẩu, đổi email, thao tác nhạy cảm
--   N6: SUPER_ADMIN, ADMIN_OPERATIONS, ADMIN_FINANCE; không đăng ký Admin công khai; bảo vệ Super Admin cuối cùng
-- LƯU Ý: câu lệnh đầu tiên sẽ LỖI (an toàn, chưa đổi gì) nếu còn tài khoản không có email: hãy bổ sung email trước.
-- ============================================================

ALTER TABLE users MODIFY COLUMN email VARCHAR(190) NOT NULL
    COMMENT 'Bắt buộc khi đăng ký. OTP email là kênh xác thực/khôi phục duy nhất; xác minh (email_verified_at) bắt buộc trước khi đặt hàng';

ALTER TABLE verification_tokens MODIFY COLUMN purpose
    ENUM('PASSWORD_RESET','EMAIL_VERIFY','PHONE_VERIFY','EMAIL_CHANGE','SENSITIVE_ACTION') NOT NULL
    COMMENT 'PASSWORD_RESET: quên mật khẩu; EMAIL_VERIFY: xác minh email; EMAIL_CHANGE: xác nhận email mới (target_email); SENSITIVE_ACTION: xác thực lại thao tác nhạy cảm; PHONE_VERIFY: dự phòng, v1 không dùng';

-- ---------- Vai trò Admin ----------
UPDATE roles SET code = 'SUPER_ADMIN', name = 'Siêu quản trị viên' WHERE code = 'ADMIN';
INSERT IGNORE INTO roles (id, code, name) VALUES (5, 'ADMIN_OPERATIONS', 'Quản trị vận hành'), (6, 'ADMIN_FINANCE', 'Quản trị tài chính');

CREATE TABLE permissions (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(60) NOT NULL COMMENT 'Mã quyền, vd REFUND_APPROVE',
    module VARCHAR(40) NOT NULL,
    description VARCHAR(300) NOT NULL,
    CONSTRAINT uk_permissions_code UNIQUE (code)
) ENGINE=InnoDB COMMENT='Danh mục quyền chi tiết của nhóm Admin (RBAC)';

CREATE TABLE role_permissions (
    role_id BIGINT UNSIGNED NOT NULL,
    permission_id BIGINT UNSIGNED NOT NULL,
    PRIMARY KEY (role_id, permission_id),
    CONSTRAINT fk_role_permissions_role FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE RESTRICT,
    CONSTRAINT fk_role_permissions_permission FOREIGN KEY (permission_id) REFERENCES permissions(id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='Quyền của từng vai trò. Backend kiểm quyền theo bảng này; ma trận sinh tự động ở docs/requirements/admin-rbac-matrix.md';

CREATE TABLE system_counters (
    counter_key VARCHAR(60) NOT NULL PRIMARY KEY,
    counter_value BIGINT NOT NULL,
    description VARCHAR(300) NULL,
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB COMMENT='Bộ đếm do trigger duy trì để kiểm tra bất biến an toàn khi đồng thời (khóa dòng đếm); có test đối chiếu số thực';
INSERT INTO system_counters (counter_key, counter_value, description)
SELECT 'ACTIVE_SUPER_ADMINS', COUNT(*), 'Số tài khoản SUPER_ADMIN đang ACTIVE (luôn >= 1 khi đã có Super Admin)'
FROM user_roles ur JOIN roles r ON r.id = ur.role_id JOIN users u ON u.id = ur.user_id
WHERE r.code = 'SUPER_ADMIN' AND u.status = 'ACTIVE' AND u.deleted_at IS NULL;

DELIMITER $$
-- Chỉ SUPER_ADMIN được gán vai trò Admin. assigned_by NULL = khởi tạo bằng CLI/seed bảo mật (Backend không bao giờ ghi NULL cho vai trò Admin).
CREATE TRIGGER trg_user_roles_bi_admin_assigner BEFORE INSERT ON user_roles FOR EACH ROW
BEGIN
    DECLARE v_code VARCHAR(40);
    SELECT code INTO v_code FROM roles WHERE id = NEW.role_id;
    IF v_code IN ('SUPER_ADMIN','ADMIN_OPERATIONS','ADMIN_FINANCE') AND NEW.assigned_by IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                       WHERE ur.user_id = NEW.assigned_by AND r.code = 'SUPER_ADMIN') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ADMIN_ROLE_REQUIRES_SUPER_ADMIN_ASSIGNER';
        END IF;
    END IF;
END$$

-- Luôn còn ít nhất 1 SUPER_ADMIN đang hoạt động.
-- MySQL không cho trigger khóa-đọc chính bảng đang bị sửa, nên dùng bộ đếm ở bảng riêng: khóa dòng đếm (FOR UPDATE) rồi kiểm tra.
-- Hai Super Admin cùng gỡ quyền của nhau: người thứ hai phải đợi, rồi thấy bộ đếm = 1 và bị chặn.
CREATE TRIGGER trg_user_roles_bd_last_super BEFORE DELETE ON user_roles FOR EACH ROW
BEGIN
    DECLARE v_count BIGINT;
    IF EXISTS (SELECT 1 FROM roles r JOIN users u ON u.id = OLD.user_id
                WHERE r.id = OLD.role_id AND r.code = 'SUPER_ADMIN' AND u.status = 'ACTIVE' AND u.deleted_at IS NULL) THEN
        SELECT counter_value INTO v_count FROM system_counters WHERE counter_key = 'ACTIVE_SUPER_ADMINS' FOR UPDATE;
        IF v_count <= 1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LAST_SUPER_ADMIN_PROTECTED'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_user_roles_ad_super_count AFTER DELETE ON user_roles FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM roles r JOIN users u ON u.id = OLD.user_id
                WHERE r.id = OLD.role_id AND r.code = 'SUPER_ADMIN' AND u.status = 'ACTIVE' AND u.deleted_at IS NULL) THEN
        UPDATE system_counters SET counter_value = counter_value - 1 WHERE counter_key = 'ACTIVE_SUPER_ADMINS';
    END IF;
END$$
CREATE TRIGGER trg_user_roles_ai_super_count AFTER INSERT ON user_roles FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM roles r JOIN users u ON u.id = NEW.user_id
                WHERE r.id = NEW.role_id AND r.code = 'SUPER_ADMIN' AND u.status = 'ACTIVE' AND u.deleted_at IS NULL) THEN
        UPDATE system_counters SET counter_value = counter_value + 1 WHERE counter_key = 'ACTIVE_SUPER_ADMINS';
    END IF;
END$$

CREATE TRIGGER trg_users_bu_last_super BEFORE UPDATE ON users FOR EACH ROW
BEGIN
    DECLARE v_count BIGINT;
    IF OLD.status = 'ACTIVE' AND OLD.deleted_at IS NULL AND (NEW.status <> 'ACTIVE' OR NEW.deleted_at IS NOT NULL)
       AND EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = OLD.id AND r.code = 'SUPER_ADMIN') THEN
        SELECT counter_value INTO v_count FROM system_counters WHERE counter_key = 'ACTIVE_SUPER_ADMINS' FOR UPDATE;
        IF v_count <= 1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LAST_SUPER_ADMIN_PROTECTED'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_users_au_super_count AFTER UPDATE ON users FOR EACH ROW
BEGIN
    DECLARE v_delta INT;
    SET v_delta = (NEW.status = 'ACTIVE' AND NEW.deleted_at IS NULL) - (OLD.status = 'ACTIVE' AND OLD.deleted_at IS NULL);
    IF v_delta <> 0 AND EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = NEW.id AND r.code = 'SUPER_ADMIN') THEN
        UPDATE system_counters SET counter_value = counter_value + v_delta WHERE counter_key = 'ACTIVE_SUPER_ADMINS';
    END IF;
END$$

CREATE TRIGGER trg_users_bd_last_super BEFORE DELETE ON users FOR EACH ROW
BEGIN
    DECLARE v_count BIGINT;
    IF OLD.status = 'ACTIVE' AND OLD.deleted_at IS NULL
       AND EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = OLD.id AND r.code = 'SUPER_ADMIN') THEN
        SELECT counter_value INTO v_count FROM system_counters WHERE counter_key = 'ACTIVE_SUPER_ADMINS' FOR UPDATE;
        IF v_count <= 1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'LAST_SUPER_ADMIN_PROTECTED'; END IF;
    END IF;
END$$
CREATE TRIGGER trg_users_ad_super_count AFTER DELETE ON users FOR EACH ROW
BEGIN
    IF OLD.status = 'ACTIVE' AND OLD.deleted_at IS NULL
       AND EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = OLD.id AND r.code = 'SUPER_ADMIN') THEN
        UPDATE system_counters SET counter_value = counter_value - 1 WHERE counter_key = 'ACTIVE_SUPER_ADMINS';
    END IF;
END$$
DELIMITER ;

-- >>>>>>>> 011_fees_commission.sql
-- ============================================================
-- 011 - Cấu hình phí giao hàng / hoa hồng (có phiên bản) + snapshot tiền vào đơn hàng
--   Quyết định A3: phí giao 15.000đ cố định; shipper 100% phí giao; nền tảng 10% hoa hồng trên tiền món; nhà hàng 90%.
--   Đây là cấu hình MVP/kiểm thử, KHÔNG phải giá cố định: đổi bằng cách tạo phiên bản mới, không hardcode ở Android.
-- ============================================================

CREATE TABLE fee_configs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(120) NOT NULL,
    restaurant_id BIGINT UNSIGNED NULL COMMENT 'NULL: áp dụng toàn hệ thống; có giá trị: cấu hình riêng (ghi đè) cho nhà hàng đó',
    formula_code VARCHAR(40) NOT NULL DEFAULT 'FLAT_FEE_PERCENT_COMMISSION'
        COMMENT 'Mã công thức; Backend chọn bộ tính (FeeCalculator) theo mã này. Thêm công thức mới = thêm mã + cài đặt, không đổi schema',
    delivery_fee_flat DECIMAL(12,2) NOT NULL COMMENT 'Phí giao hàng cố định (VND)',
    delivery_fee_per_km DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Dự phòng cho công thức tính theo km (v1 = 0)',
    free_distance_km DECIMAL(6,2) NOT NULL DEFAULT 0 COMMENT 'Dự phòng: quãng đường đã gồm trong phí (v1 = 0)',
    shipper_share_rate DECIMAL(5,4) NOT NULL DEFAULT 1.0000 COMMENT 'Tỷ lệ phí giao hàng chuyển cho shipper (1.0000 = 100%)',
    platform_commission_rate DECIMAL(5,4) NOT NULL COMMENT 'Hoa hồng nền tảng trên tiền món ăn (subtotal), 0.1000 = 10%',
    status ENUM('DRAFT','ACTIVE','ARCHIVED') NOT NULL DEFAULT 'DRAFT'
        COMMENT 'DRAFT chỉnh sửa được; ACTIVE đang áp dụng (bất biến); ARCHIVED đã thay thế (bất biến)',
    effective_from DATETIME(3) NOT NULL,
    effective_to DATETIME(3) NULL,
    note VARCHAR(500) NULL,
    created_by BIGINT UNSIGNED NULL,
    activated_by BIGINT UNSIGNED NULL,
    activated_at DATETIME(3) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    active_scope_key BIGINT UNSIGNED GENERATED ALWAYS AS (IF(status = 'ACTIVE', IFNULL(restaurant_id, 0), NULL)) VIRTUAL
        COMMENT 'UNIQUE: mỗi phạm vi (toàn hệ thống hoặc 1 nhà hàng) chỉ có 1 cấu hình ACTIVE',
    CONSTRAINT uk_fee_configs_active_scope UNIQUE (active_scope_key),
    CONSTRAINT chk_fee_configs_amounts CHECK (delivery_fee_flat >= 0 AND delivery_fee_per_km >= 0 AND free_distance_km >= 0),
    CONSTRAINT chk_fee_configs_rates CHECK (shipper_share_rate BETWEEN 0 AND 1 AND platform_commission_rate BETWEEN 0 AND 1),
    CONSTRAINT chk_fee_configs_period CHECK (effective_to IS NULL OR effective_to > effective_from),
    CONSTRAINT fk_fee_configs_restaurant FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE RESTRICT,
    CONSTRAINT fk_fee_configs_created_by FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL,
    CONSTRAINT fk_fee_configs_activated_by FOREIGN KEY (activated_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_fee_configs_lookup (status, restaurant_id, effective_from)
) ENGINE=InnoDB COMMENT='Cấu hình phí/hoa hồng có phiên bản. Đổi công thức = tạo bản mới, kích hoạt, lưu trữ bản cũ; đơn cũ giữ snapshot';

-- ---------- Snapshot tiền vào đơn hàng ----------
ALTER TABLE orders
    ADD COLUMN fee_config_id BIGINT UNSIGNED NULL COMMENT 'Cấu hình phí đã dùng khi tính đơn (NULL: đơn cũ trước khi có cấu hình)' AFTER coupon_id,
    ADD COLUMN fee_formula_code VARCHAR(40) NULL AFTER fee_config_id,
    ADD COLUMN platform_commission_rate DECIMAL(5,4) NOT NULL DEFAULT 0 COMMENT 'Snapshot tỷ lệ hoa hồng' AFTER total_amount,
    ADD COLUMN platform_commission DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Hoa hồng nền tảng thu trên tiền món (snapshot)' AFTER platform_commission_rate,
    ADD COLUMN restaurant_payout DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Số tiền nhà hàng được nhận = subtotal - platform_commission (snapshot)' AFTER platform_commission,
    ADD COLUMN shipper_share_rate DECIMAL(5,4) NOT NULL DEFAULT 1 COMMENT 'Snapshot tỷ lệ phí giao chuyển cho shipper' AFTER restaurant_payout,
    ADD COLUMN shipper_payout DECIMAL(12,2) NOT NULL DEFAULT 0 COMMENT 'Số tiền shipper được nhận (snapshot)' AFTER shipper_share_rate,
    ADD COLUMN distance_km DECIMAL(6,2) NULL COMMENT 'Khoảng cách ước lượng nhà hàng - khách (snapshot)' AFTER delivery_longitude,
    ADD COLUMN distance_source ENUM('HAVERSINE','OSRM') NULL COMMENT 'Cách tính khoảng cách: HAVERSINE (đường chim bay) hoặc OSRM (tuyến thực tế, tương lai)' AFTER distance_km,
    ADD CONSTRAINT fk_orders_fee_config FOREIGN KEY (fee_config_id) REFERENCES fee_configs(id) ON DELETE RESTRICT;

-- Đơn cũ (trước chính sách hoa hồng): không thu hoa hồng, shipper nhận toàn bộ phí giao
UPDATE orders SET restaurant_payout = subtotal, shipper_payout = delivery_fee, shipper_share_rate = 1, platform_commission_rate = 0, platform_commission = 0;

ALTER TABLE orders
    ALTER COLUMN platform_commission_rate DROP DEFAULT,
    ALTER COLUMN platform_commission DROP DEFAULT,
    ALTER COLUMN restaurant_payout DROP DEFAULT,
    ALTER COLUMN shipper_share_rate DROP DEFAULT,
    ALTER COLUMN shipper_payout DROP DEFAULT,
    ADD CONSTRAINT chk_orders_rates CHECK (platform_commission_rate BETWEEN 0 AND 1 AND shipper_share_rate BETWEEN 0 AND 1),
    ADD CONSTRAINT chk_orders_commission CHECK (
        platform_commission BETWEEN 0 AND subtotal AND restaurant_payout = subtotal - platform_commission
        AND ABS(platform_commission - subtotal * platform_commission_rate) < 1),
    ADD CONSTRAINT chk_orders_shipper_payout CHECK (
        shipper_payout BETWEEN 0 AND delivery_fee AND ABS(shipper_payout - delivery_fee * shipper_share_rate) < 1);

-- Cấu hình phí chuyển từ system_settings sang fee_configs (tránh hai nguồn sự thật)
DELETE FROM system_settings WHERE setting_key IN ('delivery.base_fee','delivery.base_distance_km','delivery.per_km_fee','delivery.shipper_earning_rate');

DELIMITER $$
-- Cấu hình ACTIVE/ARCHIVED bất biến: muốn đổi phải tạo phiên bản mới
CREATE TRIGGER trg_fee_configs_bu_immutable BEFORE UPDATE ON fee_configs FOR EACH ROW
BEGIN
    IF OLD.status IN ('ACTIVE','ARCHIVED') AND NOT (
        NEW.delivery_fee_flat <=> OLD.delivery_fee_flat AND NEW.delivery_fee_per_km <=> OLD.delivery_fee_per_km
        AND NEW.free_distance_km <=> OLD.free_distance_km AND NEW.shipper_share_rate <=> OLD.shipper_share_rate
        AND NEW.platform_commission_rate <=> OLD.platform_commission_rate AND NEW.formula_code <=> OLD.formula_code
        AND NEW.restaurant_id <=> OLD.restaurant_id AND NEW.effective_from <=> OLD.effective_from) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FEE_CONFIG_IMMUTABLE';
    END IF;
    IF (OLD.status = 'ARCHIVED' AND NEW.status <> 'ARCHIVED') OR (OLD.status = 'ACTIVE' AND NEW.status = 'DRAFT') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FEE_CONFIG_IMMUTABLE';
    END IF;
END$$
-- Snapshot tiền của đơn bất biến (tách trigger riêng để không phụ thuộc trigger máy trạng thái)
CREATE TRIGGER trg_orders_bu_fee_snapshot BEFORE UPDATE ON orders FOR EACH ROW
BEGIN
    IF NOT (NEW.fee_config_id <=> OLD.fee_config_id AND NEW.fee_formula_code <=> OLD.fee_formula_code
            AND NEW.platform_commission_rate <=> OLD.platform_commission_rate AND NEW.platform_commission <=> OLD.platform_commission
            AND NEW.restaurant_payout <=> OLD.restaurant_payout AND NEW.shipper_share_rate <=> OLD.shipper_share_rate
            AND NEW.shipper_payout <=> OLD.shipper_payout AND NEW.distance_km <=> OLD.distance_km
            AND NEW.distance_source <=> OLD.distance_source) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_FINANCIALS_IMMUTABLE';
    END IF;
END$$
DELIMITER ;

-- ---------- Views tài chính ----------
CREATE OR REPLACE VIEW v_restaurant_daily_revenue AS
SELECT restaurant_id,
       DATE(CONVERT_TZ(completed_at, '+00:00', '+07:00')) AS report_date,
       COUNT(*) AS orders_count,
       SUM(subtotal) AS gross_food_revenue,
       SUM(discount_amount) AS discount_total,
       SUM(platform_commission) AS platform_commission_total,
       SUM(restaurant_payout) AS restaurant_payout_total
FROM orders WHERE status = 'DELIVERED' GROUP BY restaurant_id, report_date;

CREATE VIEW v_platform_daily_revenue AS
SELECT DATE(CONVERT_TZ(completed_at, '+00:00', '+07:00')) AS report_date,
       COUNT(*) AS orders_count,
       SUM(subtotal) AS gross_food_revenue,
       SUM(platform_commission) AS commission_total,
       SUM(delivery_fee - shipper_payout) AS delivery_margin_total,
       SUM(discount_amount) AS discount_cost_total,
       SUM(platform_commission + (delivery_fee - shipper_payout) - discount_amount) AS platform_net_total
FROM orders WHERE status = 'DELIVERED' GROUP BY report_date;

-- >>>>>>>> 012_delivery_workflow.sql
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

-- >>>>>>>> 013_payments_refunds.sql
-- ============================================================
-- 013 - Thanh toán: MoMo + PayOS (QR ngân hàng) + COD; máy trạng thái; hoàn tiền có theo dõi
--   A1  Chưa có sandbox/credentials: phương thức online mặc định TẮT; DB KHÔNG cho bật khi chưa được Backend xác minh kết nối thật
--   A4  Thanh toán online hỗ trợ yêu cầu hoàn tiền và theo dõi trạng thái hoàn tiền; COD chưa thu tiền thì không cần hoàn
-- ============================================================

-- ---------------- 1. Phương thức thanh toán ----------------
UPDATE payment_methods SET code = 'PAYOS', name = 'Chuyển khoản ngân hàng qua QR (PayOS)', provider = 'PAYOS' WHERE code = 'BANK_GATEWAY';

ALTER TABLE payment_methods
    ADD COLUMN refund_mode ENUM('NONE','GATEWAY_API','MANUAL_TRANSFER') NOT NULL DEFAULT 'MANUAL_TRANSFER'
        COMMENT 'Cách hoàn tiền: NONE (COD); GATEWAY_API (gọi API hoàn tiền của cổng, chỉ bật sau khi đã xác minh cổng hỗ trợ); MANUAL_TRANSFER (kế toán chuyển khoản thủ công và ghi mã giao dịch)' AFTER is_online,
    ADD COLUMN environment ENUM('SANDBOX','PRODUCTION') NULL COMMENT 'Môi trường credentials đang dùng' AFTER is_active,
    ADD COLUMN credentials_verified_at DATETIME(3) NULL
        COMMENT 'Thời điểm Backend gọi thử cổng thành công bằng credentials thật (sandbox/production). NULL = chưa có credentials hoặc chưa xác minh' AFTER environment;
UPDATE payment_methods SET refund_mode = 'NONE' WHERE is_online = FALSE;
UPDATE payment_methods SET is_active = FALSE WHERE is_online = TRUE;     -- chưa xác minh credentials => tắt
ALTER TABLE payment_methods
    ADD CONSTRAINT chk_payment_methods_online_verified CHECK (
        NOT (is_online AND is_active) OR (credentials_verified_at IS NOT NULL AND environment IS NOT NULL));

-- ---------------- 2. Giao dịch: thông tin để app hiển thị QR / mở ví ----------------
ALTER TABLE payment_transactions
    ADD COLUMN payment_url VARCHAR(1000) NULL COMMENT 'Link trang thanh toán của cổng' AFTER raw_response,
    ADD COLUMN deeplink VARCHAR(1000) NULL COMMENT 'Deeplink mở ứng dụng ví (MoMo...)' AFTER payment_url,
    ADD COLUMN qr_payload TEXT NULL COMMENT 'Chuỗi dữ liệu mã QR (VietQR/PayOS...) để app vẽ mã QR; không chứa bí mật' AFTER deeplink,
    ADD COLUMN expires_at DATETIME(3) NULL COMMENT 'Hạn thanh toán của giao dịch này' AFTER qr_payload;

-- ---------------- 3. Máy trạng thái thanh toán ----------------
CREATE TABLE payment_status_transitions (
    from_status ENUM('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED') NOT NULL,
    to_status ENUM('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED') NOT NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    PRIMARY KEY (from_status, to_status, actor_role)
) ENGINE=InnoDB COMMENT='Máy trạng thái thanh toán dạng dữ liệu; trigger payments làm chốt chặn cuối';

CREATE TABLE payment_status_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    payment_id BIGINT UNSIGNED NOT NULL,
    old_status ENUM('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED') NULL,
    new_status ENUM('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED') NOT NULL,
    actor_user_id BIGINT UNSIGNED NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_payment_history_payment FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE RESTRICT,
    CONSTRAINT fk_payment_history_actor FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_payment_history_payment (payment_id, id)
) ENGINE=InnoDB COMMENT='Nhật ký trạng thái thanh toán - chỉ ghi thêm (append-only)';

ALTER TABLE payments
    ADD COLUMN refund_reserved_amount DECIMAL(12,2) NOT NULL DEFAULT 0
        COMMENT 'Tổng các yêu cầu hoàn tiền còn hiệu lực (REQUESTED/APPROVED/PROCESSING/COMPLETED/FAILED). Do trigger duy trì; kiểm tra trên dòng payments đã khóa nên an toàn khi nhiều yêu cầu đồng thời'
        AFTER refunded_amount,
    ADD CONSTRAINT chk_payments_refund_reserved CHECK (refund_reserved_amount BETWEEN 0 AND amount);
ALTER TABLE payments ADD CONSTRAINT chk_payments_refund_status CHECK (
    (status <> 'REFUNDED' OR refunded_amount = amount)
    AND (status <> 'PARTIALLY_REFUNDED' OR (refunded_amount > 0 AND refunded_amount < amount)));

-- ---------------- 4. Hoàn tiền ----------------
CREATE TABLE refund_status_transitions (
    from_status ENUM('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED') NOT NULL,
    to_status ENUM('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED') NOT NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    PRIMARY KEY (from_status, to_status, actor_role)
) ENGINE=InnoDB COMMENT='Máy trạng thái hoàn tiền dạng dữ liệu';

CREATE TABLE payment_refunds (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    payment_id BIGINT UNSIGNED NOT NULL,
    amount DECIMAL(12,2) NOT NULL COMMENT 'Số tiền hoàn (bất biến). Tổng các yêu cầu còn hiệu lực không được vượt số đã thu',
    reason_code ENUM('ORDER_EXPIRED','ORDER_CANCELLED','DELIVERY_FAILED','LATE_PAYMENT','CUSTOMER_REQUEST','OTHER') NOT NULL,
    reason_note VARCHAR(500) NULL,
    status ENUM('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED') NOT NULL DEFAULT 'REQUESTED',
    processing_mode ENUM('GATEWAY_API','MANUAL_TRANSFER') NOT NULL DEFAULT 'MANUAL_TRANSFER',
    request_reference VARCHAR(150) NOT NULL COMMENT 'Mã yêu cầu duy nhất (idempotency khi gọi cổng/tạo yêu cầu tự động)',
    requested_by BIGINT UNSIGNED NULL,
    requested_by_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    reviewed_by BIGINT UNSIGNED NULL COMMENT 'Người duyệt/từ chối (ADMIN_FINANCE hoặc SUPER_ADMIN); NULL khi hệ thống tự duyệt',
    reviewed_at DATETIME(3) NULL,
    review_note VARCHAR(500) NULL,
    transaction_id BIGINT UNSIGNED NULL COMMENT 'Giao dịch REFUND ở payment_transactions (khi gọi cổng)',
    provider_refund_id VARCHAR(150) NULL COMMENT 'Mã hoàn tiền phía cổng (GATEWAY_API)',
    manual_reference VARCHAR(150) NULL COMMENT 'Mã giao dịch chuyển khoản thủ công (MANUAL_TRANSFER)',
    processed_by BIGINT UNSIGNED NULL,
    completed_at DATETIME(3) NULL,
    failure_reason VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    CONSTRAINT uk_payment_refunds_request UNIQUE (request_reference),
    CONSTRAINT chk_payment_refunds_amount CHECK (amount > 0),
    CONSTRAINT chk_payment_refunds_completed CHECK (
        status <> 'COMPLETED' OR (completed_at IS NOT NULL AND (
            (processing_mode = 'MANUAL_TRANSFER' AND manual_reference IS NOT NULL)
            OR (processing_mode = 'GATEWAY_API' AND provider_refund_id IS NOT NULL)))),
    CONSTRAINT chk_payment_refunds_failed CHECK (status <> 'FAILED' OR failure_reason IS NOT NULL),
    CONSTRAINT chk_payment_refunds_rejected CHECK (status <> 'REJECTED' OR (review_note IS NOT NULL AND reviewed_at IS NOT NULL)),
    CONSTRAINT fk_payment_refunds_payment FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE RESTRICT,
    CONSTRAINT fk_payment_refunds_tx FOREIGN KEY (transaction_id) REFERENCES payment_transactions(id) ON DELETE RESTRICT,
    CONSTRAINT fk_payment_refunds_requested_by FOREIGN KEY (requested_by) REFERENCES users(id) ON DELETE SET NULL,
    CONSTRAINT fk_payment_refunds_reviewed_by FOREIGN KEY (reviewed_by) REFERENCES users(id) ON DELETE SET NULL,
    CONSTRAINT fk_payment_refunds_processed_by FOREIGN KEY (processed_by) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_payment_refunds_payment (payment_id, status),
    INDEX idx_payment_refunds_queue (status, created_at)
) ENGINE=InnoDB COMMENT='Yêu cầu hoàn tiền thanh toán online: yêu cầu -> duyệt -> xử lý -> hoàn tất, theo dõi từng bước';

CREATE TABLE payment_refund_history (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    refund_id BIGINT UNSIGNED NOT NULL,
    old_status ENUM('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED') NULL,
    new_status ENUM('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED') NOT NULL,
    actor_user_id BIGINT UNSIGNED NULL,
    actor_role ENUM('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM') NOT NULL,
    note VARCHAR(500) NULL,
    created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    CONSTRAINT fk_refund_history_refund FOREIGN KEY (refund_id) REFERENCES payment_refunds(id) ON DELETE RESTRICT,
    CONSTRAINT fk_refund_history_actor FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_refund_history_refund (refund_id, id)
) ENGINE=InnoDB COMMENT='Nhật ký trạng thái hoàn tiền - chỉ ghi thêm (append-only)';

DELIMITER $$
CREATE TRIGGER trg_payments_bu_transition BEFORE UPDATE ON payments FOR EACH ROW
BEGIN
    IF NEW.status <> OLD.status AND NOT EXISTS (SELECT 1 FROM payment_status_transitions t
                                                 WHERE t.from_status = OLD.status AND t.to_status = NEW.status) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PAYMENT_INVALID_STATUS_TRANSITION';
    END IF;
END$$
CREATE TRIGGER trg_payment_history_bu_append_only BEFORE UPDATE ON payment_status_history FOR EACH ROW
BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE'; END$$
CREATE TRIGGER trg_refund_history_bu_append_only BEFORE UPDATE ON payment_refund_history FOR EACH ROW
BEGIN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'APPEND_ONLY_TABLE'; END$$

-- Chỉ hoàn tiền cho thanh toán ONLINE đã thu; tổng hoàn không vượt số đã thu.
-- Khóa dòng payments rồi kiểm tra bộ đếm refund_reserved_amount (MySQL không cho khóa-đọc chính bảng đang INSERT trong trigger)
CREATE TRIGGER trg_payment_refunds_bi_validate BEFORE INSERT ON payment_refunds FOR EACH ROW
BEGIN
    DECLARE v_amount DECIMAL(12,2);
    DECLARE v_status VARCHAR(30);
    DECLARE v_method BIGINT UNSIGNED;
    DECLARE v_online TINYINT;
    DECLARE v_reserved DECIMAL(12,2);
    SELECT amount, status, method_id, refund_reserved_amount INTO v_amount, v_status, v_method, v_reserved
      FROM payments WHERE id = NEW.payment_id FOR UPDATE;
    SELECT is_online INTO v_online FROM payment_methods WHERE id = v_method;
    IF v_status IS NULL OR v_status NOT IN ('PAID','PARTIALLY_REFUNDED') OR v_online = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REFUND_NOT_ALLOWED_FOR_PAYMENT';
    END IF;
    IF v_reserved + NEW.amount > v_amount THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REFUND_EXCEEDS_PAYMENT';
    END IF;
END$$
CREATE TRIGGER trg_payment_refunds_ai_reserve AFTER INSERT ON payment_refunds FOR EACH ROW
BEGIN
    IF NEW.status IN ('REQUESTED','APPROVED','PROCESSING','COMPLETED','FAILED') THEN
        UPDATE payments SET refund_reserved_amount = refund_reserved_amount + NEW.amount WHERE id = NEW.payment_id;
    END IF;
END$$
CREATE TRIGGER trg_payment_refunds_au_release AFTER UPDATE ON payment_refunds FOR EACH ROW
BEGIN
    IF OLD.status IN ('REQUESTED','APPROVED','PROCESSING','COMPLETED','FAILED') AND NEW.status IN ('REJECTED','CANCELLED') THEN
        UPDATE payments SET refund_reserved_amount = refund_reserved_amount - OLD.amount WHERE id = OLD.payment_id;
    END IF;
END$$
CREATE TRIGGER trg_payment_refunds_bu_guard BEFORE UPDATE ON payment_refunds FOR EACH ROW
BEGIN
    IF NOT (NEW.amount <=> OLD.amount AND NEW.payment_id <=> OLD.payment_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REFUND_AMOUNT_IMMUTABLE';
    END IF;
    IF NEW.status <> OLD.status AND NOT EXISTS (SELECT 1 FROM refund_status_transitions t
                                                 WHERE t.from_status = OLD.status AND t.to_status = NEW.status) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'REFUND_INVALID_STATUS_TRANSITION';
    END IF;
END$$
DELIMITER ;

-- >>>>>>>> 014_media_cloudinary.sql
-- ============================================================
-- 014 - Cloudinary là nhà cung cấp ảnh/hồ sơ (quyết định N4)
--   Android tải trực tiếp lên Cloudinary bằng chữ ký do Backend cấp (API Secret chỉ ở server).
--   Backend: cấp chữ ký có thời hạn -> XÁC MINH kết quả tải lên -> kiểm quyền sở hữu + loại tài nguyên -> lưu URL + metadata.
-- Giữ nguyên các cột *_url và *_asset_id (không xóa trường nào; kế hoạch gỡ cột *_url xem docs/database/database-design.md §14).
-- Tên loại tài nguyên/phân phối (image|raw|video, upload|authenticated|private) theo hiểu biết về Cloudinary: ĐỐI CHIẾU tài liệu chính thức khi tích hợp.
-- ============================================================
ALTER TABLE media_assets
    ADD COLUMN provider_resource_type VARCHAR(20) NULL COMMENT 'Loại tài nguyên phía nhà cung cấp (Cloudinary: image, raw, video). Backend kiểm đúng loại theo purpose' AFTER bucket,
    ADD COLUMN provider_delivery_type VARCHAR(20) NULL COMMENT 'Kiểu phân phối (Cloudinary: upload = công khai; authenticated/private = cần URL ký). Hồ sơ riêng tư KHÔNG được dùng kiểu công khai' AFTER provider_resource_type,
    ADD COLUMN provider_asset_id VARCHAR(100) NULL COMMENT 'Mã tài nguyên do nhà cung cấp cấp (đối chiếu khi xác minh)' AFTER provider_delivery_type,
    ADD COLUMN upload_expires_at DATETIME(3) NULL COMMENT 'Hạn của chữ ký tải lên đã cấp (media.upload_signature_ttl_seconds); quá hạn mà vẫn PENDING thì job dọn' AFTER status,
    ADD COLUMN verified_at DATETIME(3) NULL COMMENT 'Thời điểm Backend xác minh kết quả tải lên với nhà cung cấp (tồn tại, dung lượng, MIME, kích thước, loại tài nguyên)' AFTER upload_expires_at,
    ADD CONSTRAINT chk_media_assets_verified CHECK (status <> 'READY' OR provider = 'EXTERNAL' OR verified_at IS NOT NULL),
    ADD CONSTRAINT chk_media_assets_cloudinary_private CHECK (
        provider <> 'CLOUDINARY' OR visibility = 'PUBLIC' OR provider_delivery_type IN ('authenticated','private')),
    ADD CONSTRAINT chk_media_assets_cloudinary_public CHECK (
        provider <> 'CLOUDINARY' OR visibility = 'PRIVATE' OR provider_delivery_type IS NULL OR provider_delivery_type = 'upload');
ALTER TABLE media_assets COMMENT='Metadata file lưu ở Cloudinary (hoặc Object Storage trong tương lai). Chỉ URL + metadata, không lưu nội dung; READY chỉ sau khi Backend xác minh';

-- >>>>>>>> schema_migrations
CREATE TABLE schema_migrations (
  version VARCHAR(20) NOT NULL PRIMARY KEY, filename VARCHAR(200) NOT NULL,
  checksum CHAR(64) NOT NULL, applied_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)) ENGINE=InnoDB;
INSERT INTO schema_migrations (version, filename, checksum) VALUES
('001','001_identity_auth.sql','c30df3288c1fe6ff0d611d7bc46c3d5e6db44dba264e92f1a366b66d0e0ea274'),
('002','002_restaurants_catalog.sql','1936e5a345f67934e571f4121e1268040fa3b65c517cc26d6793098ef9335818'),
('003','003_customer.sql','ede0308f9b3c39105ae8700a886df532788a68aee9f81a659d54f6879251808a'),
('004','004_orders_promotions.sql','daa3bbab5875929beb7285ed79fd5c653f533601e5c76544ccbded32da166d7d'),
('005','005_delivery.sql','f9d49e49f7446a39c556215cb34d9ccc295846244a3cc98e114d22d423893e36'),
('006','006_payments.sql','7660ba25718fd1c805f5cdb8e0fb92f0d9ffeb965210155911bf79eea43cbae4'),
('007','007_reviews.sql','494968611245887b58c35d30cb3fe36db46e1a698bf27b40ce7666650007d015'),
('008','008_platform.sql','6c08fb15bc2c651a9f7096ebc4b8d58ac0bc82c3ab272e754cfa8f972139e852'),
('009','009_otp_media_slots.sql','9dc3701232a0839d49cc19e3971114ec5b0eb04f01e6fef1e6bc941f2d1c2d53'),
('010','010_email_rbac.sql','aafc9513510eda5edb05ab58f6b8dbdb886fbd1beb4154da61f7af3bd0dfbf3a'),
('011','011_fees_commission.sql','ece8cd826ab01bb679fa02e5b46ec15a7e2a61297d9fc7a1d96fb589968d33b9'),
('012','012_delivery_workflow.sql','2c060e0ea7c4461a490e1aa946f0da3fcc10f7fabb154fd99d6fb6a38effae6b'),
('013','013_payments_refunds.sql','b181b895d5775a31def89c3806345879436549bb8a4194efbca9fc3f5ee97f73'),
('014','014_media_cloudinary.sql','e2f12fdaf575117be5160cbdac027176f9c0fb96d48d046d2f35c8530e6b47f4');
