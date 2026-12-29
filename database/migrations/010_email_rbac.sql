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
