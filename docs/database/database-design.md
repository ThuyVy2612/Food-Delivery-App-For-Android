# Thiết kế cơ sở dữ liệu – Fealen Delivery

Phiên bản: 1.2 (Phase 1 + migration 009 và **010–014** theo quyết định của chủ dự án 11/12 và 14/12/2026, xem [§12](#12-thay-đổi-theo-quyết-định-của-chủ-dự-án-migration-009) và [§13](#13-thay-đổi-theo-quyết-định-ngày-1412-migration-010014)) · Hệ quản trị: **MySQL 8.0+**, InnoDB, `utf8mb4` / `utf8mb4_0900_ai_ci`, thời gian lưu **UTC**.

Tài liệu đi kèm (đều **sinh tự động từ DB thật**, luôn khớp SQL):

| Tài liệu | Nội dung |
|---|---|
| [erd.md](erd.md) | ERD Mermaid: tổng quan + 8 sơ đồ theo nhóm |
| [data-dictionary.md](data-dictionary.md) | **Từng bảng, từng cột**, PK, FK (kèm ON DELETE), UNIQUE, index, CHECK, trigger |
| [schema.sql](schema.sql) / [seed.sql](seed.sql) | SQL tạo toàn bộ schema / dữ liệu mẫu (bản sao sinh tự động) |
| [setup-guide.md](setup-guide.md) | Cài đặt, chạy, backup/restore |
| [../requirements/business-rules.md](../requirements/business-rules.md) | Quy tắc nghiệp vụ và cách DB thực thi |

**Quy mô:** 49 bảng · 6 view · 90 khóa ngoại · 136 index/unique · 58 CHECK · 43 trigger · 33 mã lỗi nghiệp vụ · 14 migration.

## 1. Nguyên tắc thiết kế

1. **Backend là thành phần duy nhất truy cập MySQL**; Android không bao giờ kết nối DB.
2. **Phòng thủ nhiều lớp:** quy tắc trọng yếu (tiền, trạng thái, tính duy nhất, quyền sở hữu quan hệ) có ràng buộc ở DB. Lỗi Backend không thể ghi dữ liệu sai. *Bằng chứng:* schema gốc chấp nhận cả 6 loại dữ liệu sai đã thử, schema mới chặn hết (xem [phase0 §4](../architecture/phase0-workspace-analysis.md)).
3. **Tiền = `DECIMAL(12,2)`**, đơn vị VND. Không dùng `FLOAT/DOUBLE`.
4. **Thời gian = `DATETIME(3)` UTC.** Server MySQL chạy `time_zone='+00:00'` (đã cấu hình trong `docker-compose.yml`; bộ test kiểm tra điều này). Giờ mở/đóng cửa nhà hàng là `TIME` *giờ địa phương* (đúng ngữ nghĩa lịch hoạt động, ghi chú trong cột).
5. **Snapshot** dữ liệu dễ thay đổi vào đơn hàng (tên món, giá, tên nhà hàng, địa chỉ giao) ⇒ sửa menu/địa chỉ không làm đổi lịch sử.
6. **Không xóa cứng dữ liệu giao dịch.** Xóa mềm (`deleted_at`) cho user, nhà hàng, danh mục, món, địa chỉ; đơn/thanh toán bị trigger chặn xóa.
7. **Bất biến sau khi tạo:** tiền, khách, nhà hàng, mã đơn, các dòng `order_items`.
8. **Nhật ký chỉ ghi thêm** (`order_status_history`, `delivery_status_history`, `activity_logs`): trigger chặn `UPDATE`.
9. **Không lưu dữ liệu nhạy cảm:** mật khẩu chỉ hash; token chỉ SHA-256; không số thẻ/mật khẩu ngân hàng/khóa cổng thanh toán.
10. **Tránh trùng lặp dữ liệu:** điểm trung bình, doanh thu, thu nhập tính qua **view** (không lưu cột tổng ⇒ không lệch). Ngoại lệ có chủ đích và có lý do: `coupons.used_count` (bộ đếm tăng nguyên tử để chống vượt lượt khi đồng thời).
11. **Đặt tên:** bảng số nhiều `snake_case`; khóa ngoại `fk_<bảng>_<tham chiếu>`; unique `uk_…`; index `idx_…`; check `chk_…`; trigger `trg_<bảng>_<b|a><i|u|d>_<mục đích>`.

## 2. Các bảng (49) – vai trò và quyết định thiết kế

Chi tiết từng cột: [data-dictionary.md](data-dictionary.md).

### 2.1 Identity & Auth

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `roles` | Danh mục vai trò: CUSTOMER, RESTAURANT, SHIPPER và **3 vai trò Admin**: SUPER_ADMIN, ADMIN_OPERATIONS, ADMIN_FINANCE | Bảng thay vì ENUM để thêm vai trò không cần đổi cấu trúc |
| `users` | Tài khoản của mọi nhóm | Đăng nhập bằng SĐT (UNIQUE + CHECK định dạng); **`email NOT NULL` + UNIQUE** (bắt buộc khi đăng ký); `email_verified_at` là điều kiện đặt hàng; `status` + `locked_until`/`failed_login_count` chống brute-force; xóa mềm; trigger bảo vệ Super Admin cuối |
| `user_roles` | N-N user–role | PK kép `(user_id, role_id)`; một user nhiều role được; `assigned_by` để kiểm toán |
| `refresh_tokens` | Phiên đăng nhập (refresh) | Lưu SHA-256; `family_id` + `replaced_by_id` + `revoke_reason` ⇒ rotation và phát hiện tái sử dụng; **`client_app`** gắn phiên với 1 trong 4 ứng dụng (Admin app có phiên riêng) |
| `verification_tokens` | **OTP gửi qua Email** (quên mật khẩu / xác minh email) | `code_hash` = **HMAC-SHA256** + `code_salt` (không lưu OTP thô); `expires_at` + `CHECK expires_at > created_at`; `attempt_count ≤ max_attempts`; `send_status/sent_at/send_error`; `target_email` snapshot; cột sinh `active_otp_key` + UNIQUE ⇒ **mỗi (user, mục đích) chỉ 1 mã hiệu lực**; index `(user_id, purpose, created_at)` cho giới hạn gửi lại |
| `system_settings` | Tham số nghiệp vụ cấu hình được | PK tự nhiên `setting_key`; tránh hardcode phí ship/timeout |
| `permissions` | **Quyền chi tiết** của nhóm Admin (27 quyền, theo phân hệ) | `code` UNIQUE (vd `REFUND_APPROVE`, `DELIVERY_ASSIGN`) |
| `role_permissions` | Vai trò nào có quyền nào (N-N) | PK kép; ma trận sinh tự động: [admin-rbac-matrix.md](../requirements/admin-rbac-matrix.md). Trigger: chỉ SUPER_ADMIN gán vai trò Admin |
| `system_counters` | Bộ đếm do trigger duy trì cho bất biến an toàn khi đồng thời (`ACTIVE_SUPER_ADMINS`) | Khóa dòng đếm (`FOR UPDATE`) vì MySQL cấm trigger khóa-đọc chính bảng đang sửa; có test đối chiếu số thực và test đa luồng C12 |

### 2.2 Restaurant & Catalog

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `restaurants` | Nhà hàng | `status` PENDING→ACTIVE (Admin duyệt)/PAUSED/REJECTED/SUSPENDED; **`is_accepting_orders`** (nhà hàng tự bật/tắt; mặc định chưa nhận đơn); tọa độ có CHECK; `min_order_amount` |
| `restaurant_members` | Nhân sự nhà hàng (N-N) | Xác định user nào quản lý nhà hàng nào; `member_role` OWNER/MANAGER/STAFF |
| `restaurant_documents` | Hồ sơ pháp lý chờ duyệt | `status` + `reviewed_by/at/note`; `file_url` trỏ kho **riêng tư** |
| `categories` | Danh mục món | `restaurant_id` NULL = danh mục hệ thống (Admin), có giá trị = riêng nhà hàng. Cột sinh `scope_key` để `UNIQUE(scope_key, name)` hoạt động dù `NULL` (MySQL coi các NULL là khác nhau) |
| `foods` | Món ăn | Thuộc 1 nhà hàng + 1 danh mục; trigger chặn gán danh mục riêng của nhà hàng khác; `is_available` (hết món) tách khỏi `deleted_at` (xóa) |
| `food_images` | Ảnh bổ sung | `sort_order`; xóa món (mềm) không cần xóa ảnh |

### 2.3 Customer

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `user_addresses` | Sổ địa chỉ | **Tối đa 1 địa chỉ mặc định/user** bằng cột sinh `default_owner_id` + UNIQUE (địa chỉ xóa mềm không tính) |
| `carts` | Giỏ hàng | `UNIQUE(user_id)` = đúng 1 giỏ; `restaurant_id` ghim giỏ vào 1 nhà hàng |
| `cart_items` | Dòng giỏ | **Không lưu giá**; `UNIQUE(cart_id, food_id)`; số lượng 1–99; trigger chặn món khác nhà hàng với giỏ |
| `favorites` | Món yêu thích | PK kép `(user_id, food_id)` ⇒ thêm lặp lại idempotent |

### 2.4 Orders & Promotions

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `coupons` | Khuyến mãi | CHECK giá trị/thời gian/lượt; `used_count` tăng nguyên tử |
| `fee_configs` | **Cấu hình phí giao hàng và hoa hồng có phiên bản** (MVP: 15.000đ cố định, shipper 100%, hoa hồng 10%) | `formula_code` chọn bộ tính; cột dự phòng theo km; cột sinh + UNIQUE ⇒ mỗi phạm vi (toàn hệ thống/1 nhà hàng) chỉ 1 bản `ACTIVE`; `ACTIVE/ARCHIVED` bất biến (trigger) |
| `orders` | Đơn hàng | CHECK `total = subtotal + fee − discount`; snapshot nhà hàng/địa chỉ; **snapshot tài chính** (`fee_config_id`, tỷ lệ + số tiền hoa hồng, `restaurant_payout`, `shipper_payout`, `distance_km/source`) có CHECK khớp tỷ lệ và bất biến; `confirm_deadline_at` (hạn xác nhận 5 phút); `idempotency_key`; trạng thái thêm `EXPIRED`, `DELIVERY_FAILED` không còn là cuối; **trigger**: ma trận trạng thái, cổng đặt hàng (nhà hàng đang nhận đơn, email đã xác minh), đơn kết thúc/giao lại chỉ khi chuyến giao đã đóng, chặn xóa |
| `order_items` | Chi tiết đơn | Snapshot tên/giá; CHECK `line_total = unit_price × quantity`; trigger: cùng nhà hàng với đơn, bất biến, chặn xóa |
| `coupon_usages` | Dùng mã | `UNIQUE(order_id)` = 1 mã/đơn; `RELEASED` khi hủy đơn |
| `order_status_transitions` | **Máy trạng thái dạng dữ liệu** | `(từ, đến, vai trò)`; Backend dùng để phân quyền, trigger dùng làm chốt chặn; sơ đồ sinh từ bảng này |
| `order_status_history` | Lịch sử trạng thái | Append-only; `id` tăng đơn điệu; ai/vai trò/ghi chú |

### 2.5 Delivery

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `shipper_profiles` | Hồ sơ shipper (1-1 với user) | PK = FK `user_id`; CHECK “chỉ bật `is_available` khi `APPROVED`”; **`max_concurrent_deliveries`** (v1 = 1, 1..10) là giới hạn số chuyến đồng thời của shipper |
| `shipper_documents` | Hồ sơ duyệt shipper | Tương tự `restaurant_documents`; `asset_id` → `media_assets` **phải là file PRIVATE** (trigger) |
| `deliveries` | **Một lần giao** của đơn (đơn có thể có nhiều lần: `attempt_no`) | Tạo khi nhà hàng xác nhận ở `WAITING_FOR_ASSIGNMENT`; `UNIQUE(order_id, attempt_no)` và **tối đa 1 lần giao đang mở/đơn**; `shipper_id → shipper_profiles`; **`slot_no` + `UNIQUE(shipper_id, slot_no)`** (v1 chỉ ô 1; tăng `max_concurrent_deliveries` ⇒ giao ghép); `FAILED` giữ ô cho tới khi nhà hàng xác nhận `RETURNED`; `failed_at`, `returned_at`, `return_confirmed_by`; trigger ma trận trạng thái + giới hạn số lần giao |
| `delivery_assignment_attempts` | Lịch sử mỗi lần **Admin giao cho shipper xác nhận** (hoặc điều phối tự động sau này) | UNIQUE “1 lời mời đang chờ/giao hàng”; `assigned_by_user_id` (Admin), `strategy` (`MANUAL_ADMIN`, mở rộng không đổi schema), hết hạn/từ chối để Admin phân công lại |
| `delivery_status_transitions` | **Máy trạng thái giao hàng dạng dữ liệu** | `(từ, đến, vai trò)`; trigger `deliveries` chốt chặn; ma trận: [delivery-status-matrix.md](../requirements/delivery-status-matrix.md) |
| `delivery_status_history` | Lịch sử giao hàng | Append-only |
| `shipper_current_locations`, `shipper_location_history` | *(Tùy chọn v1.1)* vị trí shipper | Giữ từ schema gốc; **chưa có API/UI**; cần chính sách xóa dữ liệu cũ |

### 2.6 Payments

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `payment_methods` | Danh mục phương thức: **COD, MOMO, PAYOS** | `is_active` online mặc định TẮT; **CHECK: không bật được khi chưa có `credentials_verified_at` + `environment`**; `refund_mode` (NONE/GATEWAY_API/MANUAL_TRANSFER, mặc định thủ công); chỉ lưu *tên nhà cung cấp*, không lưu khóa |
| `payments` | Thanh toán 1-1 với đơn | `UNIQUE(order_id)`; trigger số tiền = tổng đơn **và ma trận trạng thái**; CHECK hoàn tiền ≤ đã thu, `PAID ⇒ paid_at`, `REFUNDED`⇔hoàn đủ; `refund_reserved_amount` (bộ đếm hạn mức hoàn); chặn xóa |
| `payment_transactions` | Từng lần gọi cổng (thu/hoàn) | `request_reference` UNIQUE (idempotency); `UNIQUE(provider, provider_transaction_id, type)`; **`payment_url`, `deeplink`, `qr_payload`, `expires_at`** để app hiển thị mã QR/mở ví; chặn xóa |
| `payment_webhook_events` | Nhật ký callback | `UNIQUE(provider, dedupe_key)` với `dedupe_key` chỉ có giá trị khi **chữ ký hợp lệ** ⇒ callback thật chỉ xử lý 1 lần và callback giả không “chiếm chỗ” sự kiện thật |
| `payment_status_transitions` | **Máy trạng thái thanh toán dạng dữ liệu** (gồm thanh toán đến muộn `EXPIRED/CANCELLED → PAID`) | Ma trận: [payment-status-matrix.md](../requirements/payment-status-matrix.md) |
| `payment_status_history` | Nhật ký trạng thái thanh toán | Append-only |
| `payment_refunds` | **Yêu cầu hoàn tiền** (chỉ thanh toán online đã thu) | `status` REQUESTED→APPROVED→PROCESSING→COMPLETED (hoặc REJECTED/FAILED/CANCELLED); `processing_mode` GATEWAY_API/MANUAL_TRANSFER; COMPLETED thủ công bắt buộc `manual_reference`; số tiền bất biến; trigger hạn mức (khóa dòng `payments`); `request_reference` UNIQUE |
| `refund_status_transitions` | Máy trạng thái hoàn tiền dạng dữ liệu | Ma trận: [refund-status-matrix.md](../requirements/refund-status-matrix.md) |
| `payment_refund_history` | Nhật ký trạng thái hoàn tiền | Append-only |

### 2.7 Reviews

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `reviews` | Đánh giá theo đơn | `UNIQUE(order_id)`; điểm nhà hàng bắt buộc, điểm shipper tùy chọn; trigger: đơn phải `DELIVERED`, đúng khách/nhà hàng/shipper đã giao; `status` VISIBLE/HIDDEN (kiểm duyệt) |
| `review_items` | Đánh giá từng món | `UNIQUE(order_item_id)`; trigger: món thuộc đúng đơn. *(Tách khỏi `reviews` vì ở schema gốc, `food_id` NULL làm UNIQUE vô hiệu ⇒ đánh giá trùng)* |

### 2.8 Platform

| Bảng | Vai trò | Quyết định đáng chú ý |
|---|---|---|
| `notifications` | Thông báo trong app | `data` JSON để điều hướng; chỉ mục theo `(user_id, read_at, created_at)` |
| `realtime_events` | **Outbox** cho TCP | Ghi cùng transaction với đổi trạng thái; `id` là số thứ tự sự kiện dùng để replay; `published_at IS NULL` = chưa phát |
| `activity_logs` | Audit trail | Append-only; `before_data/after_data` JSON (không chứa bí mật) |
| `media_assets` | **Sổ đăng ký file** (Cloudinary; thêm Object Storage được) | Chỉ metadata + URL, **không có cột BLOB** (có test). `provider`, `visibility` PUBLIC/PRIVATE, `storage_key` (server sinh) UNIQUE theo provider, `provider_resource_type`, `provider_delivery_type`, `provider_asset_id`, `upload_expires_at`, **`verified_at`** (Cloudinary chưa xác minh không thể READY), MIME, kích thước, checksum, `status` PENDING→READY→DELETED. Cloudinary: hồ sơ riêng tư bắt buộc kiểu phân phối `authenticated/private`. Trigger: hồ sơ pháp lý chỉ gắn file PRIVATE. Các bảng `users`, `restaurants`, `categories`, `foods`, `food_images`, `restaurant_documents`, `shipper_documents` có `*_asset_id` song song các cột `*_url` (BR-FILE-10) |

### 2.9 Views (6)

Các số liệu tổng hợp được tính từ dữ liệu gốc bằng view (không lưu cột tổng ⇒ không bao giờ lệch). Ngày báo cáo theo giờ Việt Nam (UTC+7).

| View | Trả về | Dùng cho |
|---|---|---|
| `v_restaurant_ratings` | Số đánh giá và điểm TB của nhà hàng (chỉ đánh giá `VISIBLE`) | FR-CUS-03, FR-RST-15 |
| `v_shipper_ratings` | Số đánh giá và điểm TB của shipper | FR-SHP-14 |
| `v_food_ratings` | Số đánh giá và điểm TB của từng món | FR-CUS-06 |
| `v_restaurant_daily_revenue` | Theo nhà hàng/ngày: số đơn `DELIVERED`, tiền món, giảm giá, **hoa hồng**, **tiền nhà hàng nhận** | FR-RST-14, FR-ADM-14 |
| `v_platform_daily_revenue` | Theo ngày: tiền món, **hoa hồng**, chênh lệch phí giao (phí − tiền shipper), chi phí giảm giá, **doanh thu thuần nền tảng** | FR-ADM-14 (ADMIN_FINANCE) |
| `v_shipper_daily_earnings` | Theo shipper/ngày: số chuyến `DELIVERED`, tổng thu nhập | FR-SHP-13 |

## 3. Khóa chính & khóa ngoại

**Khóa chính**

| Kiểu | Bảng | Lý do |
|---|---|---|
| Khóa đại diện `BIGINT UNSIGNED AUTO_INCREMENT` | Phần lớn bảng | Ổn định, nhỏ gọn, tốt cho index/FK |
| PK kép của bảng nối | `user_roles`, `restaurant_members`, `favorites`, `order_status_transitions` | Tự động chống trùng |
| PK = FK (quan hệ 1-1) | `shipper_profiles.user_id`, `shipper_current_locations.shipper_id` | Bảo đảm tối đa 1 hồ sơ/user |
| PK tự nhiên | `system_settings.setting_key` | Khóa có nghĩa, ổn định |

> ID tự tăng tuần tự có thể bị đoán. Vì vậy **mọi endpoint phải kiểm tra quyền sở hữu** (BR-AUTH-09), không dựa vào ID khó đoán. Mã đơn hiển thị (`order_code`) tách riêng khỏi `id`.

**Khóa ngoại: 90 khóa, chính sách `ON DELETE` có chủ đích**

| Chính sách | Số lượng | Dùng khi | Ví dụ |
|---|:-:|---|---|
| `RESTRICT` | 36 | Dữ liệu **giao dịch/tham chiếu quan trọng**: không cho xóa cha khi còn con | `orders→users`, `orders→restaurants`, `payments→orders`, `foods→categories` |
| `CASCADE` | 20 | Dữ liệu **thuộc sở hữu** của cha, vô nghĩa nếu thiếu cha | `cart_items→carts`, `favorites`, `food_images`, `notifications`, `user_addresses`, tài liệu hồ sơ |
| `SET NULL` | 34 | Cột “ai làm/tham chiếu tùy chọn”, giữ bản ghi khi người đó bị xóa | `approved_by`, `reviewed_by`, `actor_user_id`, `orders.address_id`, `order_items.food_id` |

Lưu ý: `order_items→orders` là `CASCADE` nhưng **không bao giờ kích hoạt** vì đơn hàng bị trigger chặn xóa; user/nhà hàng/món chỉ xóa mềm nên các `CASCADE` dưới `users` cũng chỉ có tác dụng khi xóa vật lý có chủ đích (ví dụ yêu cầu xóa dữ liệu cá nhân, khi đó `RESTRICT` từ các đơn sẽ chặn nếu user đã có giao dịch).

## 4. Quan hệ nghiệp vụ → cách thể hiện

| Yêu cầu của chủ dự án | Hiện thực |
|---|---|
| Một user có nhiều địa chỉ | `user_addresses.user_id` (1-N) + tối đa 1 mặc định (cột sinh + UNIQUE) |
| Một nhà hàng có nhiều món | `foods.restaurant_id` (1-N, `RESTRICT`) |
| Một món thuộc một danh mục | `foods.category_id NOT NULL`; trigger chặn danh mục riêng của nhà hàng khác |
| Một user có nhiều món yêu thích | `favorites` (PK kép) |
| Một user có **một** giỏ hàng đang hoạt động | `carts.user_id UNIQUE` |
| Một đơn có nhiều `order_items` | `order_items.order_id` (1-N) |
| Một đơn có lịch sử trạng thái | `order_status_history` (append-only) + `order_status_transitions` |
| Một đơn có thông tin thanh toán | `payments.order_id UNIQUE` (1-1) + `payment_transactions` (1-N) |
| Một đơn có thông tin giao hàng | `deliveries.order_id UNIQUE` (1-1) |
| Một đơn có thể giao lại nhiều lần | `deliveries (order_id, attempt_no)`; tối đa 1 lần giao đang mở (`uk_deliveries_open_attempt`); giới hạn `delivery.max_attempts_per_order` (trigger) |
| Phí giao, hoa hồng, tiền nhà hàng/shipper nhận được snapshot vào đơn | 9 cột snapshot ở `orders` + `fee_configs` có phiên bản; CHECK khớp tỷ lệ; bất biến |
| Một shipper giao nhiều đơn theo thời gian | `deliveries.shipper_id` (1-N); **v1: tại một thời điểm tối đa 1 chuyến hoạt động** nhờ `UNIQUE(shipper_id, slot_no)` với `max_concurrent_deliveries = 1`; nâng giới hạn để mở rộng giao ghép; chỉ **đóng chuyến** (`DELIVERED`/`RETURNED`/`CANCELLED`) mới trả ô |
| Một nhà hàng có nhiều nhân viên | `restaurant_members` (N-N) |
| Một user có nhiều role | `user_roles` (N-N) |
| **Một đơn chỉ thuộc một nhà hàng (v1)** | `orders.restaurant_id NOT NULL` + trigger ép mọi `order_items` cùng nhà hàng |
| **Giá món snapshot vào `order_items`** | `unit_price`, `food_name_snapshot`; test chứng minh đổi `foods.price` không đổi đơn cũ |
| **Backend tự tính tổng tiền; không tin giá từ Android** | Giỏ không có cột giá; `PlaceOrderRequest` không có số tiền; DB kiểm tra công thức bằng CHECK |
| **Khách không tự đổi trạng thái đơn; shipper chỉ cập nhật đơn được phân công** | Ma trận `order_status_transitions` + trigger `ORDER_REQUIRES_ASSIGNED_SHIPPER`; Backend kiểm danh tính |
| **Không xóa cứng đơn đã phát sinh giao dịch** | FK `RESTRICT` + trigger `ORDER_HARD_DELETE_FORBIDDEN` / `PAYMENT_HARD_DELETE_FORBIDDEN` |

## 5. Ràng buộc nâng cao & mã lỗi trigger

Mọi trigger dùng `SIGNAL SQLSTATE '45000'` với `MESSAGE_TEXT` là **mã lỗi chuẩn hóa** để Backend ánh xạ (MySQL errno 1644). Đề xuất ánh xạ HTTP:

| Mã lỗi | Bảng | Ý nghĩa | HTTP đề xuất |
|---|---|---|:-:|
| `ORDER_INVALID_STATUS_TRANSITION` | orders | Chuyển trạng thái không có trong ma trận | 409 |
| `ORDER_REQUIRES_PAYMENT` | orders | Đơn online chưa `PAID` không được xác nhận | 409 |
| `ORDER_REQUIRES_ASSIGNED_SHIPPER` | orders | Lấy món/giao khi chưa có shipper | 409 |
| `ORDER_DELIVERED_REQUIRES_DELIVERY_DELIVERED` | orders | `DELIVERED` khi giao hàng chưa `DELIVERED` | 409 |
| `ORDER_FINANCIALS_IMMUTABLE` | orders | Cố sửa tiền/khách/nhà hàng/mã đơn | 500 (lỗi lập trình) |
| `ORDER_HARD_DELETE_FORBIDDEN` | orders | Xóa cứng đơn | 500 |
| `ORDER_ITEMS_IMMUTABLE` | order_items | Sửa/xóa dòng đơn | 500 |
| `ORDER_ITEM_DIFFERENT_RESTAURANT` | order_items | Món khác nhà hàng của đơn | 422 |
| `CART_RESTAURANT_CONFLICT` | cart_items | Món khác nhà hàng của giỏ | 409 |
| `FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT` | foods | Danh mục của nhà hàng khác | 422 |
| `PAYMENT_AMOUNT_MISMATCH` | payments | Số tiền ≠ tổng đơn | 500 |
| `PAYMENT_HARD_DELETE_FORBIDDEN` | payments, payment_transactions | Xóa cứng thanh toán | 500 |
| `REVIEW_ORDER_NOT_DELIVERED` | reviews | Đánh giá khi đơn chưa giao xong | 409 |
| `REVIEW_ORDER_MISMATCH` | reviews | Không phải khách/nhà hàng của đơn | 403 |
| `REVIEW_SHIPPER_MISMATCH` | reviews | Shipper không phải người giao đơn | 422 |
| `REVIEW_ITEM_ORDER_MISMATCH` | review_items | Món không thuộc đơn được đánh giá | 422 |
| `APPEND_ONLY_TABLE` | 3 bảng nhật ký | Sửa bản ghi nhật ký | 500 |
| `DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT` | deliveries | `slot_no` lớn hơn `max_concurrent_deliveries` của shipper | 409 |
| `DOCUMENT_ASSET_MUST_BE_PRIVATE` | restaurant_documents, shipper_documents, media_assets | Gắn file PUBLIC làm hồ sơ pháp lý, hoặc công khai hóa file đang là hồ sơ | 422 |
| `ORDER_REQUIRES_DELIVERY_CLOSED` | orders | Hủy/hết hạn đơn hoặc giao lại khi còn chuyến giao đang mở | 409 |
| `ORDER_FAILED_REQUIRES_DELIVERY_FAILED` | orders | `DELIVERY_FAILED` khi chưa có chuyến `FAILED` | 409 |
| `ORDER_RESTAURANT_NOT_ACCEPTING` | orders | Nhà hàng không ACTIVE hoặc không đang nhận đơn | 409 |
| `ORDER_REQUIRES_VERIFIED_EMAIL` | orders | Khách chưa xác minh email mà đặt hàng | 403 |
| `DELIVERY_INVALID_STATUS_TRANSITION` | deliveries | Chuyển trạng thái giao hàng không có trong ma trận | 409 |
| `DELIVERY_ATTEMPT_LIMIT_REACHED` | deliveries | Vượt số lần giao tối đa của đơn | 409 |
| `PAYMENT_INVALID_STATUS_TRANSITION` | payments | Chuyển trạng thái thanh toán không có trong ma trận | 409 |
| `REFUND_INVALID_STATUS_TRANSITION` | payment_refunds | Chuyển trạng thái hoàn tiền không có trong ma trận | 409 |
| `REFUND_AMOUNT_IMMUTABLE` | payment_refunds | Sửa số tiền/thanh toán của yêu cầu hoàn | 500 |
| `REFUND_EXCEEDS_PAYMENT` | payment_refunds | Tổng hoàn vượt số đã thu | 422 |
| `REFUND_NOT_ALLOWED_FOR_PAYMENT` | payment_refunds | Hoàn tiền cho COD hoặc thanh toán chưa PAID | 422 |
| `FEE_CONFIG_IMMUTABLE` | fee_configs | Sửa cấu hình phí ACTIVE/ARCHIVED | 409 |
| `ADMIN_ROLE_REQUIRES_SUPER_ADMIN_ASSIGNER` | user_roles | Người không phải SUPER_ADMIN gán vai trò Admin | 403 |
| `LAST_SUPER_ADMIN_PROTECTED` | user_roles, users | Gỡ/khóa/xóa SUPER_ADMIN đang hoạt động cuối cùng | 409 |

Mã lỗi **500** nghĩa là *Backend đã để lọt* một thao tác lẽ ra phải bị chặn từ trước (lỗi lập trình): vẫn an toàn nhờ DB nhưng phải ghi log mức cao và cảnh báo. Các lỗi MySQL khác Backend cần ánh xạ: `1062` (UNIQUE) → 409 (kèm tên khóa để biết trùng gì), `3819` (CHECK) → 422, `1451/1452` (FK) → 409/422, `1213` deadlock và `1205` lock timeout → **thử lại tối đa 3 lần**.

## 6. Transaction và khóa

Mức cô lập mặc định `REPEATABLE READ`. Nguyên tắc cho Backend:

1. **Thứ tự khóa cố định** để tránh deadlock: `carts → orders → deliveries → delivery_assignment_attempts → payments → payment_transactions → coupons`.
2. **Đổi trạng thái luôn dùng compare-and-set:** `UPDATE orders SET status=:mới … WHERE id=:id AND status=:cũ`, rồi kiểm `affected_rows = 1`. Ma trận DB không biết *ai* đang thao tác (vd. “nhà hàng xác nhận” và “khách hủy” đều hợp lệ về mặt ma trận nếu chạy nối tiếp), nên cần CAS để đúng 1 bên thắng. *(Test C6.)*
3. **Không giữ transaction mở khi gọi HTTP ra ngoài** (cổng thanh toán): commit trước, gọi sau, rồi ghi kết quả bằng transaction khác.
4. Mọi thao tác ghi liên quan trạng thái nằm **trong 1 transaction cùng bản ghi lịch sử và outbox**.

| # | Luồng | Các bước (trong 1 transaction, trừ khi ghi chú) |
|---|---|---|
| T1 | **Tạo đơn** | `SELECT … carts FOR UPDATE` (chặn bấm đúp) → đọc `cart_items ⋈ foods` (kiểm món/nhà hàng) → kiểm idempotency (hoặc để `uk_orders_customer_idem` báo `1062` ⇒ trả đơn cũ) → *(nếu có mã)* `UPDATE coupons … WHERE used_count < limit`, kiểm `affected_rows` và lượt/người → `INSERT orders, order_items, payments, coupon_usages` → xóa `cart_items`, `carts.restaurant_id=NULL` → `INSERT order_status_history, realtime_events` (COD) → `COMMIT` → phát TCP |
| T2 | **Nhà hàng xác nhận** | Khóa `orders` → kiểm thành viên nhà hàng **và `confirm_deadline_at` chưa quá hạn (đồng hồ DB)** → CAS `PENDING_CONFIRMATION→CONFIRMED` (trigger kiểm ma trận + `ORDER_REQUIRES_PAYMENT`) → `INSERT deliveries (attempt_no=1, WAITING_FOR_ASSIGNMENT)` → history ×2 → outbox (`ORDER_CONFIRMED` cho khách, `DELIVERY_WAITING_ASSIGNMENT` cho Admin vận hành) → `COMMIT` |
| T3 | **Admin phân công shipper (thủ công)** | Quyền `DELIVERY_ASSIGN`. Khóa `orders` rồi `deliveries` → **khóa hàng `shipper_profiles`** của shipper được chọn (`FOR UPDATE`) → kiểm đủ điều kiện (`APPROVED`, `is_available`) và lấy **ô trống nhỏ nhất** trong `1..max_concurrent_deliveries` → CAS `deliveries WAITING_FOR_ASSIGNMENT→ASSIGNED` + `shipper_id`, `slot_no`, `shipper_earning = orders.shipper_payout` → `INSERT delivery_assignment_attempts (OFFERED, assigned_by_user_id, strategy='MANUAL_ADMIN', expires_at = +60 giây)` → history/outbox (`DELIVERY_ASSIGNED` cho shipper). Va `uk_deliveries_shipper_slot`/`uk_assignment_open_offer` (`1062`) ⇒ báo Admin chọn lại |
| T4 | **Shipper xác nhận / từ chối / quá hạn** | Khóa `deliveries` → kiểm `shipper_id = người gọi` và `ASSIGNED` → *xác nhận:* attempt→ACCEPTED, delivery→ACCEPTED · *từ chối (kèm lý do) hoặc job quá hạn:* attempt→REJECTED/EXPIRED, delivery→`WAITING_FOR_ASSIGNMENT`, `shipper_id=NULL`, **`slot_no=NULL`** → outbox `DELIVERY_UNASSIGNED` cho Admin (không tự mời shipper khác) |
| T5 | **Lấy món / Đang giao / Giao xong** | Khóa `orders` rồi `deliveries` → kiểm shipper được phân công → CAS `deliveries` **trước**, `orders` **sau** → *giao xong:* delivery `DELIVERED` + **`slot_no=NULL`** (trả ô), COD ⇒ `payments→PAID`, `collected_by` → history ×2/outbox |
| T6 | **Callback thanh toán** | Kiểm chữ ký (không cần DB) → `INSERT payment_webhook_events` (trùng ⇒ `1062` ⇒ trả OK, không xử lý) → *transaction mới:* khóa `orders`, `payments` → đối chiếu số tiền/`request_reference` → cập nhật transaction + payment → `PAYMENT_UPDATED` (+ `ORDER_CREATED` cho nhà hàng nếu online vừa `PAID`) → `COMMIT` → đánh dấu event `PROCESSED`. Job quét event `RECEIVED` quá 1 phút để xử lý lại nếu tiến trình chết giữa chừng · **Thanh toán đến muộn** (payment/đơn đã `EXPIRED`/`CANCELLED`): vẫn ghi `PAID` (SYSTEM) rồi `INSERT payment_refunds (LATE_PAYMENT)` cùng transaction · Cổng PayOS/MoMo: chỉ khi đã bật và đã xác minh credentials |
| T7 | **Hủy đơn** | Khóa `orders` → CAS sang `CANCELLED` (+ `cancel_actor`, lý do) → hủy `deliveries` → `coupon_usages→RELEASED` và `used_count−1 WHERE used_count>0` → `payments→CANCELLED` hoặc tạo giao dịch hoàn tiền (đã `PAID`) → history/outbox · **Thứ tự bắt buộc:** hủy/đóng mọi chuyến giao (trả ô) **trước**, rồi mới chuyển đơn `CANCELLED` (DB chặn bằng `ORDER_REQUIRES_DELIVERY_CLOSED`); COD chưa thu ⇒ payment `CANCELLED`, không có hoàn tiền |
| T8 | **Hoàn tiền** | Giao dịch 1: khóa `payments`, `INSERT payment_transactions(REFUND, INITIATED)` → `COMMIT` → gọi cổng (**ngoài transaction**) → giao dịch 2: ghi kết quả, cập nhật `refunded_amount/status` |
| T9 | **Yêu cầu OTP email** | Đếm gửi gần đây theo `(user_id, purpose, created_at)` (cooldown, tối đa/giờ) → *transaction ngắn:* vô hiệu mã đang hiệu lực (`UPDATE … SET invalidated_at`), `INSERT verification_tokens(PENDING)` (va `uk_verification_tokens_active` ⇒ đã có yêu cầu song song ⇒ trả “vui lòng chờ”; deadlock `1213` ⇒ thử lại) → `COMMIT` → **gửi email ngoài transaction** → cập nhật `send_status/sent_at/send_error`. Phản hồi cho client luôn như nhau (chống dò tài khoản) |
| T10 | **Xác thực OTP / đặt lại mật khẩu** | `UPDATE … SET attempt_count=attempt_count+1 WHERE id=? AND consumed_at IS NULL AND invalidated_at IS NULL AND expires_at > UTC_TIMESTAMP(3) AND attempt_count < max_attempts` (0 dòng ⇒ hết hạn/khóa/đã dùng) → so sánh HMAC (thời gian hằng định) → *đúng:* transaction: `UPDATE … SET consumed_at WHERE consumed_at IS NULL` (kiểm `affected_rows=1`), đổi `password_hash`, thu hồi mọi `refresh_tokens` (`PASSWORD_CHANGED`), vô hiệu OTP còn lại, ghi `activity_logs` |
| T11 | **Tải file lên** | (1) Kiểm quyền/giới hạn → `INSERT media_assets(PENDING)` với `storage_key` do server sinh → cấp chữ ký/URL tải lên ngắn hạn *(không giữ transaction mở khi gọi nhà cung cấp)* → (2) client tải trực tiếp → (3) xác nhận: Backend hỏi nhà cung cấp (tồn tại, dung lượng, MIME, kích thước ảnh) → `UPDATE media_assets SET status='READY', url=…` → (4) gắn vào thực thể: kiểm chủ sở hữu + `purpose` + `READY`, ghi `*_asset_id` (+ `*_url` đối với ảnh PUBLIC) **cùng 1 transaction**; ảnh cũ ⇒ `status='DELETED'` |
| T12 | **Job hết hạn xác nhận (đơn)** | Chọn đơn `status='PENDING_CONFIRMATION' AND confirm_deadline_at <= UTC_TIMESTAMP(3)` (index `idx_orders_confirm_deadline`) theo lô; mỗi đơn **một transaction**: khóa `orders` → CAS `PENDING_CONFIRMATION→EXPIRED` (`cancel_actor=SYSTEM`, lý do) → hủy chuyến giao nếu có (trả ô) → trả mã giảm giá → payment chưa thu ⇒ `CANCELLED` (+history), **đã PAID online ⇒ `INSERT payment_refunds (REQUESTED, ORDER_EXPIRED, request_reference ổn định để job chạy lặp không tạo trùng)`** và tự duyệt nếu `refund.auto_approve_system` → `notifications` + outbox `ORDER_EXPIRED` cho khách và nhà hàng → `COMMIT` |
| T13 | **Giao thất bại → trả món → Admin quyết định** | (1) Shipper: khóa `orders`, `deliveries` → delivery `PICKED_UP/DELIVERING→FAILED` (+`failure_reason` bắt buộc, `failed_at`, **giữ `slot_no`**) → order `→DELIVERY_FAILED` → history/outbox (`DELIVERY_FAILED` cho nhà hàng, Admin). (2) Nhà hàng/Admin: delivery `FAILED→RETURNED` (`returned_at`, `return_confirmed_by`, **`slot_no=NULL`**) → outbox `DELIVERY_RETURNED`. (3) Admin (`ORDER_MANAGE`, DB chỉ cho khi mọi chuyến đã đóng): *giao lại:* order `DELIVERY_FAILED→READY_FOR_PICKUP` rồi `INSERT deliveries (attempt_no+1, WAITING_FOR_ASSIGNMENT)` (trigger giới hạn số lần) · *kết thúc:* order `→CANCELLED` (+lý do) và xử lý thanh toán như T7 |
| T14 | **Yêu cầu / duyệt / xử lý hoàn tiền** | *Yêu cầu:* `INSERT payment_refunds` (trigger khóa dòng `payments`, kiểm online + `PAID`, kiểm `refund_reserved_amount + amount ≤ amount`; trigger `AFTER INSERT` cộng bộ đếm) → history. *Duyệt/từ chối:* CAS trạng thái (từ chối cần `review_note`; từ chối/hủy trả hạn mức). *Xử lý:* `APPROVED→PROCESSING` → **gọi cổng ngoài transaction** (GATEWAY_API) hoặc kế toán chuyển khoản (MANUAL_TRANSFER) → transaction ghi kết quả: `COMPLETED` (+`manual_reference`/`provider_refund_id`, `completed_at`) và **cùng transaction** cập nhật `payments.refunded_amount`/`status` (`PARTIALLY_REFUNDED`/`REFUNDED`) + history |
| T15 | **Đổi cấu hình phí/hoa hồng** | `INSERT fee_configs (DRAFT)` → (SUPER_ADMIN) *một transaction:* `UPDATE` bản `ACTIVE` cũ cùng phạm vi → `ARCHIVED` (+`effective_to`), `UPDATE` bản mới → `ACTIVE` (+`activated_by/at`); va `uk_fee_configs_active_scope` ⇒ lỗi. Bản ACTIVE/ARCHIVED không sửa tại chỗ (trigger). Đơn tạo sau đó snapshot theo bản mới; đơn cũ giữ nguyên |

Các điểm đua nhau chính đã được **kiểm chứng bằng test đa luồng** (`database/tests/test_concurrency.py`): mã giảm giá hết lượt, `Idempotency-Key` trùng, một shipper hai chuyến cùng ô, hai lời mời cùng lúc, callback trùng, CAS trạng thái đơn, thêm cùng món vào giỏ, hai địa chỉ mặc định, **gửi lại OTP đồng thời**, **6 chuyến tranh 2 ô của một shipper giao ghép**.

## 7. Chiến lược index

Nguyên tắc: index theo **truy vấn thực tế của API**; khóa ngoại luôn có index (MySQL tự tạo hoặc dùng index tổng hợp có cột đầu là FK). Số liệu dưới đây đo bằng `EXPLAIN ANALYZE` trên **dữ liệu giả lập**: 50.000 đơn, 100.000 dòng chi tiết, 4.000 món, 100.000 thông báo, 50.000 sự kiện (`database/tests/perf_smoke.sql`), máy sandbox. **Không phải cam kết hiệu năng**, chỉ để xác nhận index được dùng đúng.

| Truy vấn (API) | Index sử dụng | Thời gian đo |
|---|---|--:|
| Nhà hàng xem đơn theo trạng thái, mới nhất trước | `idx_orders_restaurant_status (restaurant_id, status, placed_at)` | ~0,1 ms |
| Khách xem lịch sử đơn | `idx_orders_customer_date (customer_id, placed_at)` | ~0,1 ms |
| Job: đơn chờ xác nhận quá hạn (2.500 dòng khớp) | `idx_orders_status_date (status, placed_at)` | ~1,0 ms |
| Shipper xem lịch sử giao | `idx_deliveries_shipper_status (shipper_id, status, created_at)` | **0,1 ms** (trước khi sửa index: 2,3 ms, quét ngược theo trạng thái rồi lọc) |
| Tìm món `LIKE '%pho%'` trong nhà hàng ACTIVE | duyệt `foods` + join `restaurants` | ~0,1 ms (dừng sớm nhờ `LIMIT 20`) |
| Menu của một nhà hàng | `idx_foods_restaurant_available` | dùng index |
| Outbox chưa phát | `idx_realtime_events_unpublished (published_at, id)` | ~0,03 ms |
| Replay sự kiện của đơn sau `lastEventId` | `idx_realtime_events_order (order_id, id)` | dùng index |
| Thông báo chưa đọc | `idx_notifications_user (user_id, read_at, created_at)` | ~0,1 ms |
| Doanh thu nhà hàng / thu nhập shipper (view) | bảng gốc + gom nhóm | ~1,7 ms |

**Phát hiện từ phép đo** (và đã sửa): index cũ `(shipper_id, status)` không phục vụ `ORDER BY created_at`, khiến MySQL chọn quét theo `status`. Index mới `(shipper_id, status, created_at)` nhanh hơn ~20 lần và sẽ *không* xấu đi khi bảng lớn.

**Tìm kiếm món theo tên:** dùng `LIKE '%từ khóa%'` trên collation `utf8mb4_0900_ai_ci` (không phân biệt dấu và hoa-thường: “pho” khớp “Phở”). Đã thử **FULLTEXT với parser ngram**: kết quả nhiễu (“com tam” trả về cả “Phở bò tái”) nên không dùng. Truy vấn dạng `%x%` không dùng được B-tree nên duyệt bảng; ổn ở quy mô hàng nghìn món. **Xem lại nếu > ~50.000 món** (bảng chỉ mục tìm kiếm riêng hoặc engine tìm kiếm).

## 8. Quy ước dữ liệu

| Chủ đề | Quy ước |
|---|---|
| Múi giờ | Lưu UTC; view báo cáo chuyển sang giờ VN bằng offset cố định `+07:00` (Việt Nam không có giờ mùa hè). Ngày báo cáo theo giờ VN |
| Unicode | `utf8mb4` toàn bộ (tiếng Việt, emoji); kết nối phải đặt `utf8mb4` |
| Collation | `utf8mb4_0900_ai_ci`: so sánh không phân biệt dấu/hoa-thường ⇒ **SĐT/email/mã coupon/tên danh mục** trùng khi chỉ khác hoa-thường/dấu; đây là hành vi mong muốn |
| Soft delete | Cột `deleted_at`; truy vấn công khai luôn lọc `deleted_at IS NULL`. SĐT/email của tài khoản đã xóa mềm **vẫn bị giữ chỗ** (không đăng ký lại được) |
| Enum | Dùng `ENUM` cho tập trạng thái nhỏ, ổn định. Hệ quả: thêm giá trị = `ALTER TABLE` (cần migration). Trạng thái đơn xuất hiện ở 3 bảng (`orders`, `order_status_transitions`, `order_status_history`) nên khi đổi phải sửa đồng bộ |
| Giá trị cấu hình | `system_settings` (chuỗi + `value_type`); Backend cache có TTL ngắn |

## 9. Quản lý thay đổi schema (migration)

- Migration đánh số `NNN_mota.sql`, **chỉ thêm mới**. `migrate.sh` lưu SHA-256 từng file vào `schema_migrations`; sửa file đã áp dụng ⇒ dừng với lỗi (đã kiểm thử).
- Sau mỗi thay đổi: `scripts/build_schema.sh` (sinh lại `schema.sql`, `seed.sql`), `scripts/generate_docs.py` (sinh lại ERD, từ điển, ma trận), chạy `tests/test_schema.py` và `tests/test_concurrency.py`.
- `schema.sql` đã ghi sẵn `schema_migrations` nên cài bằng `schema.sql` rồi chạy tiếp `migrate.sh` hoạt động đúng (đã kiểm thử).
- **Quy tắc thêm cột bắt buộc trên bảng lớn:** thêm cột `NULL`/có mặc định → backfill theo lô → siết `NOT NULL` (MySQL 8 hỗ trợ `ALGORITHM=INSTANT` cho nhiều trường hợp).

## 10. Dữ liệu & vòng đời

| Hạng mục | Chính sách đề xuất |
|---|---|
| `refresh_tokens`, `verification_tokens` | Job xóa bản ghi hết hạn/thu hồi/đã dùng quá 30 ngày (OTP: 7 ngày vì đã vô hiệu sau 5 phút) |
| `media_assets` | `PENDING` quá 1 giờ ⇒ xóa file trên nhà cung cấp + `DELETED`; `DELETED` quá 30 ngày ⇒ dọn bản ghi (trừ khi còn được tham chiếu) |
| `realtime_events` | Giữ 7 ngày sau `published_at`, rồi xóa; client dùng REST nếu quá cũ (`RESYNC_REQUIRED`) |
| `payment_webhook_events` | Giữ ≥ 13 tháng phục vụ đối soát/tranh chấp |
| `shipper_location_history` | Giữ 30 ngày (nếu bật tính năng) |
| `activity_logs`, `*_status_history` | Lưu trữ lâu dài; chỉ xóa bằng job lưu trữ có kiểm soát (trigger chỉ chặn `UPDATE`) |
| `notifications` | Giữ 90 ngày |
| Dữ liệu cá nhân | Khi người dùng yêu cầu xóa: ẩn danh hóa (`full_name`, `phone`, `email`) thay vì xóa cứng nếu đã có giao dịch |

Các con số trên là **đề xuất**, cần xác nhận theo yêu cầu pháp lý/kinh doanh.

## 11. Kiểm chứng đã thực hiện (Phase 1)

| Kiểm thử | Kết quả |
|---|---|
| Nạp 14 migration + 2 seed trên MySQL 8.0.46, nạp lại seed tham chiếu (idempotent) | ✅ |
| **Nâng cấp từ DB Phase 1.1** (001–009 + dữ liệu cũ, gồm đơn/chuyến giao thất bại cũ, Admin cũ, MoMo đang bật) lên 014 bằng `migrate.sh` thật: không mất dữ liệu, đơn cũ được backfill, Admin cũ → SUPER_ADMIN, chuyến `FAILED` cũ → `RETURNED`, mọi cổng online bị tắt; chạy lại bỏ qua cả 14; DB còn tài khoản không email thì migration 010 **dừng an toàn** | ✅ |
| `test_schema.py`: **275 kiểm tra** (ràng buộc, trigger, 4 máy trạng thái, RBAC Admin, phí/hoa hồng, cổng đặt hàng, hoàn tiền, media, slot shipper, OTP, tìm kiếm tiếng Việt, UTC, 16 bất biến dữ liệu) | ✅ 275/275 |
| Kiểm thử đột biến: gỡ từng ràng buộc ⇒ test tương ứng FAIL | ✅ test phát hiện được |
| `test_concurrency.py`: **14 kiểm tra** đa luồng (tối đa 20 luồng), gồm gửi lại OTP, tranh chấp ô giao ghép, **hoàn tiền đồng thời**, **hai Super Admin gỡ quyền nhau** | ✅ 14/14 |
| Quy trình vận hành: migrate lặp, `schema.sql` + migrate, chặn sửa migration, chặn seed demo ở production, backup → xóa DB → restore (khớp số bản ghi, bảng, trigger) | ✅ |
| Tải giả lập 50.000 đơn: nạp ~8 s, mọi truy vấn chính < 3 ms | ✅ (số đo sandbox) |
| ERD/từ điển sinh từ DB; 10+ sơ đồ Mermaid qua parser chính thức | ✅ |

**Chưa kiểm chứng / giới hạn:** chưa chạy trên `mysql:8.0` của Docker Hub (không có Docker ở môi trường phân tích); chưa đo tải thực tế nhiều người dùng đồng thời trên phần cứng thật; chưa kiểm thử với driver Dart (Phase 2); kịch bản đa luồng mới phủ các chốt chặn chính, chưa phủ deadlock giữa các luồng nghiệp vụ hoàn chỉnh (sẽ làm ở Phase 5/7 khi có Backend).

## 12. Thay đổi theo quyết định của chủ dự án (migration 009)

Ngày 11/12/2026 chủ dự án chốt 5 quyết định. Đối chiếu với DB và xử lý (chi tiết: [decision-log.md](../requirements/decision-log.md)):

| Quyết định | Phát hiện khi đối chiếu | Thay đổi ở DB (`009_otp_media_slots.sql`) | Dữ liệu cũ |
|---|---|---|---|
| **D1** Shipper 1 chuyến/lúc, DB phải mở rộng được | `UNIQUE(active_shipper_key)` là ràng buộc **cứng**: muốn giao ghép phải bỏ ràng buộc bằng migration và mất bảo vệ chống đua | Thay bằng mô hình ô: `shipper_profiles.max_concurrent_deliveries` (mặc định 1), `deliveries.slot_no`, `UNIQUE(shipper_id, slot_no)`, CHECK “hoạt động ⇔ có slot”, trigger chặn vượt giới hạn | Chuyến đang hoạt động được gán `slot_no = 1` (đúng quy tắc v1 trước đó) |
| **D2** OTP qua Email, lưu an toàn, hạn dùng, giới hạn thử và gửi lại | `token_hash` là SHA-256 trần: OTP 6 số **dò ngược được ngay** nếu lộ DB; thiếu trạng thái gửi email; không ràng buộc “1 mã hiệu lực”; thiếu hạn kiểm tra ở DB | `code_hash` (HMAC) + `code_salt`, `target_email`, `max_attempts`, `send_status/sent_at/send_error`, `invalidated_at`, `requested_ip`; UNIQUE mã hiệu lực; CHECK hạn/lượt thử/trạng thái gửi; index đếm gửi lại; 5 tham số `otp.*` ở `system_settings` | Mã chưa dùng trước đó bị thu hồi (chưa từng có Backend gửi) |
| **D3** Ảnh/hồ sơ ở Cloudinary hoặc Object Storage; MySQL chỉ lưu URL + metadata | Chỉ có các cột `*_url`: không metadata, không phân biệt công khai/riêng tư, **hồ sơ pháp lý có thể bị gắn URL công khai**, không vòng đời để dọn file | Bảng `media_assets` + cột `*_asset_id` (nullable, FK) ở 7 bảng; trigger hồ sơ chỉ nhận file PRIVATE; 5 tham số `media.*` | Giữ nguyên các cột `*_url` (không xóa dữ liệu); `asset_id` ban đầu NULL |
| **D4** Không dùng FCM | Không ảnh hưởng DB; ảnh hưởng tài liệu (R-03, FR, BR-NTF) và có hệ quả nghiệp vụ (đơn lỡ khi app đóng) | Không | – |
| **D5** Admin là Android app riêng, RBAC riêng | Phiên đăng nhập chưa gắn với ứng dụng nên token app Khách có thể bị dùng nhầm cho vai trò Admin nếu Backend sơ suất | `refresh_tokens.client_app` (+ index) | Hàng cũ (nếu có) nhận `CUSTOMER` |

**Nguyên tắc đã giữ:** migration chỉ **thêm/thay thế ràng buộc**, không sửa 001–008, không xóa dữ liệu nghiệp vụ; hành vi v1 không đổi (1 chuyến/shipper).

**Lưu ý vận hành đã kiểm chứng:**

- `client_app` là `ENUM NOT NULL` nên nếu Backend quên ghi, MySQL dùng giá trị đầu (`CUSTOMER`): **an toàn theo hướng đóng** (phiên chỉ làm mới được token Khách) nhưng che giấu lỗi lập trình ⇒ Backend phải luôn ghi tường minh (có test kiểm tra 4 giá trị hợp lệ).
- Gửi lại OTP đồng thời có thể làm một bên gặp deadlock `1213` thay vì `1062` (do khóa khoảng khi vô hiệu rồi chèn): cả hai đều là “thua cuộc hợp lệ”, Backend xử lý như nhau (test C9).
- Trigger đọc `shipper_profiles`, `media_assets`: là trigger mới nên cũng mang `DEFINER` của tài khoản chạy migration (xem cảnh báo trong [setup-guide.md](setup-guide.md#9-xử-lý-sự-cố)).

## 13. Thay đổi theo quyết định ngày 14/12 (migration 010–014)

Đối chiếu từng quyết định với DB (chi tiết và giả định: [decision-log.md](../requirements/decision-log.md)). Nguyên tắc giữ nguyên: migration chỉ thêm/thay ràng buộc, **không xóa dữ liệu nghiệp vụ, không sửa migration 001–009**; mỗi migration nhỏ để lỗi giữa chừng (MySQL không rollback DDL) dễ khôi phục.

| Migration | Quyết định | Thay đổi | Dữ liệu cũ |
|---|---|---|---|
| **010** `email_rbac` | N2 email bắt buộc; N6 phân cấp Admin | `users.email NOT NULL`; OTP thêm mục đích `EMAIL_CHANGE`, `SENSITIVE_ACTION`; vai trò `ADMIN` → `SUPER_ADMIN`, thêm `ADMIN_OPERATIONS`, `ADMIN_FINANCE`; bảng `permissions`, `role_permissions`, `system_counters`; trigger: chỉ Super Admin gán vai trò Admin, bảo vệ Super Admin cuối cùng | Đổi tên vai trò `ADMIN` giữ nguyên `id` nên mọi admin cũ thành SUPER_ADMIN. **Câu lệnh đầu tiên lỗi an toàn (chưa đổi gì) nếu còn tài khoản không có email** |
| **011** `fees_commission` | A3 phí/hoa hồng | `fee_configs` có phiên bản; 9 cột snapshot ở `orders` + CHECK + trigger bất biến; view `v_platform_daily_revenue`; **xóa 4 khóa phí ở `system_settings`** (chuyển sang `fee_configs`) | Đơn cũ: hoa hồng 0, nhà hàng nhận 100% tiền món, shipper nhận 100% phí giao, `fee_config_id` NULL |
| **012** `delivery_workflow` | A2, A4, N3, N5 | Trạng thái đơn `EXPIRED`; `confirm_deadline_at`; `restaurants.is_accepting_orders`; giao hàng nhiều lần (`attempt_no`, 1 lần mở/đơn), `WAITING_FOR_SHIPPER`→`WAITING_FOR_ASSIGNMENT`, thêm `RETURNED`, `FAILED` giữ ô; máy trạng thái giao hàng; `assigned_by_user_id`/`strategy` ở phân công; trigger cổng đặt hàng và guard đơn mới; trigger đánh giá theo chuyến `DELIVERED` | Nhà hàng đang ACTIVE tiếp tục nhận đơn; nhãn trạng thái lịch sử được đổi tên đúng một lần (trigger append-only tạm gỡ trong migration); chuyến `FAILED` cũ coi là `RETURNED`; hạn xác nhận 10 → 5 phút nếu còn mặc định |
| **013** `payments_refunds` | A1, A4 | `BANK_GATEWAY` → `PAYOS`; online mặc định tắt + CHECK chưa xác minh không bật được; `refund_mode`; `payment_url/deeplink/qr_payload`; máy trạng thái thanh toán + lịch sử; `payment_refunds` + máy trạng thái + lịch sử; bộ đếm `refund_reserved_amount` | Mọi phương thức online bị đặt `is_active = FALSE` |
| **014** `media_cloudinary` | N4 | `provider_resource_type`, `provider_delivery_type`, `provider_asset_id`, `upload_expires_at`, `verified_at`; CHECK Cloudinary chưa xác minh không READY, hồ sơ riêng tư dùng kiểu không công khai | Không ảnh hưởng |

**Sau khi áp migration** cần nạp lại seed tham chiếu (`migrate.sh` tự làm; `seed.sh reference` chạy lại an toàn) vì máy trạng thái, quyền RBAC, cấu hình phí và tham số mới nằm ở seed.

**Hai giới hạn của MySQL đã gặp và cách xử lý** (đều có test): (1) trigger **không được khóa-đọc chính bảng đang bị sửa** (lỗi 1442) ⇒ dùng bộ đếm ở bảng khác rồi khóa dòng đếm (`refund_reserved_amount`, `ACTIVE_SUPER_ADMINS`); (2) trigger đọc không khóa trong `REPEATABLE READ` có thể không thấy dữ liệu vừa commit của giao dịch khác ⇒ không dựa vào đọc không khóa để kiểm tra hạn mức.

## 14. Kế hoạch gỡ các cột `*_url` (chưa thực hiện)

Chủ dự án yêu cầu **không xóa các trường URL hiện có nếu chưa có kế hoạch migration rõ ràng**. Hiện **không cột nào bị xóa**. Nếu sau này muốn gỡ để tránh lưu hai nơi, đề xuất 4 giai đoạn (cần chủ dự án duyệt từng giai đoạn):

| Giai đoạn | Việc | Điều kiện chuyển tiếp |
|---|---|---|
| A (hiện tại) | Backend ghi **cả** `*_asset_id` và `*_url` trong một transaction; đọc từ `*_url` để hiển thị | `MediaService` chạy ổn định |
| B | **Backfill**: với mọi dòng có `*_url` mà `*_asset_id IS NULL`, tạo `media_assets` (provider `EXTERNAL`, `READY`) và gán `*_asset_id`; kiểm tra bằng truy vấn “không còn dòng mồ côi” | Truy vấn kiểm tra trả 0 dòng |
| C | API và Android đọc ảnh qua `*_asset_id` (join `media_assets.url`); Backend ngừng ghi `*_url` | Một bản phát hành Android đã được dùng rộng |
| D | Migration `DROP COLUMN *_url` (**có backup trước**, kiểm tra không còn truy vấn dùng cột) | Chủ dự án phê duyệt |

Chỉ A đang áp dụng. Các giai đoạn còn lại **không tự động thực hiện**.
