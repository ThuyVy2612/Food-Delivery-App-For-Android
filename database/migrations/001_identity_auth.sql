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
