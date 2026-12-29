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
