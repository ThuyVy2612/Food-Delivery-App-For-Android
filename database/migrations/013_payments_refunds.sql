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
