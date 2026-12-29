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
