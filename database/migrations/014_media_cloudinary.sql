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
