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
