# Từ điển dữ liệu – Fealen Delivery

> **Tài liệu TỰ SINH** từ MySQL đã migrate bởi `database/scripts/generate_docs.py` – không sửa tay. Mô tả cột lấy từ `COMMENT` trong migration; cột không có comment dùng mô tả chuẩn theo tên cột.

Quy ước: thời gian `DATETIME(3)` luôn **UTC**; tiền `DECIMAL(12,2)` đơn vị VND; ID `BIGINT UNSIGNED`; cột *sinh tự động* (generated) do MySQL tự tính, không ghi trực tiếp.

## Mục lục

- **Identity & Auth**: [`roles`](#roles), [`users`](#users), [`user_roles`](#user_roles), [`permissions`](#permissions), [`role_permissions`](#role_permissions), [`refresh_tokens`](#refresh_tokens), [`verification_tokens`](#verification_tokens), [`system_settings`](#system_settings), [`system_counters`](#system_counters)
- **Restaurant & Catalog**: [`restaurants`](#restaurants), [`restaurant_members`](#restaurant_members), [`restaurant_documents`](#restaurant_documents), [`categories`](#categories), [`foods`](#foods), [`food_images`](#food_images)
- **Customer**: [`user_addresses`](#user_addresses), [`carts`](#carts), [`cart_items`](#cart_items), [`favorites`](#favorites)
- **Orders & Promotions**: [`fee_configs`](#fee_configs), [`coupons`](#coupons), [`coupon_usages`](#coupon_usages), [`orders`](#orders), [`order_items`](#order_items), [`order_status_transitions`](#order_status_transitions), [`order_status_history`](#order_status_history)
- **Delivery**: [`shipper_profiles`](#shipper_profiles), [`shipper_documents`](#shipper_documents), [`deliveries`](#deliveries), [`delivery_assignment_attempts`](#delivery_assignment_attempts), [`delivery_status_transitions`](#delivery_status_transitions), [`delivery_status_history`](#delivery_status_history), [`shipper_current_locations`](#shipper_current_locations), [`shipper_location_history`](#shipper_location_history)
- **Payments**: [`payment_methods`](#payment_methods), [`payments`](#payments), [`payment_transactions`](#payment_transactions), [`payment_webhook_events`](#payment_webhook_events), [`payment_status_transitions`](#payment_status_transitions), [`payment_status_history`](#payment_status_history), [`payment_refunds`](#payment_refunds), [`refund_status_transitions`](#refund_status_transitions), [`payment_refund_history`](#payment_refund_history)
- **Reviews**: [`reviews`](#reviews), [`review_items`](#review_items)
- **Platform**: [`notifications`](#notifications), [`realtime_events`](#realtime_events), [`activity_logs`](#activity_logs), [`media_assets`](#media_assets)

---

## Nhóm: Identity & Auth

### roles

**Danh mục vai trò hệ thống**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):** không có
- **Unique:** `uk_roles_code`(code)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `code` | `varchar(40)` |  |  | UK | Mã role: CUSTOMER, RESTAURANT, SHIPPER, ADMIN |
| 3 | `name` | `varchar(100)` |  |  |  | Tên hiển thị tiếng Việt |
| 4 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### users

**Tài khoản của mọi nhóm người dùng; vai trò nằm ở user_roles**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `avatar_asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_users_avatar_asset`
- **Unique:** `uk_users_email`(email); `uk_users_phone`(phone)
- **Index:** `fk_users_avatar_asset`(avatar_asset_id); `idx_users_deleted`(deleted_at); `idx_users_status`(status)
- **CHECK:**
  - `chk_users_phone`: `regexp_like(phone,'^[+]?[0-9]{8,15}$')`
- **Trigger:** `trg_users_ad_super_count` (AFTER DELETE); `trg_users_au_super_count` (AFTER UPDATE); `trg_users_bd_last_super` (BEFORE DELETE); `trg_users_bu_last_super` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `full_name` | `varchar(120)` |  |  |  | Họ tên |
| 3 | `email` | `varchar(190)` |  |  | UK | Bắt buộc khi đăng ký. OTP email là kênh xác thực/khôi phục duy nhất; xác minh (email_verified_at) bắt buộc trước khi đặt hàng |
| 4 | `phone` | `varchar(20)` |  |  | UK | Chuẩn hóa chỉ gồm chữ số (có thể có + đầu). Dùng để đăng nhập |
| 5 | `password_hash` | `varchar(255)` |  |  |  | Hash Argon2id/bcrypt. Tuyệt đối không lưu plaintext |
| 6 | `avatar_url` | `varchar(1000)` | ✓ | NULL |  | URL ảnh đại diện |
| 7 | `avatar_asset_id` | `bigint unsigned` | ✓ | NULL | FK | Ảnh đại diện (metadata ở media_assets) |
| 8 | `status` | `enum('PENDING','ACTIVE','LOCKED','DELETED')` |  | `PENDING` |  | PENDING: chưa kích hoạt; ACTIVE: dùng được; LOCKED: bị admin khóa; DELETED: xóa mềm |
| 9 | `status_reason` | `varchar(255)` | ✓ | NULL |  | Lý do khóa/xóa do admin nhập |
| 10 | `email_verified_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xác minh email (UTC) |
| 11 | `phone_verified_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xác minh SĐT (UTC) |
| 12 | `failed_login_count` | `smallint unsigned` |  | `0` |  | Số lần đăng nhập sai liên tiếp |
| 13 | `locked_until` | `datetime(3)` | ✓ | NULL |  | Khóa tạm thời chống brute-force (khác LOCKED do admin) |
| 14 | `last_login_at` | `datetime(3)` | ✓ | NULL |  | Lần đăng nhập gần nhất (UTC) |
| 15 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 16 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 17 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Xóa mềm. Số điện thoại/email vẫn bị giữ chỗ |

### user_roles

**Quan hệ N-N người dùng - vai trò**

- **Khóa chính (PK):** `user_id`, `role_id`
- **Khóa ngoại (FK):**
  - `assigned_by` → `users.id` (ON DELETE SET NULL) – `fk_user_roles_assigned_by`
  - `role_id` → `roles.id` (ON DELETE RESTRICT) – `fk_user_roles_role`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_user_roles_user`
- **Index:** `fk_user_roles_assigned_by`(assigned_by); `idx_user_roles_role`(role_id)
- **Trigger:** `trg_user_roles_ad_super_count` (AFTER DELETE); `trg_user_roles_ai_super_count` (AFTER INSERT); `trg_user_roles_bd_last_super` (BEFORE DELETE); `trg_user_roles_bi_admin_assigner` (BEFORE INSERT)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `user_id` | `bigint unsigned` |  |  | PK,FK | Người dùng → `users.id` |
| 2 | `role_id` | `bigint unsigned` |  |  | PK,FK | Vai trò → `roles.id` |
| 3 | `assigned_by` | `bigint unsigned` | ✓ | NULL | FK | Admin thực hiện phân quyền |
| 4 | `assigned_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm phân công (UTC) |

### permissions

**Danh mục quyền chi tiết của nhóm Admin (RBAC)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):** không có
- **Unique:** `uk_permissions_code`(code)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `code` | `varchar(60)` |  |  | UK | Mã quyền, vd REFUND_APPROVE |
| 3 | `module` | `varchar(40)` |  |  |  | Phân hệ |
| 4 | `description` | `varchar(300)` |  |  |  | Mô tả |

### role_permissions

**Quyền của từng vai trò. Backend kiểm quyền theo bảng này; ma trận sinh tự động ở docs/requirements/admin-rbac-matrix.md**

- **Khóa chính (PK):** `role_id`, `permission_id`
- **Khóa ngoại (FK):**
  - `permission_id` → `permissions.id` (ON DELETE CASCADE) – `fk_role_permissions_permission`
  - `role_id` → `roles.id` (ON DELETE RESTRICT) – `fk_role_permissions_role`
- **Index:** `fk_role_permissions_permission`(permission_id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `role_id` | `bigint unsigned` |  |  | PK,FK | Vai trò → `roles.id` |
| 2 | `permission_id` | `bigint unsigned` |  |  | PK,FK | Quyền → `permissions.id` |

### refresh_tokens

**Refresh token rotation (access token JWT không lưu DB)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `replaced_by_id` → `refresh_tokens.id` (ON DELETE SET NULL) – `fk_refresh_tokens_replaced`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_refresh_tokens_user`
- **Unique:** `uk_refresh_tokens_hash`(token_hash)
- **Index:** `fk_refresh_tokens_replaced`(replaced_by_id); `idx_refresh_tokens_expiry`(expires_at); `idx_refresh_tokens_family`(family_id); `idx_refresh_tokens_user`(user_id); `idx_refresh_tokens_user_app`(user_id, client_app)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `user_id` | `bigint unsigned` |  |  | FK | Người dùng → `users.id` |
| 3 | `family_id` | `char(36)` |  |  |  | UUID chuỗi rotation. Phát hiện reuse -> thu hồi cả family |
| 4 | `client_app` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN')` |  |  |  | Ứng dụng đã đăng nhập. Refresh token chỉ dùng được cho đúng app; thu hồi phiên theo app. (Hàng cũ nếu có được gán CUSTOMER) |
| 5 | `token_hash` | `char(64)` |  |  | UK | SHA-256 (hex) của refresh token ngẫu nhiên. Không lưu token gốc |
| 6 | `device_name` | `varchar(150)` | ✓ | NULL |  | Tên thiết bị |
| 7 | `ip_address` | `varchar(45)` | ✓ | NULL |  | Địa chỉ IP |
| 8 | `user_agent` | `varchar(255)` | ✓ | NULL |  | User-Agent của client |
| 9 | `expires_at` | `datetime(3)` |  |  |  | Thời điểm hết hạn (UTC) |
| 10 | `last_used_at` | `datetime(3)` | ✓ | NULL |  | Lần dùng gần nhất (UTC) |
| 11 | `revoked_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm thu hồi (UTC) |
| 12 | `revoke_reason` | `enum('ROTATED','LOGOUT','REUSE_DETECTED','ADMIN','PASSWORD_CHANGED')` | ✓ | NULL |  | Lý do thu hồi |
| 13 | `replaced_by_id` | `bigint unsigned` | ✓ | NULL | FK | Token mới sinh ra khi rotation |
| 14 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### verification_tokens

**OTP gửi qua Email (quên mật khẩu / xác minh email). Lưu HMAC, có hạn, giới hạn thử và gửi lại**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_verification_tokens_user`
- **Unique:** `uk_verification_tokens_active`(active_otp_key)
- **Index:** `idx_verification_tokens_rate`(user_id, purpose, created_at); `idx_verification_tokens_user_purpose`(user_id, purpose, expires_at)
- **CHECK:**
  - `chk_verification_tokens_attempts`: `((max_attempts between 1 and 10) and (attempt_count <= max_attempts))`
  - `chk_verification_tokens_expiry`: `(expires_at > created_at)`
  - `chk_verification_tokens_sent`: `((send_status <> 'SENT') or (sent_at is not null))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `user_id` | `bigint unsigned` |  |  | FK | Người dùng → `users.id` |
| 3 | `purpose` | `enum('PASSWORD_RESET','EMAIL_VERIFY','PHONE_VERIFY','EMAIL_CHANGE','SENSITIVE_ACTION')` |  |  |  | PASSWORD_RESET: quên mật khẩu; EMAIL_VERIFY: xác minh email; EMAIL_CHANGE: xác nhận email mới (target_email); SENSITIVE_ACTION: xác thực lại thao tác nhạy cảm; PHONE_VERIFY: dự phòng, v1 không dùng |
| 4 | `target_email` | `varchar(190)` |  |  |  | Email nhận OTP tại thời điểm gửi (snapshot; đổi email sau đó không làm OTP cũ gửi nhầm) |
| 5 | `code_hash` | `char(64)` |  |  |  | HMAC-SHA256 (hex) của (salt\|user_id\|purpose\|mã OTP) với khóa bí mật phía server. KHÔNG lưu OTP; không dùng SHA-256 trần vì OTP 6 số dò ngược được ngay |
| 6 | `code_salt` | `char(32)` |  |  |  | Muối ngẫu nhiên 16 byte (hex) riêng từng lần gửi |
| 7 | `attempt_count` | `tinyint unsigned` |  | `0` |  | Số lần nhập sai |
| 8 | `max_attempts` | `tinyint unsigned` |  | `5` |  | Số lần nhập sai tối đa (snapshot từ system_settings otp.max_attempts) |
| 9 | `expires_at` | `datetime(3)` |  |  |  | Thời điểm hết hạn (UTC) |
| 10 | `send_status` | `enum('PENDING','SENT','FAILED')` |  | `PENDING` |  | Kết quả gửi email: PENDING chờ gửi; SENT đã gửi; FAILED lỗi nhà cung cấp email |
| 11 | `sent_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm gửi (UTC) |
| 12 | `send_error` | `varchar(300)` | ✓ | NULL |  | Lý do gửi lỗi (không chứa OTP) |
| 13 | `consumed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm đã sử dụng (UTC) |
| 14 | `invalidated_at` | `datetime(3)` | ✓ | NULL |  | Bị thay thế (gửi lại) hoặc bị hủy; khác consumed_at (đã dùng thành công) |
| 15 | `requested_ip` | `varchar(45)` | ✓ | NULL |  | IP yêu cầu |
| 16 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 17 | `active_otp_key` | `varchar(40)` | ✓ | *(sinh tự động)* | UK | UNIQUE: mỗi (user, mục đích) tối đa 1 mã đang hiệu lực. Gửi lại = vô hiệu mã cũ rồi tạo mã mới trong cùng transaction |

### system_settings

**Tham số nghiệp vụ cấu hình được (phí ship, timeout...) - tránh hardcode**

- **Khóa chính (PK):** `setting_key`
- **Khóa ngoại (FK):**
  - `updated_by` → `users.id` (ON DELETE SET NULL) – `fk_system_settings_user`
- **Index:** `fk_system_settings_user`(updated_by)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `setting_key` | `varchar(80)` |  |  | PK | Khóa cấu hình |
| 2 | `setting_value` | `varchar(500)` |  |  |  | Giá trị (dạng chuỗi) |
| 3 | `value_type` | `enum('INT','DECIMAL','BOOL','STRING')` |  |  |  | Kiểu dữ liệu của giá trị |
| 4 | `description` | `varchar(300)` | ✓ | NULL |  | Mô tả |
| 5 | `updated_by` | `bigint unsigned` | ✓ | NULL | FK | Người cập nhật → `users.id` |
| 6 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### system_counters

**Bộ đếm do trigger duy trì để kiểm tra bất biến an toàn khi đồng thời (khóa dòng đếm); có test đối chiếu số thực**

- **Khóa chính (PK):** `counter_key`
- **Khóa ngoại (FK):** không có

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `counter_key` | `varchar(60)` |  |  | PK | Khóa bộ đếm |
| 2 | `counter_value` | `bigint` |  |  |  | Giá trị bộ đếm |
| 3 | `description` | `varchar(300)` | ✓ | NULL |  | Mô tả |
| 4 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

---

## Nhóm: Restaurant & Catalog

### restaurants

**Nhà hàng/cửa hàng bán món ăn**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `approved_by` → `users.id` (ON DELETE SET NULL) – `fk_restaurants_approved_by`
  - `cover_asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_restaurants_cover_asset`
  - `logo_asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_restaurants_logo_asset`
- **Index:** `fk_restaurants_approved_by`(approved_by); `fk_restaurants_cover_asset`(cover_asset_id); `fk_restaurants_logo_asset`(logo_asset_id); `idx_restaurants_deleted`(deleted_at); `idx_restaurants_name`(name); `idx_restaurants_status_city`(status, city)
- **CHECK:**
  - `chk_restaurants_geo`: `(((latitude is null) or (latitude between -(90) and 90)) and ((longitude is null) or (longitude between -(180) and 180)))`
  - `chk_restaurants_min_order`: `(min_order_amount >= 0)`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `name` | `varchar(180)` |  |  |  | Tên |
| 3 | `description` | `text` | ✓ | NULL |  | Mô tả |
| 4 | `phone` | `varchar(20)` | ✓ | NULL |  | Số điện thoại |
| 5 | `email` | `varchar(190)` | ✓ | NULL |  | Email |
| 6 | `logo_url` | `varchar(1000)` | ✓ | NULL |  | URL logo |
| 7 | `logo_asset_id` | `bigint unsigned` | ✓ | NULL | FK | Logo (media_assets) → `media_assets.id` |
| 8 | `cover_url` | `varchar(1000)` | ✓ | NULL |  | URL ảnh bìa |
| 9 | `cover_asset_id` | `bigint unsigned` | ✓ | NULL | FK | Ảnh bìa (media_assets) → `media_assets.id` |
| 10 | `address_line` | `varchar(255)` |  |  |  | Số nhà, tên đường |
| 11 | `ward` | `varchar(120)` | ✓ | NULL |  | Phường/Xã |
| 12 | `district` | `varchar(120)` | ✓ | NULL |  | Quận/Huyện |
| 13 | `city` | `varchar(120)` |  |  |  | Tỉnh/Thành phố |
| 14 | `latitude` | `decimal(10,7)` | ✓ | NULL |  | Vĩ độ (WGS84) |
| 15 | `longitude` | `decimal(10,7)` | ✓ | NULL |  | Kinh độ (WGS84) |
| 16 | `opening_time` | `time` | ✓ | NULL |  | Giờ mở cửa (giờ địa phương VN, không phải UTC) |
| 17 | `closing_time` | `time` | ✓ | NULL |  | Giờ đóng cửa (giờ địa phương VN). closing < opening nghĩa là qua nửa đêm |
| 18 | `min_order_amount` | `decimal(12,2)` |  | `0.00` |  | Giá trị đơn tối thiểu (subtotal) |
| 19 | `is_accepting_orders` | `tinyint(1)` |  | `0` |  | Nhà hàng bật “đang nhận đơn”. Khách chỉ đặt được khi status=ACTIVE AND is_accepting_orders AND trong giờ mở cửa (giờ mở cửa do Backend kiểm tra) |
| 20 | `accepting_updated_at` | `datetime(3)` | ✓ | NULL |  | Lần đổi trạng thái nhận đơn gần nhất (UTC) |
| 21 | `status` | `enum('PENDING','ACTIVE','PAUSED','REJECTED','SUSPENDED')` |  | `PENDING` |  | PENDING: chờ admin duyệt; ACTIVE: hoạt động; PAUSED: nhà hàng tạm nghỉ; REJECTED: bị từ chối duyệt; SUSPENDED: admin đình chỉ |
| 22 | `status_reason` | `varchar(255)` | ✓ | NULL |  | Lý do đổi trạng thái |
| 23 | `approved_by` | `bigint unsigned` | ✓ | NULL | FK | Admin duyệt → `users.id` |
| 24 | `approved_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm duyệt (UTC) |
| 25 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 26 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 27 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xóa mềm (NULL = chưa xóa) |

### restaurant_members

**Nhân sự của nhà hàng: xác định user nào được quản lý nhà hàng nào**

- **Khóa chính (PK):** `restaurant_id`, `user_id`
- **Khóa ngoại (FK):**
  - `restaurant_id` → `restaurants.id` (ON DELETE CASCADE) – `fk_restaurant_members_restaurant`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_restaurant_members_user`
- **Index:** `idx_restaurant_members_user`(user_id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `restaurant_id` | `bigint unsigned` |  |  | PK,FK | Nhà hàng → `restaurants.id` |
| 2 | `user_id` | `bigint unsigned` |  |  | PK,FK | Người dùng → `users.id` |
| 3 | `member_role` | `enum('OWNER','MANAGER','STAFF')` |  | `STAFF` |  | Vai trò trong nhà hàng |
| 4 | `status` | `enum('ACTIVE','INACTIVE')` |  | `ACTIVE` |  | Trạng thái |
| 5 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### restaurant_documents

**Hồ sơ pháp lý để admin duyệt đăng ký nhà hàng**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `asset_id` → `media_assets.id` (ON DELETE RESTRICT) – `fk_restaurant_documents_asset`
  - `restaurant_id` → `restaurants.id` (ON DELETE CASCADE) – `fk_restaurant_documents_restaurant`
  - `reviewed_by` → `users.id` (ON DELETE SET NULL) – `fk_restaurant_documents_reviewer`
- **Index:** `fk_restaurant_documents_asset`(asset_id); `fk_restaurant_documents_reviewer`(reviewed_by); `idx_restaurant_documents_restaurant`(restaurant_id, doc_type); `idx_restaurant_documents_status`(status)
- **Trigger:** `trg_restaurant_documents_bi_private` (BEFORE INSERT); `trg_restaurant_documents_bu_private` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `restaurant_id` | `bigint unsigned` |  |  | FK | Nhà hàng → `restaurants.id` |
| 3 | `doc_type` | `enum('BUSINESS_LICENSE','FOOD_SAFETY_CERTIFICATE','OWNER_ID_CARD','OTHER')` |  |  |  | Loại hồ sơ |
| 4 | `file_url` | `varchar(1000)` |  |  |  | URL file hồ sơ trong kho lưu trữ riêng tư (không công khai) |
| 5 | `asset_id` | `bigint unsigned` | ✓ | NULL | FK | Hồ sơ PHẢI là asset PRIVATE (trigger kiểm tra) |
| 6 | `status` | `enum('PENDING','APPROVED','REJECTED')` |  | `PENDING` |  | Trạng thái |
| 7 | `reviewed_by` | `bigint unsigned` | ✓ | NULL | FK | Admin duyệt hồ sơ → `users.id` |
| 8 | `reviewed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm duyệt (UTC) |
| 9 | `review_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú của người duyệt |
| 10 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 11 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### categories

**Danh mục món: hệ thống (restaurant_id NULL) hoặc riêng của nhà hàng**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `image_asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_categories_image_asset`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_categories_restaurant`
- **Unique:** `uk_categories_scope_name`(scope_key, name)
- **Index:** `fk_categories_image_asset`(image_asset_id); `idx_categories_active_sort`(is_active, sort_order); `idx_categories_restaurant`(restaurant_id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `restaurant_id` | `bigint unsigned` | ✓ | NULL | FK | NULL: danh mục hệ thống do Admin quản lý; có giá trị: danh mục riêng của nhà hàng |
| 3 | `name` | `varchar(120)` |  |  |  | Tên |
| 4 | `description` | `varchar(500)` | ✓ | NULL |  | Mô tả |
| 5 | `image_url` | `varchar(1000)` | ✓ | NULL |  | URL hình ảnh |
| 6 | `image_asset_id` | `bigint unsigned` | ✓ | NULL | FK | Ảnh (media_assets) → `media_assets.id` |
| 7 | `sort_order` | `int` |  | `0` |  | Thứ tự hiển thị (nhỏ hiển thị trước) |
| 8 | `is_active` | `tinyint(1)` |  | `1` |  | Đang hoạt động |
| 9 | `scope_key` | `bigint unsigned` | ✓ | *(sinh tự động)* |  | Cột sinh tự động để UNIQUE(name) theo phạm vi (NULL không tham gia UNIQUE) |
| 10 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 11 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 12 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xóa mềm (NULL = chưa xóa) |

### foods

**Món ăn thuộc đúng 1 nhà hàng và 1 danh mục**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `category_id` → `categories.id` (ON DELETE RESTRICT) – `fk_foods_category`
  - `image_asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_foods_image_asset`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_foods_restaurant`
- **Index:** `fk_foods_image_asset`(image_asset_id); `idx_foods_category_available`(category_id, is_available); `idx_foods_name`(name); `idx_foods_restaurant_available`(restaurant_id, is_available, deleted_at)
- **CHECK:**
  - `chk_foods_price`: `(price >= 0)`
- **Trigger:** `trg_foods_bi_category_scope` (BEFORE INSERT); `trg_foods_bu_category_scope` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `restaurant_id` | `bigint unsigned` |  |  | FK | Nhà hàng → `restaurants.id` |
| 3 | `category_id` | `bigint unsigned` |  |  | FK | Danh mục → `categories.id` |
| 4 | `name` | `varchar(200)` |  |  |  | Tên |
| 5 | `description` | `text` | ✓ | NULL |  | Mô tả |
| 6 | `price` | `decimal(12,2)` |  |  |  | Giá hiện tại (VND). Đơn hàng dùng snapshot ở order_items.unit_price |
| 7 | `image_url` | `varchar(1000)` | ✓ | NULL |  | Ảnh đại diện; ảnh bổ sung ở food_images |
| 8 | `image_asset_id` | `bigint unsigned` | ✓ | NULL | FK | Ảnh (media_assets) → `media_assets.id` |
| 9 | `is_available` | `tinyint(1)` |  | `1` |  | Còn món/hết món - nhà hàng bật tắt hằng ngày |
| 10 | `preparation_minutes` | `smallint unsigned` | ✓ | NULL |  | Thời gian chuẩn bị (phút) |
| 11 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 12 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 13 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Xóa mềm (món đã có trong đơn không bao giờ bị xóa cứng) |

### food_images

**Ảnh bổ sung của món ăn**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `asset_id` → `media_assets.id` (ON DELETE SET NULL) – `fk_food_images_asset`
  - `food_id` → `foods.id` (ON DELETE CASCADE) – `fk_food_images_food`
- **Index:** `fk_food_images_asset`(asset_id); `idx_food_images_food_sort`(food_id, sort_order)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `food_id` | `bigint unsigned` |  |  | FK | Món ăn → `foods.id` |
| 3 | `image_url` | `varchar(1000)` |  |  |  | URL hình ảnh |
| 4 | `asset_id` | `bigint unsigned` | ✓ | NULL | FK | File (metadata ở media_assets) → `media_assets.id` |
| 5 | `sort_order` | `int` |  | `0` |  | Thứ tự hiển thị (nhỏ hiển thị trước) |
| 6 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

---

## Nhóm: Customer

### user_addresses

**Sổ địa chỉ giao hàng. Đơn hàng snapshot địa chỉ nên sửa/xóa địa chỉ không ảnh hưởng đơn cũ**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_user_addresses_user`
- **Unique:** `uk_user_addresses_default`(default_owner_id)
- **Index:** `idx_user_addresses_user`(user_id, deleted_at)
- **CHECK:**
  - `chk_user_addresses_geo`: `(((latitude is null) or (latitude between -(90) and 90)) and ((longitude is null) or (longitude between -(180) and 180)))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `user_id` | `bigint unsigned` |  |  | FK | Người dùng → `users.id` |
| 3 | `label` | `varchar(50)` | ✓ | NULL |  | Nhãn: Nhà, Công ty... |
| 4 | `recipient_name` | `varchar(120)` |  |  |  | Tên người nhận |
| 5 | `recipient_phone` | `varchar(20)` |  |  |  | SĐT người nhận |
| 6 | `address_line` | `varchar(255)` |  |  |  | Số nhà, tên đường |
| 7 | `ward` | `varchar(120)` | ✓ | NULL |  | Phường/Xã |
| 8 | `district` | `varchar(120)` | ✓ | NULL |  | Quận/Huyện |
| 9 | `city` | `varchar(120)` |  |  |  | Tỉnh/Thành phố |
| 10 | `latitude` | `decimal(10,7)` | ✓ | NULL |  | Vĩ độ (WGS84) |
| 11 | `longitude` | `decimal(10,7)` | ✓ | NULL |  | Kinh độ (WGS84) |
| 12 | `delivery_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú cho shipper |
| 13 | `is_default` | `tinyint(1)` |  | `0` |  | Là mặc định |
| 14 | `default_owner_id` | `bigint unsigned` | ✓ | *(sinh tự động)* | UK | Cột sinh tự động: UNIQUE đảm bảo mỗi user tối đa 1 địa chỉ mặc định |
| 15 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 16 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 17 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xóa mềm (NULL = chưa xóa) |

### carts

**Giỏ hàng đang hoạt động: mỗi user đúng 1 giỏ (xóa item thay vì tạo giỏ mới)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `restaurant_id` → `restaurants.id` (ON DELETE SET NULL) – `fk_carts_restaurant`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_carts_user`
- **Unique:** `uk_carts_user`(user_id)
- **Index:** `fk_carts_restaurant`(restaurant_id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `user_id` | `bigint unsigned` |  |  | FK,UK | Người dùng → `users.id` |
| 3 | `restaurant_id` | `bigint unsigned` | ✓ | NULL | FK | Nhà hàng của giỏ; NULL khi giỏ trống. Mọi item phải thuộc nhà hàng này |
| 4 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### cart_items

**Món trong giỏ. Không lưu giá: giá luôn lấy từ foods.price tại thời điểm xem/đặt**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `cart_id` → `carts.id` (ON DELETE CASCADE) – `fk_cart_items_cart`
  - `food_id` → `foods.id` (ON DELETE RESTRICT) – `fk_cart_items_food`
- **Unique:** `uk_cart_items_cart_food`(cart_id, food_id)
- **Index:** `fk_cart_items_food`(food_id)
- **CHECK:**
  - `chk_cart_items_quantity`: `(quantity between 1 and 99)`
- **Trigger:** `trg_cart_items_bi_same_restaurant` (BEFORE INSERT)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `cart_id` | `bigint unsigned` |  |  | FK | Giỏ hàng → `carts.id` |
| 3 | `food_id` | `bigint unsigned` |  |  | FK | Món ăn → `foods.id` |
| 4 | `quantity` | `smallint unsigned` |  |  |  | Số lượng (1-99) |
| 5 | `note` | `varchar(255)` | ✓ | NULL |  | Ghi chú |
| 6 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 7 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### favorites

**Món ăn yêu thích của khách hàng (N-N)**

- **Khóa chính (PK):** `user_id`, `food_id`
- **Khóa ngoại (FK):**
  - `food_id` → `foods.id` (ON DELETE CASCADE) – `fk_favorites_food`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_favorites_user`
- **Index:** `idx_favorites_food`(food_id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `user_id` | `bigint unsigned` |  |  | PK,FK | Người dùng → `users.id` |
| 2 | `food_id` | `bigint unsigned` |  |  | PK,FK | Món ăn → `foods.id` |
| 3 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

---

## Nhóm: Orders & Promotions

### fee_configs

**Cấu hình phí/hoa hồng có phiên bản. Đổi công thức = tạo bản mới, kích hoạt, lưu trữ bản cũ; đơn cũ giữ snapshot**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `activated_by` → `users.id` (ON DELETE SET NULL) – `fk_fee_configs_activated_by`
  - `created_by` → `users.id` (ON DELETE SET NULL) – `fk_fee_configs_created_by`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_fee_configs_restaurant`
- **Unique:** `uk_fee_configs_active_scope`(active_scope_key)
- **Index:** `fk_fee_configs_activated_by`(activated_by); `fk_fee_configs_created_by`(created_by); `fk_fee_configs_restaurant`(restaurant_id); `idx_fee_configs_lookup`(status, restaurant_id, effective_from)
- **CHECK:**
  - `chk_fee_configs_amounts`: `((delivery_fee_flat >= 0) and (delivery_fee_per_km >= 0) and (free_distance_km >= 0))`
  - `chk_fee_configs_period`: `((effective_to is null) or (effective_to > effective_from))`
  - `chk_fee_configs_rates`: `((shipper_share_rate between 0 and 1) and (platform_commission_rate between 0 and 1))`
- **Trigger:** `trg_fee_configs_bu_immutable` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `name` | `varchar(120)` |  |  |  | Tên |
| 3 | `restaurant_id` | `bigint unsigned` | ✓ | NULL | FK | NULL: áp dụng toàn hệ thống; có giá trị: cấu hình riêng (ghi đè) cho nhà hàng đó |
| 4 | `formula_code` | `varchar(40)` |  | `FLAT_FEE_PERCENT_COMMISSION` |  | Mã công thức; Backend chọn bộ tính (FeeCalculator) theo mã này. Thêm công thức mới = thêm mã + cài đặt, không đổi schema |
| 5 | `delivery_fee_flat` | `decimal(12,2)` |  |  |  | Phí giao hàng cố định (VND) |
| 6 | `delivery_fee_per_km` | `decimal(12,2)` |  | `0.00` |  | Dự phòng cho công thức tính theo km (v1 = 0) |
| 7 | `free_distance_km` | `decimal(6,2)` |  | `0.00` |  | Dự phòng: quãng đường đã gồm trong phí (v1 = 0) |
| 8 | `shipper_share_rate` | `decimal(5,4)` |  | `1.0000` |  | Tỷ lệ phí giao hàng chuyển cho shipper (1.0000 = 100%) |
| 9 | `platform_commission_rate` | `decimal(5,4)` |  |  |  | Hoa hồng nền tảng trên tiền món ăn (subtotal), 0.1000 = 10% |
| 10 | `status` | `enum('DRAFT','ACTIVE','ARCHIVED')` |  | `DRAFT` |  | DRAFT chỉnh sửa được; ACTIVE đang áp dụng (bất biến); ARCHIVED đã thay thế (bất biến) |
| 11 | `effective_from` | `datetime(3)` |  |  |  | Hiệu lực từ (UTC) |
| 12 | `effective_to` | `datetime(3)` | ✓ | NULL |  | Hiệu lực đến (UTC) |
| 13 | `note` | `varchar(500)` | ✓ | NULL |  | Ghi chú |
| 14 | `created_by` | `bigint unsigned` | ✓ | NULL | FK | Người tạo → `users.id` |
| 15 | `activated_by` | `bigint unsigned` | ✓ | NULL | FK | Tham chiếu → `users.id` |
| 16 | `activated_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm kích hoạt (UTC) |
| 17 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 18 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 19 | `active_scope_key` | `bigint unsigned` | ✓ | *(sinh tự động)* | UK | UNIQUE: mỗi phạm vi (toàn hệ thống hoặc 1 nhà hàng) chỉ có 1 cấu hình ACTIVE |

### coupons

**Khuyến mãi do Admin quản lý**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `created_by` → `users.id` (ON DELETE SET NULL) – `fk_coupons_created_by`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_coupons_restaurant`
- **Unique:** `uk_coupons_code`(code)
- **Index:** `fk_coupons_created_by`(created_by); `fk_coupons_restaurant`(restaurant_id); `idx_coupons_status_period`(status, starts_at, ends_at)
- **CHECK:**
  - `chk_coupons_amounts`: `((min_order_amount >= 0) and ((max_discount_amount is null) or (max_discount_amount >= 0)))`
  - `chk_coupons_period`: `(ends_at > starts_at)`
  - `chk_coupons_usage`: `((usage_limit_per_user >= 1) and ((usage_limit_total is null) or (used_count <= usage_limit_total)))`
  - `chk_coupons_value`: `((discount_value > 0) and ((discount_type <> 'PERCENT') or (discount_value <= 100)))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `code` | `varchar(40)` |  |  | UK | Mã nhập bởi khách; so sánh không phân biệt hoa thường/dấu |
| 3 | `description` | `varchar(300)` | ✓ | NULL |  | Mô tả |
| 4 | `discount_type` | `enum('PERCENT','FIXED_AMOUNT')` |  |  |  | Kiểu giảm giá |
| 5 | `discount_value` | `decimal(12,2)` |  |  |  | PERCENT: 0-100; FIXED_AMOUNT: số tiền VND |
| 6 | `max_discount_amount` | `decimal(12,2)` | ✓ | NULL |  | Trần giảm giá khi dùng PERCENT |
| 7 | `min_order_amount` | `decimal(12,2)` |  | `0.00` |  | Áp dụng khi subtotal >= giá trị này |
| 8 | `restaurant_id` | `bigint unsigned` | ✓ | NULL | FK | NULL: dùng cho mọi nhà hàng |
| 9 | `usage_limit_total` | `int unsigned` | ✓ | NULL |  | NULL: không giới hạn tổng lượt |
| 10 | `usage_limit_per_user` | `int unsigned` |  | `1` |  | Giới hạn lượt dùng mỗi người |
| 11 | `used_count` | `int unsigned` |  | `0` |  | Bộ đếm lượt dùng (tăng nguyên tử: UPDATE ... WHERE used_count < usage_limit_total) |
| 12 | `starts_at` | `datetime(3)` |  |  |  | Bắt đầu hiệu lực (UTC) |
| 13 | `ends_at` | `datetime(3)` |  |  |  | Hết hiệu lực (UTC) |
| 14 | `status` | `enum('DRAFT','ACTIVE','DISABLED')` |  | `DRAFT` |  | Trạng thái |
| 15 | `created_by` | `bigint unsigned` | ✓ | NULL | FK | Người tạo → `users.id` |
| 16 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 17 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### coupon_usages

**Lịch sử dùng mã: mỗi đơn tối đa 1 mã (v1)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `coupon_id` → `coupons.id` (ON DELETE RESTRICT) – `fk_coupon_usages_coupon`
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_coupon_usages_order`
  - `user_id` → `users.id` (ON DELETE RESTRICT) – `fk_coupon_usages_user`
- **Unique:** `uk_coupon_usages_order`(order_id)
- **Index:** `fk_coupon_usages_user`(user_id); `idx_coupon_usages_coupon_user`(coupon_id, user_id, status)
- **CHECK:**
  - `chk_coupon_usages_amount`: `(discount_amount >= 0)`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `coupon_id` | `bigint unsigned` |  |  | FK | Mã khuyến mãi → `coupons.id` |
| 3 | `user_id` | `bigint unsigned` |  |  | FK | Người dùng → `users.id` |
| 4 | `order_id` | `bigint unsigned` |  |  | FK,UK | Đơn hàng → `orders.id` |
| 5 | `discount_amount` | `decimal(12,2)` |  |  |  | Số tiền giảm giá |
| 6 | `status` | `enum('APPLIED','RELEASED')` |  | `APPLIED` |  | RELEASED: đơn bị hủy nên hoàn lại lượt dùng |
| 7 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 8 | `released_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm hoàn lại lượt dùng (UTC) |

### orders

**Đơn hàng. Bất biến về tiền/khách/nhà hàng sau khi tạo; chỉ trạng thái thay đổi theo order_status_transitions**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `address_id` → `user_addresses.id` (ON DELETE SET NULL) – `fk_orders_address`
  - `coupon_id` → `coupons.id` (ON DELETE RESTRICT) – `fk_orders_coupon`
  - `customer_id` → `users.id` (ON DELETE RESTRICT) – `fk_orders_customer`
  - `fee_config_id` → `fee_configs.id` (ON DELETE RESTRICT) – `fk_orders_fee_config`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_orders_restaurant`
- **Unique:** `uk_orders_code`(order_code); `uk_orders_customer_idem`(customer_id, idempotency_key)
- **Index:** `fk_orders_address`(address_id); `fk_orders_coupon`(coupon_id); `fk_orders_fee_config`(fee_config_id); `idx_orders_completed`(restaurant_id, status, completed_at); `idx_orders_confirm_deadline`(status, confirm_deadline_at); `idx_orders_customer_date`(customer_id, placed_at); `idx_orders_restaurant_status`(restaurant_id, status, placed_at); `idx_orders_status_date`(status, placed_at)
- **CHECK:**
  - `chk_orders_amounts`: `((subtotal >= 0) and (delivery_fee >= 0) and (discount_amount >= 0) and (total_amount >= 0) and (discount_amount <= subtotal))`
  - `chk_orders_cancel`: `((status not in ('CANCELLED','EXPIRED')) or ((cancellation_reason is not null) and (cancel_actor is not null)))`
  - `chk_orders_commission`: `((platform_commission between 0 and subtotal) and (restaurant_payout = (subtotal - platform_commission)) and (abs((platform_commission - (subtotal * platform_commission_rate))) < 1))`
  - `chk_orders_geo`: `(((delivery_latitude is null) or (delivery_latitude between -(90) and 90)) and ((delivery_longitude is null) or (delivery_longitude between -(180) and 180)))`
  - `chk_orders_rates`: `((platform_commission_rate between 0 and 1) and (shipper_share_rate between 0 and 1))`
  - `chk_orders_shipper_payout`: `((shipper_payout between 0 and delivery_fee) and (abs((shipper_payout - (delivery_fee * shipper_share_rate))) < 1))`
  - `chk_orders_total`: `(total_amount = ((subtotal + delivery_fee) - discount_amount))`
- **Trigger:** `trg_orders_bd_forbidden` (BEFORE DELETE); `trg_orders_bi_gate` (BEFORE INSERT); `trg_orders_bu_fee_snapshot` (BEFORE UPDATE); `trg_orders_bu_guard` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `order_code` | `varchar(40)` |  |  | UK | Mã hiển thị, vd FL20261209-000123 |
| 3 | `customer_id` | `bigint unsigned` |  |  | FK | Khách hàng → `users.id` |
| 4 | `restaurant_id` | `bigint unsigned` |  |  | FK | v1: mỗi đơn đúng 1 nhà hàng |
| 5 | `restaurant_name_snapshot` | `varchar(180)` |  |  |  | Tên nhà hàng tại thời điểm đặt |
| 6 | `address_id` | `bigint unsigned` | ✓ | NULL | FK | Tham chiếu sổ địa chỉ (chỉ để tra cứu); dữ liệu giao hàng thật nằm ở các cột snapshot |
| 7 | `recipient_name` | `varchar(120)` |  |  |  | Tên người nhận |
| 8 | `recipient_phone` | `varchar(20)` |  |  |  | SĐT người nhận |
| 9 | `delivery_address_snapshot` | `varchar(600)` |  |  |  | Địa chỉ giao tại thời điểm đặt |
| 10 | `delivery_latitude` | `decimal(10,7)` | ✓ | NULL |  | Vĩ độ điểm giao |
| 11 | `delivery_longitude` | `decimal(10,7)` | ✓ | NULL |  | Kinh độ điểm giao |
| 12 | `distance_km` | `decimal(6,2)` | ✓ | NULL |  | Khoảng cách ước lượng nhà hàng - khách (snapshot) |
| 13 | `distance_source` | `enum('HAVERSINE','OSRM')` | ✓ | NULL |  | Cách tính khoảng cách: HAVERSINE (đường chim bay) hoặc OSRM (tuyến thực tế, tương lai) |
| 14 | `coupon_id` | `bigint unsigned` | ✓ | NULL | FK | Mã khuyến mãi → `coupons.id` |
| 15 | `fee_config_id` | `bigint unsigned` | ✓ | NULL | FK | Cấu hình phí đã dùng khi tính đơn (NULL: đơn cũ trước khi có cấu hình) |
| 16 | `fee_formula_code` | `varchar(40)` | ✓ | NULL |  | Mã công thức phí |
| 17 | `subtotal` | `decimal(12,2)` |  |  |  | Tổng line_total của order_items - Backend tính |
| 18 | `delivery_fee` | `decimal(12,2)` |  | `0.00` |  | Phí giao hàng |
| 19 | `discount_amount` | `decimal(12,2)` |  | `0.00` |  | Số tiền giảm giá |
| 20 | `total_amount` | `decimal(12,2)` |  |  |  | = subtotal + delivery_fee - discount_amount (được CHECK) |
| 21 | `platform_commission_rate` | `decimal(5,4)` |  |  |  | Snapshot tỷ lệ hoa hồng |
| 22 | `platform_commission` | `decimal(12,2)` |  |  |  | Hoa hồng nền tảng thu trên tiền món (snapshot) |
| 23 | `restaurant_payout` | `decimal(12,2)` |  |  |  | Số tiền nhà hàng được nhận = subtotal - platform_commission (snapshot) |
| 24 | `shipper_share_rate` | `decimal(5,4)` |  |  |  | Snapshot tỷ lệ phí giao chuyển cho shipper |
| 25 | `shipper_payout` | `decimal(12,2)` |  |  |  | Số tiền shipper được nhận (snapshot) |
| 26 | `note` | `varchar(1000)` | ✓ | NULL |  | Ghi chú |
| 27 | `status` | `enum('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED')` |  | `PENDING_CONFIRMATION` |  | Trạng thái |
| 28 | `cancel_actor` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` | ✓ | NULL |  | Ai hủy đơn |
| 29 | `cancellation_reason` | `varchar(500)` | ✓ | NULL |  | Lý do hủy |
| 30 | `idempotency_key` | `varchar(64)` | ✓ | NULL |  | Client gửi header Idempotency-Key để chống tạo trùng đơn khi retry |
| 31 | `placed_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm đặt đơn (UTC) |
| 32 | `confirm_deadline_at` | `datetime(3)` | ✓ | NULL |  | Hạn nhà hàng phải xác nhận (snapshot từ order.restaurant_confirm_timeout_minutes, mặc định 5 phút). Đơn online: đặt khi thanh toán PAID (lúc nhà hàng thấy đơn). Job chuyển PENDING_CONFIRMATION -> EXPIRED khi quá hạn |
| 33 | `confirmed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm nhà hàng xác nhận (UTC) |
| 34 | `completed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm đạt trạng thái cuối: DELIVERED / CANCELLED / DELIVERY_FAILED |
| 35 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### order_items

**Chi tiết đơn - snapshot tên/giá món**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `food_id` → `foods.id` (ON DELETE SET NULL) – `fk_order_items_food`
  - `order_id` → `orders.id` (ON DELETE CASCADE) – `fk_order_items_order`
- **Index:** `idx_order_items_food`(food_id); `idx_order_items_order`(order_id)
- **CHECK:**
  - `chk_order_items_values`: `((unit_price >= 0) and (quantity between 1 and 99) and (line_total = (unit_price * quantity)))`
- **Trigger:** `trg_order_items_bd_immutable` (BEFORE DELETE); `trg_order_items_bi_same_restaurant` (BEFORE INSERT); `trg_order_items_bu_immutable` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `order_id` | `bigint unsigned` |  |  | FK | Đơn hàng → `orders.id` |
| 3 | `food_id` | `bigint unsigned` | ✓ | NULL | FK | Tham chiếu món gốc (tra cứu); dữ liệu hiển thị lấy từ snapshot |
| 4 | `food_name_snapshot` | `varchar(200)` |  |  |  | Tên món tại thời điểm đặt |
| 5 | `food_image_snapshot` | `varchar(1000)` | ✓ | NULL |  | Ảnh món tại thời điểm đặt |
| 6 | `unit_price` | `decimal(12,2)` |  |  |  | Giá tại thời điểm đặt (snapshot) |
| 7 | `quantity` | `smallint unsigned` |  |  |  | Số lượng (1-99) |
| 8 | `line_total` | `decimal(12,2)` |  |  |  | = unit_price * quantity (được CHECK) |
| 9 | `note` | `varchar(255)` | ✓ | NULL |  | Ghi chú |

### order_status_transitions

**Máy trạng thái đơn hàng dạng dữ liệu: ai được chuyển từ trạng thái nào sang trạng thái nào. Backend đọc để phân quyền; trigger DB dùng làm chốt chặn cuối**

- **Khóa chính (PK):** `from_status`, `to_status`, `actor_role`
- **Khóa ngoại (FK):** không có

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `from_status` | `enum('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED')` |  |  | PK | Trạng thái nguồn |
| 2 | `to_status` | `enum('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED')` |  |  | PK | Trạng thái đích |
| 3 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  | PK | Vai trò người thực hiện |

### order_status_history

**Nhật ký trạng thái đơn - chỉ ghi thêm (append-only)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_order_history_order`
  - `actor_user_id` → `users.id` (ON DELETE SET NULL) – `fk_order_history_user`
- **Index:** `fk_order_history_user`(actor_user_id); `idx_order_history_order`(order_id, id)
- **Trigger:** `trg_order_history_bu_append_only` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Tăng đơn điệu: dùng làm số thứ tự sự kiện khi đồng bộ sau reconnect |
| 2 | `order_id` | `bigint unsigned` |  |  | FK | Đơn hàng → `orders.id` |
| 3 | `old_status` | `enum('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED')` | ✓ | NULL |  | Trạng thái trước |
| 4 | `new_status` | `enum('PENDING_CONFIRMATION','CONFIRMED','PREPARING','READY_FOR_PICKUP','PICKED_UP','DELIVERING','DELIVERED','CANCELLED','DELIVERY_FAILED','EXPIRED')` |  |  |  | Trạng thái sau |
| 5 | `actor_user_id` | `bigint unsigned` | ✓ | NULL | FK | NULL khi do hệ thống (timeout/auto) |
| 6 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  |  | Vai trò người thực hiện |
| 7 | `note` | `varchar(500)` | ✓ | NULL |  | Ghi chú |
| 8 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

---

## Nhóm: Delivery

### shipper_profiles

**Hồ sơ shipper 1-1 với users (user có role SHIPPER)**

- **Khóa chính (PK):** `user_id`
- **Khóa ngoại (FK):**
  - `reviewed_by` → `users.id` (ON DELETE SET NULL) – `fk_shipper_profiles_reviewer`
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_shipper_profiles_user`
- **Index:** `fk_shipper_profiles_reviewer`(reviewed_by); `idx_shipper_profiles_dispatch`(verification_status, is_available)
- **CHECK:**
  - `chk_shipper_profiles_available`: `((0 = is_available) or (verification_status = 'APPROVED'))`
  - `chk_shipper_profiles_max_concurrent`: `(max_concurrent_deliveries between 1 and 10)`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `user_id` | `bigint unsigned` |  |  | PK,FK | Người dùng → `users.id` |
| 2 | `vehicle_type` | `enum('MOTORBIKE','BICYCLE','CAR')` |  | `MOTORBIKE` |  | Loại phương tiện |
| 3 | `vehicle_plate` | `varchar(30)` | ✓ | NULL |  | Biển số xe |
| 4 | `max_concurrent_deliveries` | `tinyint unsigned` |  | `1` |  | Số chuyến hoạt động tối đa cùng lúc. v1 = 1 cho mọi shipper; nâng lên N để cho giao ghép, không cần đổi schema |
| 5 | `is_available` | `tinyint(1)` |  | `0` |  | Shipper bật/tắt nhận đơn. Chỉ được bật khi đã APPROVED |
| 6 | `verification_status` | `enum('PENDING','APPROVED','REJECTED','SUSPENDED')` |  | `PENDING` |  | Trạng thái duyệt hồ sơ |
| 7 | `verification_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú duyệt hồ sơ |
| 8 | `reviewed_by` | `bigint unsigned` | ✓ | NULL | FK | Admin duyệt hồ sơ → `users.id` |
| 9 | `reviewed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm duyệt (UTC) |
| 10 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 11 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### shipper_documents

**Hồ sơ để admin duyệt shipper**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `asset_id` → `media_assets.id` (ON DELETE RESTRICT) – `fk_shipper_documents_asset`
  - `reviewed_by` → `users.id` (ON DELETE SET NULL) – `fk_shipper_documents_reviewer`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE CASCADE) – `fk_shipper_documents_shipper`
- **Index:** `fk_shipper_documents_asset`(asset_id); `fk_shipper_documents_reviewer`(reviewed_by); `idx_shipper_documents_shipper`(shipper_id, doc_type); `idx_shipper_documents_status`(status)
- **Trigger:** `trg_shipper_documents_bi_private` (BEFORE INSERT); `trg_shipper_documents_bu_private` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `shipper_id` | `bigint unsigned` |  |  | FK | Shipper → `shipper_profiles.user_id` |
| 3 | `doc_type` | `enum('NATIONAL_ID','DRIVER_LICENSE','VEHICLE_REGISTRATION','PORTRAIT','OTHER')` |  |  |  | Loại hồ sơ |
| 4 | `file_url` | `varchar(1000)` |  |  |  | URL file trong kho riêng tư |
| 5 | `asset_id` | `bigint unsigned` | ✓ | NULL | FK | Hồ sơ PHẢI là asset PRIVATE (trigger kiểm tra) |
| 6 | `status` | `enum('PENDING','APPROVED','REJECTED')` |  | `PENDING` |  | Trạng thái |
| 7 | `reviewed_by` | `bigint unsigned` | ✓ | NULL | FK | Admin duyệt hồ sơ → `users.id` |
| 8 | `reviewed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm duyệt (UTC) |
| 9 | `review_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú của người duyệt |
| 10 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 11 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### deliveries

**Giao hàng 1-1 với đơn. Tạo khi nhà hàng xác nhận đơn. Chỉ shipper_id mới được cập nhật tiến trình**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_deliveries_order`
  - `return_confirmed_by` → `users.id` (ON DELETE SET NULL) – `fk_deliveries_return_confirmed_by`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE RESTRICT) – `fk_deliveries_shipper`
- **Unique:** `uk_deliveries_open_attempt`(open_attempt_key); `uk_deliveries_order_attempt`(order_id, attempt_no); `uk_deliveries_shipper_slot`(shipper_id, slot_no)
- **Index:** `fk_deliveries_return_confirmed_by`(return_confirmed_by); `idx_deliveries_shipper_status`(shipper_id, status, created_at); `idx_deliveries_status`(status, created_at)
- **CHECK:**
  - `chk_deliveries_active_has_shipper`: `((status not in ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED')) or (shipper_id is not null))`
  - `chk_deliveries_attempt_no`: `(attempt_no between 1 and 10)`
  - `chk_deliveries_earning`: `(shipper_earning >= 0)`
  - `chk_deliveries_failed_reason`: `((status not in ('FAILED','RETURNED')) or (failure_reason is not null))`
  - `chk_deliveries_returned`: `((status <> 'RETURNED') or (returned_at is not null))`
  - `chk_deliveries_slot_matches_status`: `((status in ('ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','FAILED')) = (slot_no is not null))`
  - `chk_deliveries_slot_range`: `((slot_no is null) or (slot_no between 1 and 10))`
  - `chk_deliveries_waiting_no_shipper`: `((status <> 'WAITING_FOR_ASSIGNMENT') or (shipper_id is null))`
- **Trigger:** `trg_deliveries_bi_attempt` (BEFORE INSERT); `trg_deliveries_bi_slot` (BEFORE INSERT); `trg_deliveries_bu_slot` (BEFORE UPDATE); `trg_deliveries_bu_transition` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `order_id` | `bigint unsigned` |  |  | FK | Đơn hàng → `orders.id` |
| 3 | `attempt_no` | `tinyint unsigned` |  | `1` |  | Lần giao thứ mấy của đơn (1 = lần đầu). Hỗ trợ giao lại nhiều lần, giới hạn ở system_settings delivery.max_attempts_per_order |
| 4 | `shipper_id` | `bigint unsigned` | ✓ | NULL | FK | Shipper đang/đã được phân công; NULL khi chưa có |
| 5 | `slot_no` | `tinyint unsigned` | ✓ | NULL |  | Ô (slot) mà chuyến đang chiếm của shipper, 1..max_concurrent_deliveries. NULL khi chưa nhận hoặc đã kết thúc (DELIVERED/FAILED/CANCELLED) = giải phóng ô |
| 6 | `status` | `enum('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')` |  | `WAITING_FOR_ASSIGNMENT` |  | Trạng thái |
| 7 | `shipper_earning` | `decimal(12,2)` |  | `0.00` |  | Thu nhập của shipper cho chuyến này (snapshot lúc phân công) |
| 8 | `assigned_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm phân công (UTC) |
| 9 | `accepted_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm shipper chấp nhận (UTC) |
| 10 | `picked_up_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm lấy món (UTC) |
| 11 | `delivered_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm giao thành công (UTC) |
| 12 | `failed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm báo giao thất bại (UTC) |
| 13 | `returned_at` | `datetime(3)` | ✓ | NULL |  | Nhà hàng/Admin xác nhận đã nhận lại món: chuyến được ĐÓNG, shipper mới được nhận đơn mới |
| 14 | `return_confirmed_by` | `bigint unsigned` | ✓ | NULL | FK | Người xác nhận đã nhận lại món → `users.id` |
| 15 | `failure_reason` | `varchar(500)` | ✓ | NULL |  | Lý do giao thất bại |
| 16 | `return_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú khi nhận lại món |
| 17 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 18 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 19 | `open_attempt_key` | `bigint unsigned` | ✓ | *(sinh tự động)* | UK | UNIQUE: mỗi đơn tối đa 1 lần giao đang mở (chưa DELIVERED/RETURNED/CANCELLED) |

### delivery_assignment_attempts

**Lịch sử mỗi lần Admin (hoặc điều phối tự động) giao cho shipper xác nhận; từ chối/quá hạn thì Admin phân công lại**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `assigned_by_user_id` → `users.id` (ON DELETE SET NULL) – `fk_assignment_assigned_by`
  - `delivery_id` → `deliveries.id` (ON DELETE RESTRICT) – `fk_assignment_delivery`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE RESTRICT) – `fk_assignment_shipper`
- **Unique:** `uk_assignment_open_offer`(open_offer_key)
- **Index:** `fk_assignment_assigned_by`(assigned_by_user_id); `idx_assignment_delivery`(delivery_id, status); `idx_assignment_expiry`(status, expires_at); `idx_assignment_shipper`(shipper_id, status, offered_at)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `delivery_id` | `bigint unsigned` |  |  | FK | Giao hàng → `deliveries.id` |
| 3 | `shipper_id` | `bigint unsigned` |  |  | FK | Shipper → `shipper_profiles.user_id` |
| 4 | `status` | `enum('OFFERED','ACCEPTED','REJECTED','EXPIRED','CANCELLED')` |  | `OFFERED` |  | Trạng thái |
| 5 | `offered_by` | `enum('SYSTEM','ADMIN')` |  | `SYSTEM` |  | Ai gửi lời mời |
| 6 | `assigned_by_user_id` | `bigint unsigned` | ✓ | NULL | FK | Admin đã chọn shipper (NULL khi do hệ thống điều phối tự động trong tương lai) |
| 7 | `strategy` | `varchar(40)` |  | `MANUAL_ADMIN` |  | Chiến lược chọn shipper: MANUAL_ADMIN (v1), mở rộng AUTO_NEAREST... không cần đổi schema |
| 8 | `offered_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm gửi lời mời (UTC) |
| 9 | `expires_at` | `datetime(3)` |  |  |  | Quá hạn không phản hồi -> EXPIRED -> mời shipper khác |
| 10 | `responded_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm phản hồi (UTC) |
| 11 | `reject_reason` | `varchar(300)` | ✓ | NULL |  | Lý do từ chối |
| 12 | `note` | `varchar(300)` | ✓ | NULL |  | Ghi chú |
| 13 | `open_offer_key` | `bigint unsigned` | ✓ | *(sinh tự động)* | UK | UNIQUE: mỗi giao hàng tối đa 1 lời mời đang chờ phản hồi |

### delivery_status_transitions

**Máy trạng thái giao hàng dạng dữ liệu (ai chuyển từ đâu sang đâu); trigger deliveries làm chốt chặn cuối**

- **Khóa chính (PK):** `from_status`, `to_status`, `actor_role`
- **Khóa ngoại (FK):** không có

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `from_status` | `enum('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')` |  |  | PK | Trạng thái nguồn |
| 2 | `to_status` | `enum('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')` |  |  | PK | Trạng thái đích |
| 3 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  | PK | Vai trò người thực hiện |

### delivery_status_history

**Nhật ký trạng thái giao hàng - chỉ ghi thêm (append-only)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `actor_user_id` → `users.id` (ON DELETE SET NULL) – `fk_delivery_history_actor`
  - `delivery_id` → `deliveries.id` (ON DELETE RESTRICT) – `fk_delivery_history_delivery`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE SET NULL) – `fk_delivery_history_shipper`
- **Index:** `fk_delivery_history_actor`(actor_user_id); `fk_delivery_history_shipper`(shipper_id); `idx_delivery_history_delivery`(delivery_id, id)
- **Trigger:** `trg_delivery_history_bu_append_only` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `delivery_id` | `bigint unsigned` |  |  | FK | Giao hàng → `deliveries.id` |
| 3 | `shipper_id` | `bigint unsigned` | ✓ | NULL | FK | Shipper → `shipper_profiles.user_id` |
| 4 | `old_status` | `enum('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')` | ✓ | NULL |  | Trạng thái trước |
| 5 | `new_status` | `enum('WAITING_FOR_ASSIGNMENT','ASSIGNED','ACCEPTED','PICKED_UP','DELIVERING','DELIVERED','FAILED','RETURNED','CANCELLED')` |  |  |  | Trạng thái sau |
| 6 | `actor_user_id` | `bigint unsigned` | ✓ | NULL | FK | Người thực hiện → `users.id` |
| 7 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  |  | Vai trò người thực hiện |
| 8 | `note` | `varchar(500)` | ✓ | NULL |  | Ghi chú |
| 9 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### shipper_current_locations

**Vị trí mới nhất của shipper (1 dòng/shipper, UPSERT)**

- **Khóa chính (PK):** `shipper_id`
- **Khóa ngoại (FK):**
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE CASCADE) – `fk_shipper_loc_shipper`
- **CHECK:**
  - `chk_shipper_loc_geo`: `((latitude between -(90) and 90) and (longitude between -(180) and 180))`
  - `chk_shipper_loc_heading`: `((heading is null) or (heading < 360))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `shipper_id` | `bigint unsigned` |  |  | PK,FK | Shipper → `shipper_profiles.user_id` |
| 2 | `latitude` | `decimal(10,7)` |  |  |  | Vĩ độ (WGS84) |
| 3 | `longitude` | `decimal(10,7)` |  |  |  | Kinh độ (WGS84) |
| 4 | `heading` | `smallint unsigned` | ✓ | NULL |  | Hướng 0-359 độ |
| 5 | `speed_kmh` | `decimal(6,2)` | ✓ | NULL |  | Tốc độ (km/h) |
| 6 | `recorded_at` | `datetime(3)` |  |  |  | Thời điểm ghi nhận (UTC) |

### shipper_location_history

**Lịch sử vị trí theo đơn (cần chính sách xóa dữ liệu cũ)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `order_id` → `orders.id` (ON DELETE SET NULL) – `fk_shipper_hist_order`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE CASCADE) – `fk_shipper_hist_shipper`
- **Index:** `idx_shipper_hist_order_time`(order_id, recorded_at); `idx_shipper_hist_shipper_time`(shipper_id, recorded_at)
- **CHECK:**
  - `chk_shipper_hist_geo`: `((latitude between -(90) and 90) and (longitude between -(180) and 180))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `shipper_id` | `bigint unsigned` |  |  | FK | Shipper → `shipper_profiles.user_id` |
| 3 | `order_id` | `bigint unsigned` | ✓ | NULL | FK | Đơn hàng → `orders.id` |
| 4 | `latitude` | `decimal(10,7)` |  |  |  | Vĩ độ (WGS84) |
| 5 | `longitude` | `decimal(10,7)` |  |  |  | Kinh độ (WGS84) |
| 6 | `recorded_at` | `datetime(3)` |  |  |  | Thời điểm ghi nhận (UTC) |

---

## Nhóm: Payments

### payment_methods

**Danh mục phương thức thanh toán**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):** không có
- **Unique:** `uk_payment_methods_code`(code)
- **CHECK:**
  - `chk_payment_methods_online_verified`: `(((0 = is_online) or (0 = is_active)) or ((credentials_verified_at is not null) and (environment is not null)))`

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `code` | `varchar(30)` |  |  | UK | COD, MOMO, BANK_GATEWAY |
| 3 | `name` | `varchar(100)` |  |  |  | Tên |
| 4 | `provider` | `varchar(50)` | ✓ | NULL |  | Nhà cung cấp cổng (MOMO, ...). NULL với COD. Khóa bí mật nằm ở .env, KHÔNG ở DB |
| 5 | `is_online` | `tinyint(1)` |  | `0` |  | Thanh toán trực tuyến |
| 6 | `refund_mode` | `enum('NONE','GATEWAY_API','MANUAL_TRANSFER')` |  | `MANUAL_TRANSFER` |  | Cách hoàn tiền: NONE (COD); GATEWAY_API (gọi API hoàn tiền của cổng, chỉ bật sau khi đã xác minh cổng hỗ trợ); MANUAL_TRANSFER (kế toán chuyển khoản thủ công và ghi mã giao dịch) |
| 7 | `is_active` | `tinyint(1)` |  | `1` |  | Đang hoạt động |
| 8 | `environment` | `enum('SANDBOX','PRODUCTION')` | ✓ | NULL |  | Môi trường credentials đang dùng |
| 9 | `credentials_verified_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm Backend gọi thử cổng thành công bằng credentials thật (sandbox/production). NULL = chưa có credentials hoặc chưa xác minh |
| 10 | `sort_order` | `int` |  | `0` |  | Thứ tự hiển thị (nhỏ hiển thị trước) |
| 11 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 12 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### payments

**Thanh toán 1-1 với đơn (thử lại thanh toán = thêm payment_transactions, không tạo payments mới)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `collected_by` → `users.id` (ON DELETE SET NULL) – `fk_payments_collected_by`
  - `method_id` → `payment_methods.id` (ON DELETE RESTRICT) – `fk_payments_method`
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_payments_order`
- **Unique:** `uk_payments_order`(order_id); `uk_payments_provider_order`(provider_order_code)
- **Index:** `fk_payments_collected_by`(collected_by); `fk_payments_method`(method_id); `idx_payments_pending_expiry`(status, expires_at); `idx_payments_status`(status, created_at)
- **CHECK:**
  - `chk_payments_amount`: `(amount >= 0)`
  - `chk_payments_paid_at`: `((status not in ('PAID','PARTIALLY_REFUNDED','REFUNDED')) or (paid_at is not null))`
  - `chk_payments_refund`: `((refunded_amount >= 0) and (refunded_amount <= amount))`
  - `chk_payments_refund_reserved`: `(refund_reserved_amount between 0 and amount)`
  - `chk_payments_refund_status`: `(((status <> 'REFUNDED') or (refunded_amount = amount)) and ((status <> 'PARTIALLY_REFUNDED') or ((refunded_amount > 0) and (refunded_amount < amount))))`
- **Trigger:** `trg_payments_bd_forbidden` (BEFORE DELETE); `trg_payments_bi_amount` (BEFORE INSERT); `trg_payments_bu_transition` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `order_id` | `bigint unsigned` |  |  | FK,UK | Đơn hàng → `orders.id` |
| 3 | `method_id` | `bigint unsigned` |  |  | FK | Phương thức thanh toán → `payment_methods.id` |
| 4 | `amount` | `decimal(12,2)` |  |  |  | Phải bằng orders.total_amount (trigger kiểm tra) |
| 5 | `status` | `enum('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')` |  | `PENDING` |  | Trạng thái |
| 6 | `refunded_amount` | `decimal(12,2)` |  | `0.00` |  | Tổng tiền đã hoàn |
| 7 | `refund_reserved_amount` | `decimal(12,2)` |  | `0.00` |  | Tổng các yêu cầu hoàn tiền còn hiệu lực (REQUESTED/APPROVED/PROCESSING/COMPLETED/FAILED). Do trigger duy trì; kiểm tra trên dòng payments đã khóa nên an toàn khi nhiều yêu cầu đồng thời |
| 8 | `provider_order_code` | `varchar(120)` | ✓ | NULL | UK | Mã đơn gửi sang cổng thanh toán |
| 9 | `collected_by` | `bigint unsigned` | ✓ | NULL | FK | COD: shipper thu tiền mặt |
| 10 | `expires_at` | `datetime(3)` | ✓ | NULL |  | Hạn thanh toán online; quá hạn -> EXPIRED |
| 11 | `paid_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm thanh toán thành công (UTC) |
| 12 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 13 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### payment_transactions

**Từng lần gọi cổng thanh toán (thu tiền/hoàn tiền)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `payment_id` → `payments.id` (ON DELETE RESTRICT) – `fk_payment_tx_payment`
- **Unique:** `uk_payment_tx_provider_tx`(provider, provider_transaction_id, type); `uk_payment_tx_request`(request_reference)
- **Index:** `idx_payment_tx_payment`(payment_id, created_at)
- **CHECK:**
  - `chk_payment_tx_amount`: `(amount > 0)`
- **Trigger:** `trg_payment_tx_bd_forbidden` (BEFORE DELETE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `payment_id` | `bigint unsigned` |  |  | FK | Thanh toán → `payments.id` |
| 3 | `type` | `enum('CHARGE','REFUND')` |  | `CHARGE` |  | Loại |
| 4 | `provider` | `varchar(50)` | ✓ | NULL |  | Nhà cung cấp cổng thanh toán |
| 5 | `request_reference` | `varchar(150)` |  |  | UK | Mã yêu cầu do Backend sinh (idempotency key gửi cổng thanh toán) |
| 6 | `provider_transaction_id` | `varchar(150)` | ✓ | NULL |  | Mã giao dịch phía cổng thanh toán |
| 7 | `amount` | `decimal(12,2)` |  |  |  | Số tiền (VND) |
| 8 | `status` | `enum('INITIATED','SUCCESS','FAILED','EXPIRED','REVERSED')` |  | `INITIATED` |  | Trạng thái |
| 9 | `response_code` | `varchar(80)` | ✓ | NULL |  | Mã phản hồi của cổng |
| 10 | `response_message` | `varchar(500)` | ✓ | NULL |  | Thông điệp phản hồi của cổng |
| 11 | `raw_response` | `json` | ✓ | NULL |  | Đã loại dữ liệu nhạy cảm/chữ ký |
| 12 | `payment_url` | `varchar(1000)` | ✓ | NULL |  | Link trang thanh toán của cổng |
| 13 | `deeplink` | `varchar(1000)` | ✓ | NULL |  | Deeplink mở ứng dụng ví (MoMo...) |
| 14 | `qr_payload` | `text` | ✓ | NULL |  | Chuỗi dữ liệu mã QR (VietQR/PayOS...) để app vẽ mã QR; không chứa bí mật |
| 15 | `expires_at` | `datetime(3)` | ✓ | NULL |  | Hạn thanh toán của giao dịch này |
| 16 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 17 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### payment_webhook_events

**Nhật ký callback cổng thanh toán - nền tảng của idempotency**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):** không có
- **Unique:** `uk_webhook_provider_event`(provider, dedupe_key)
- **Index:** `idx_webhook_received`(received_at); `idx_webhook_request`(request_reference)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `provider` | `varchar(50)` |  |  |  | Nhà cung cấp cổng thanh toán |
| 3 | `event_id` | `varchar(150)` |  |  |  | Mã giao dịch/sự kiện duy nhất do cổng gửi |
| 4 | `request_reference` | `varchar(150)` | ✓ | NULL |  | Mã yêu cầu duy nhất (idempotency) |
| 5 | `signature_valid` | `tinyint(1)` |  |  |  | Chữ ký callback hợp lệ |
| 6 | `process_status` | `enum('RECEIVED','PROCESSED','IGNORED_DUPLICATE','REJECTED_BAD_SIGNATURE','FAILED')` |  | `RECEIVED` |  | Trạng thái xử lý |
| 7 | `payload` | `json` | ✓ | NULL |  | Đã loại dữ liệu nhạy cảm |
| 8 | `error_message` | `varchar(500)` | ✓ | NULL |  | Thông báo lỗi |
| 9 | `dedupe_key` | `varchar(150)` | ✓ | *(sinh tự động)* |  | Chỉ sự kiện có chữ ký hợp lệ mới tham gia UNIQUE: kẻ tấn công không thể chặn callback thật bằng event_id giả |
| 10 | `received_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm nhận (UTC) |
| 11 | `processed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xử lý xong (UTC) |

### payment_status_transitions

**Máy trạng thái thanh toán dạng dữ liệu; trigger payments làm chốt chặn cuối**

- **Khóa chính (PK):** `from_status`, `to_status`, `actor_role`
- **Khóa ngoại (FK):** không có

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `from_status` | `enum('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')` |  |  | PK | Trạng thái nguồn |
| 2 | `to_status` | `enum('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')` |  |  | PK | Trạng thái đích |
| 3 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  | PK | Vai trò người thực hiện |

### payment_status_history

**Nhật ký trạng thái thanh toán - chỉ ghi thêm (append-only)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `actor_user_id` → `users.id` (ON DELETE SET NULL) – `fk_payment_history_actor`
  - `payment_id` → `payments.id` (ON DELETE RESTRICT) – `fk_payment_history_payment`
- **Index:** `fk_payment_history_actor`(actor_user_id); `idx_payment_history_payment`(payment_id, id)
- **Trigger:** `trg_payment_history_bu_append_only` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `payment_id` | `bigint unsigned` |  |  | FK | Thanh toán → `payments.id` |
| 3 | `old_status` | `enum('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')` | ✓ | NULL |  | Trạng thái trước |
| 4 | `new_status` | `enum('PENDING','PROCESSING','PAID','FAILED','EXPIRED','CANCELLED','PARTIALLY_REFUNDED','REFUNDED')` |  |  |  | Trạng thái sau |
| 5 | `actor_user_id` | `bigint unsigned` | ✓ | NULL | FK | Người thực hiện → `users.id` |
| 6 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  |  | Vai trò người thực hiện |
| 7 | `note` | `varchar(500)` | ✓ | NULL |  | Ghi chú |
| 8 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### payment_refunds

**Yêu cầu hoàn tiền thanh toán online: yêu cầu -> duyệt -> xử lý -> hoàn tất, theo dõi từng bước**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `payment_id` → `payments.id` (ON DELETE RESTRICT) – `fk_payment_refunds_payment`
  - `processed_by` → `users.id` (ON DELETE SET NULL) – `fk_payment_refunds_processed_by`
  - `requested_by` → `users.id` (ON DELETE SET NULL) – `fk_payment_refunds_requested_by`
  - `reviewed_by` → `users.id` (ON DELETE SET NULL) – `fk_payment_refunds_reviewed_by`
  - `transaction_id` → `payment_transactions.id` (ON DELETE RESTRICT) – `fk_payment_refunds_tx`
- **Unique:** `uk_payment_refunds_request`(request_reference)
- **Index:** `fk_payment_refunds_processed_by`(processed_by); `fk_payment_refunds_requested_by`(requested_by); `fk_payment_refunds_reviewed_by`(reviewed_by); `fk_payment_refunds_tx`(transaction_id); `idx_payment_refunds_payment`(payment_id, status); `idx_payment_refunds_queue`(status, created_at)
- **CHECK:**
  - `chk_payment_refunds_amount`: `(amount > 0)`
  - `chk_payment_refunds_completed`: `((status <> 'COMPLETED') or ((completed_at is not null) and (((processing_mode = 'MANUAL_TRANSFER') and (manual_reference is not null)) or ((processing_mode = 'GATEWAY_API') and (provider_refund_id is not null)))))`
  - `chk_payment_refunds_failed`: `((status <> 'FAILED') or (failure_reason is not null))`
  - `chk_payment_refunds_rejected`: `((status <> 'REJECTED') or ((review_note is not null) and (reviewed_at is not null)))`
- **Trigger:** `trg_payment_refunds_ai_reserve` (AFTER INSERT); `trg_payment_refunds_au_release` (AFTER UPDATE); `trg_payment_refunds_bi_validate` (BEFORE INSERT); `trg_payment_refunds_bu_guard` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `payment_id` | `bigint unsigned` |  |  | FK | Thanh toán → `payments.id` |
| 3 | `amount` | `decimal(12,2)` |  |  |  | Số tiền hoàn (bất biến). Tổng các yêu cầu còn hiệu lực không được vượt số đã thu |
| 4 | `reason_code` | `enum('ORDER_EXPIRED','ORDER_CANCELLED','DELIVERY_FAILED','LATE_PAYMENT','CUSTOMER_REQUEST','OTHER')` |  |  |  | Mã lý do |
| 5 | `reason_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú lý do |
| 6 | `status` | `enum('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED')` |  | `REQUESTED` |  | Trạng thái |
| 7 | `processing_mode` | `enum('GATEWAY_API','MANUAL_TRANSFER')` |  | `MANUAL_TRANSFER` |  | Cách xử lý hoàn tiền |
| 8 | `request_reference` | `varchar(150)` |  |  | UK | Mã yêu cầu duy nhất (idempotency khi gọi cổng/tạo yêu cầu tự động) |
| 9 | `requested_by` | `bigint unsigned` | ✓ | NULL | FK | Người yêu cầu → `users.id` |
| 10 | `requested_by_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  |  | Vai trò người yêu cầu |
| 11 | `reviewed_by` | `bigint unsigned` | ✓ | NULL | FK | Người duyệt/từ chối (ADMIN_FINANCE hoặc SUPER_ADMIN); NULL khi hệ thống tự duyệt |
| 12 | `reviewed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm duyệt (UTC) |
| 13 | `review_note` | `varchar(500)` | ✓ | NULL |  | Ghi chú của người duyệt |
| 14 | `transaction_id` | `bigint unsigned` | ✓ | NULL | FK | Giao dịch REFUND ở payment_transactions (khi gọi cổng) |
| 15 | `provider_refund_id` | `varchar(150)` | ✓ | NULL |  | Mã hoàn tiền phía cổng (GATEWAY_API) |
| 16 | `manual_reference` | `varchar(150)` | ✓ | NULL |  | Mã giao dịch chuyển khoản thủ công (MANUAL_TRANSFER) |
| 17 | `processed_by` | `bigint unsigned` | ✓ | NULL | FK | Người xử lý → `users.id` |
| 18 | `completed_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm đạt trạng thái cuối (UTC) |
| 19 | `failure_reason` | `varchar(500)` | ✓ | NULL |  | Lý do giao thất bại |
| 20 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 21 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### refund_status_transitions

**Máy trạng thái hoàn tiền dạng dữ liệu**

- **Khóa chính (PK):** `from_status`, `to_status`, `actor_role`
- **Khóa ngoại (FK):** không có

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `from_status` | `enum('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED')` |  |  | PK | Trạng thái nguồn |
| 2 | `to_status` | `enum('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED')` |  |  | PK | Trạng thái đích |
| 3 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  | PK | Vai trò người thực hiện |

### payment_refund_history

**Nhật ký trạng thái hoàn tiền - chỉ ghi thêm (append-only)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `actor_user_id` → `users.id` (ON DELETE SET NULL) – `fk_refund_history_actor`
  - `refund_id` → `payment_refunds.id` (ON DELETE RESTRICT) – `fk_refund_history_refund`
- **Index:** `fk_refund_history_actor`(actor_user_id); `idx_refund_history_refund`(refund_id, id)
- **Trigger:** `trg_refund_history_bu_append_only` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `refund_id` | `bigint unsigned` |  |  | FK | Tham chiếu → `payment_refunds.id` |
| 3 | `old_status` | `enum('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED')` | ✓ | NULL |  | Trạng thái trước |
| 4 | `new_status` | `enum('REQUESTED','APPROVED','REJECTED','PROCESSING','COMPLETED','FAILED','CANCELLED')` |  |  |  | Trạng thái sau |
| 5 | `actor_user_id` | `bigint unsigned` | ✓ | NULL | FK | Người thực hiện → `users.id` |
| 6 | `actor_role` | `enum('CUSTOMER','RESTAURANT','SHIPPER','ADMIN','SYSTEM')` |  |  |  | Vai trò người thực hiện |
| 7 | `note` | `varchar(500)` | ✓ | NULL |  | Ghi chú |
| 8 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

---

## Nhóm: Reviews

### reviews

**Đánh giá đơn: nhà hàng (bắt buộc) và shipper (tùy chọn). Chỉ tạo khi đơn DELIVERED**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `customer_id` → `users.id` (ON DELETE RESTRICT) – `fk_reviews_customer`
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_reviews_order`
  - `restaurant_id` → `restaurants.id` (ON DELETE RESTRICT) – `fk_reviews_restaurant`
  - `shipper_id` → `shipper_profiles.user_id` (ON DELETE RESTRICT) – `fk_reviews_shipper`
- **Unique:** `uk_reviews_order`(order_id)
- **Index:** `idx_reviews_customer`(customer_id); `idx_reviews_restaurant`(restaurant_id, status, created_at); `idx_reviews_shipper`(shipper_id, status, created_at)
- **CHECK:**
  - `chk_reviews_restaurant_rating`: `(restaurant_rating between 1 and 5)`
  - `chk_reviews_shipper_rating`: `((shipper_rating is null) or ((shipper_rating between 1 and 5) and (shipper_id is not null)))`
- **Trigger:** `trg_reviews_bi_validate` (BEFORE INSERT)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `order_id` | `bigint unsigned` |  |  | FK,UK | Đơn hàng → `orders.id` |
| 3 | `customer_id` | `bigint unsigned` |  |  | FK | Khách hàng → `users.id` |
| 4 | `restaurant_id` | `bigint unsigned` |  |  | FK | Nhà hàng → `restaurants.id` |
| 5 | `shipper_id` | `bigint unsigned` | ✓ | NULL | FK | Shipper đã giao đơn (nếu khách đánh giá shipper) |
| 6 | `restaurant_rating` | `tinyint unsigned` |  |  |  | Điểm nhà hàng 1-5 |
| 7 | `shipper_rating` | `tinyint unsigned` | ✓ | NULL |  | Điểm shipper 1-5 |
| 8 | `comment` | `varchar(1500)` | ✓ | NULL |  | Nội dung nhận xét |
| 9 | `restaurant_reply` | `varchar(1500)` | ✓ | NULL |  | Phản hồi của nhà hàng |
| 10 | `replied_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm nhà hàng phản hồi (UTC) |
| 11 | `status` | `enum('VISIBLE','HIDDEN')` |  | `VISIBLE` |  | HIDDEN: admin kiểm duyệt ẩn đi |
| 12 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 13 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |

### review_items

**Đánh giá từng món trong đơn**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `food_id` → `foods.id` (ON DELETE SET NULL) – `fk_review_items_food`
  - `order_item_id` → `order_items.id` (ON DELETE RESTRICT) – `fk_review_items_order_item`
  - `review_id` → `reviews.id` (ON DELETE CASCADE) – `fk_review_items_review`
- **Unique:** `uk_review_items_order_item`(order_item_id)
- **Index:** `idx_review_items_food`(food_id); `idx_review_items_review`(review_id)
- **CHECK:**
  - `chk_review_items_rating`: `(rating between 1 and 5)`
- **Trigger:** `trg_review_items_bi_validate` (BEFORE INSERT)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `review_id` | `bigint unsigned` |  |  | FK | Đánh giá → `reviews.id` |
| 3 | `order_item_id` | `bigint unsigned` |  |  | FK,UK | Dòng chi tiết đơn → `order_items.id` |
| 4 | `food_id` | `bigint unsigned` | ✓ | NULL | FK | Sao chép từ order_items để thống kê điểm theo món |
| 5 | `rating` | `tinyint unsigned` |  |  |  | Điểm 1-5 |
| 6 | `comment` | `varchar(1000)` | ✓ | NULL |  | Nội dung nhận xét |
| 7 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

---

## Nhóm: Platform

### notifications

**Thông báo trong ứng dụng (đọc qua REST)**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `user_id` → `users.id` (ON DELETE CASCADE) – `fk_notifications_user`
- **Index:** `idx_notifications_user`(user_id, read_at, created_at)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `user_id` | `bigint unsigned` |  |  | FK | Người dùng → `users.id` |
| 3 | `type` | `varchar(50)` |  |  |  | ORDER_STATUS, PAYMENT, PROMOTION, SYSTEM... |
| 4 | `title` | `varchar(200)` |  |  |  | Tiêu đề |
| 5 | `body` | `varchar(1000)` |  |  |  | Nội dung |
| 6 | `data` | `json` | ✓ | NULL |  | Dữ liệu điều hướng, vd {"orderId": 12} |
| 7 | `read_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm đã đọc (UTC) |
| 8 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### realtime_events

**Outbox: sự kiện chỉ tồn tại nếu transaction commit -> không bao giờ phát sự kiện "ma"; dùng để replay sau reconnect**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `order_id` → `orders.id` (ON DELETE RESTRICT) – `fk_realtime_events_order`
- **Index:** `idx_realtime_events_order`(order_id, id); `idx_realtime_events_unpublished`(published_at, id)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Số thứ tự sự kiện toàn cục, tăng đơn điệu |
| 2 | `event_type` | `varchar(40)` |  |  |  | ORDER_CONFIRMED, DELIVERY_ASSIGNED, PAYMENT_UPDATED... |
| 3 | `order_id` | `bigint unsigned` |  |  | FK | Phòng (room) theo dõi = đơn hàng |
| 4 | `payload` | `json` |  |  |  | Nội dung sự kiện (JSON) |
| 5 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 6 | `published_at` | `datetime(3)` | ✓ | NULL |  | NULL: chưa phát qua TCP. Ghi CÙNG transaction với thay đổi trạng thái (outbox) |

### activity_logs

**Nhật ký hoạt động/audit trail - chỉ ghi thêm**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `actor_user_id` → `users.id` (ON DELETE SET NULL) – `fk_activity_logs_actor`
- **Index:** `idx_activity_logs_action`(action, created_at); `idx_activity_logs_actor`(actor_user_id, created_at); `idx_activity_logs_entity`(entity_type, entity_id, created_at)
- **Trigger:** `trg_activity_logs_bu_append_only` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `actor_user_id` | `bigint unsigned` | ✓ | NULL | FK | Người thực hiện → `users.id` |
| 3 | `actor_role` | `varchar(30)` | ✓ | NULL |  | Vai trò người thực hiện |
| 4 | `action` | `varchar(80)` |  |  |  | vd USER_LOCKED, RESTAURANT_APPROVED, ORDER_CANCELLED |
| 5 | `entity_type` | `varchar(50)` |  |  |  | Loại đối tượng bị tác động |
| 6 | `entity_id` | `bigint unsigned` | ✓ | NULL |  | ID đối tượng bị tác động |
| 7 | `ip_address` | `varchar(45)` | ✓ | NULL |  | Địa chỉ IP |
| 8 | `user_agent` | `varchar(255)` | ✓ | NULL |  | User-Agent của client |
| 9 | `before_data` | `json` | ✓ | NULL |  | Dữ liệu trước khi đổi (JSON) |
| 10 | `after_data` | `json` | ✓ | NULL |  | Không ghi password/token/secret |
| 11 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |

### media_assets

**Metadata file lưu ở Cloudinary (hoặc Object Storage trong tương lai). Chỉ URL + metadata, không lưu nội dung; READY chỉ sau khi Backend xác minh**

- **Khóa chính (PK):** `id`
- **Khóa ngoại (FK):**
  - `owner_user_id` → `users.id` (ON DELETE SET NULL) – `fk_media_assets_owner`
- **Unique:** `uk_media_assets_provider_key`(provider, storage_key)
- **Index:** `idx_media_assets_cleanup`(status, created_at); `idx_media_assets_owner`(owner_user_id, purpose)
- **CHECK:**
  - `chk_media_assets_cloudinary_private`: `((provider <> 'CLOUDINARY') or (visibility = 'PUBLIC') or (provider_delivery_type in ('authenticated','private')))`
  - `chk_media_assets_cloudinary_public`: `((provider <> 'CLOUDINARY') or (visibility = 'PRIVATE') or (provider_delivery_type is null) or (provider_delivery_type = 'upload'))`
  - `chk_media_assets_dims`: `(((width is null) or (width > 0)) and ((height is null) or (height > 0)))`
  - `chk_media_assets_public_url`: `((status <> 'READY') or (visibility = 'PRIVATE') or (url is not null))`
  - `chk_media_assets_size`: `(size_bytes > 0)`
  - `chk_media_assets_verified`: `((status <> 'READY') or (provider = 'EXTERNAL') or (verified_at is not null))`
- **Trigger:** `trg_media_assets_bu_visibility` (BEFORE UPDATE)

| # | Cột | Kiểu | Null | Mặc định | Khóa | Mô tả |
|--:|---|---|:-:|---|:-:|---|
| 1 | `id` | `bigint unsigned` |  |  | PK | Khóa chính tự tăng |
| 2 | `owner_user_id` | `bigint unsigned` | ✓ | NULL | FK | Người tải lên |
| 3 | `provider` | `enum('CLOUDINARY','OBJECT_STORAGE','EXTERNAL')` |  |  |  | EXTERNAL: URL không do hệ thống quản lý (dữ liệu demo/di trú), không bao giờ bị hệ thống xóa trên nhà cung cấp |
| 4 | `purpose` | `enum('USER_AVATAR','RESTAURANT_LOGO','RESTAURANT_COVER','CATEGORY_IMAGE','FOOD_IMAGE','RESTAURANT_DOCUMENT','SHIPPER_DOCUMENT','OTHER')` |  |  |  | Mục đích sử dụng |
| 5 | `visibility` | `enum('PUBLIC','PRIVATE')` |  |  |  | PUBLIC: ảnh hiển thị công khai qua CDN. PRIVATE: hồ sơ pháp lý, chỉ truy cập bằng URL ký có thời hạn |
| 6 | `storage_key` | `varchar(500)` |  |  |  | Cloudinary public_id hoặc object key |
| 7 | `bucket` | `varchar(120)` | ✓ | NULL |  | Tên bucket/cloud (không phải bí mật). Khóa API nằm ở .env của server |
| 8 | `provider_resource_type` | `varchar(20)` | ✓ | NULL |  | Loại tài nguyên phía nhà cung cấp (Cloudinary: image, raw, video). Backend kiểm đúng loại theo purpose |
| 9 | `provider_delivery_type` | `varchar(20)` | ✓ | NULL |  | Kiểu phân phối (Cloudinary: upload = công khai; authenticated/private = cần URL ký). Hồ sơ riêng tư KHÔNG được dùng kiểu công khai |
| 10 | `provider_asset_id` | `varchar(100)` | ✓ | NULL |  | Mã tài nguyên do nhà cung cấp cấp (đối chiếu khi xác minh) |
| 11 | `url` | `varchar(1000)` | ✓ | NULL |  | URL công khai/CDN. NULL với PRIVATE (dùng URL ký sinh theo yêu cầu) |
| 12 | `original_filename` | `varchar(255)` | ✓ | NULL |  | Tên file gốc |
| 13 | `mime_type` | `varchar(100)` |  |  |  | MIME type |
| 14 | `size_bytes` | `bigint unsigned` |  |  |  | Dung lượng (byte) |
| 15 | `width` | `int unsigned` | ✓ | NULL |  | Chiều rộng (px) |
| 16 | `height` | `int unsigned` | ✓ | NULL |  | Chiều cao (px) |
| 17 | `checksum_sha256` | `char(64)` | ✓ | NULL |  | Phát hiện trùng/hỏng file |
| 18 | `status` | `enum('PENDING','READY','DELETED')` |  | `PENDING` |  | PENDING: đã xin quyền tải lên, chưa xác nhận; READY: dùng được; DELETED: đã xóa mềm (job dọn file trên nhà cung cấp) |
| 19 | `upload_expires_at` | `datetime(3)` | ✓ | NULL |  | Hạn của chữ ký tải lên đã cấp (media.upload_signature_ttl_seconds); quá hạn mà vẫn PENDING thì job dọn |
| 20 | `verified_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm Backend xác minh kết quả tải lên với nhà cung cấp (tồn tại, dung lượng, MIME, kích thước, loại tài nguyên) |
| 21 | `created_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` |  | Thời điểm tạo (UTC) |
| 22 | `updated_at` | `datetime(3)` |  | `CURRENT_TIMESTAMP(3)` + ON UPDATE |  | Thời điểm cập nhật gần nhất (UTC, tự động) |
| 23 | `deleted_at` | `datetime(3)` | ✓ | NULL |  | Thời điểm xóa mềm (NULL = chưa xóa) |
