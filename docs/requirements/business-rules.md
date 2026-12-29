# Quy tắc nghiệp vụ – Fealen Delivery (v1)

Phiên bản: 1.2 (Phase 1 + quyết định của chủ dự án ngày 11/12 và 14/12/2026) · Trạng thái: **mọi câu hỏi mở đã được trả lời; mục đánh dấu ⚠ là giả định tôi đặt ra, liệt kê ở [decision-log.md §6](decision-log.md#6-giả-định-còn-lại-cần-xác-nhận)**

## Cách đọc tài liệu

- **Thực thi** cho biết quy tắc được bảo vệ ở đâu:
  - **DB** – ràng buộc/trigger MySQL (ghi rõ tên). Đây là *chốt chặn cuối*: sai cả khi Backend có lỗi.
  - **BE** – kiểm tra ở Backend (Dart). Phase 2+ sẽ hiện thực và có test.
  - **DB+BE** – cả hai lớp.
- Mã lỗi viết HOA (vd `ORDER_REQUIRES_PAYMENT`) là `MESSAGE_TEXT` mà trigger MySQL trả về; Backend ánh xạ sang HTTP status + thông báo tiếng Việt.
- Mọi quy tắc có ràng buộc DB đều được kiểm thử trong `database/tests/test_schema.py` (hiện 275 kiểm tra tuần tự + 14 kiểm tra đa luồng, đều đạt).
- Ngưỡng/giá trị số (phí ship, timeout…) lưu ở bảng `system_settings` để chỉnh được mà không sửa code.

## 1. Tài khoản & xác thực

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-AUTH-01 | Số điện thoại là định danh đăng nhập, duy nhất toàn hệ thống; chuẩn hóa thành chữ số (cho phép `+` đầu), 8–15 ký tự. | DB `uk_users_phone`, `chk_users_phone` + BE chuẩn hóa |
| BR-AUTH-02 | Email (nếu có) duy nhất. Nhiều tài khoản không có email là hợp lệ. | DB `uk_users_email` |
| BR-AUTH-03 | Mật khẩu chỉ lưu dạng hash (bcrypt cost ≥ 12 hoặc Argon2id). Không bao giờ ghi log, không trả về API. | BE |
| BR-AUTH-04 | Access token JWT sống ngắn (đề xuất 15 phút). Refresh token là chuỗi ngẫu nhiên, **chỉ lưu SHA-256** trong `refresh_tokens`. | BE + DB (`token_hash`) |
| BR-AUTH-05 | Refresh token **rotation**: mỗi lần làm mới sinh token mới, token cũ bị thu hồi (`ROTATED`, trỏ `replaced_by_id`). Dùng lại token đã thu hồi ⇒ coi là bị đánh cắp, thu hồi **cả family** (`REUSE_DETECTED`). | BE |
| BR-AUTH-06 | Đăng nhập sai liên tiếp ≥ 5 lần ⇒ khóa tạm 15 phút (`locked_until`). Kết hợp rate limit theo IP. | BE |
| BR-AUTH-07 | Tài khoản `LOCKED`/`DELETED`/`PENDING` không đăng nhập được; khóa tài khoản thu hồi mọi refresh token. | BE |
| BR-AUTH-08 | Quên mật khẩu bằng **OTP gửi qua Email** (chi tiết ở mục 1A). Đặt lại mật khẩu thành công ⇒ thu hồi **mọi** phiên đăng nhập (`PASSWORD_CHANGED`). | BE + DB (`verification_tokens`) |
| BR-AUTH-09 | Một user có thể có nhiều role (`user_roles`). Quyền được kiểm tra theo role **và** quyền sở hữu tài nguyên. | DB (PK `user_id, role_id`) + BE |
| BR-AUTH-10 | Chỉ Admin được gán/thu hồi role; mọi thay đổi ghi `activity_logs`. | BE |
| BR-AUTH-11 | Xóa tài khoản là **xóa mềm** (`status=DELETED`, `deleted_at`). Không xóa cứng user đã có đơn. | DB (FK `RESTRICT`) |
| BR-AUTH-12 | **Mỗi trong 4 ứng dụng có phiên đăng nhập riêng.** Đăng nhập khai báo `clientApp` (CUSTOMER/RESTAURANT/SHIPPER/ADMIN); chỉ thành công nếu tài khoản có role tương ứng. Access token mang claim `app`; refresh token gắn `client_app` và **chỉ đổi được token cho đúng app đó**. Token của app Khách **không** gọi được API Admin dù user cũng là Admin. | DB (`refresh_tokens.client_app`) + BE |
| BR-AUTH-13 | **Admin là ứng dụng Android riêng**, chung Backend nhưng chỉ gọi `/api/v1/admin/*` và API dùng chung. Admin có **3 vai trò**: `SUPER_ADMIN` (toàn quyền), `ADMIN_OPERATIONS` (đơn hàng, nhà hàng, shipper, giao hàng), `ADMIN_FINANCE` (thanh toán, hoàn tiền, báo cáo tài chính). Quyền chi tiết do bảng `permissions`/`role_permissions` quyết định ([ma trận](admin-rbac-matrix.md)); endpoint Admin kiểm **quyền cụ thể** và `app=ADMIN`. | DB (`roles`, `permissions`, `role_permissions`) + BE |
| BR-AUTH-13a | **Không có đăng ký Admin công khai.** SUPER_ADMIN đầu tiên tạo bằng **CLI hoặc seed bảo mật** (ngoài repo; mật khẩu nhập lúc chạy, không commit). Chỉ SUPER_ADMIN gán/thu hồi vai trò Admin; mọi lần ghi `activity_logs`. Luôn còn ít nhất 1 SUPER_ADMIN đang hoạt động (không gỡ vai trò, khóa, xóa được người cuối cùng). | DB `ADMIN_ROLE_REQUIRES_SUPER_ADMIN_ASSIGNER`, `LAST_SUPER_ADMIN_PROTECTED` (có test đa luồng C12) + BE |
| BR-AUTH-14 | **Email bắt buộc khi đăng ký** (mọi vai trò); email duy nhất. **Phải xác minh email (OTP) trước khi đặt hàng.** | DB `users.email NOT NULL`, `uk_users_email`, trigger `ORDER_REQUIRES_VERIFIED_EMAIL` + BE |

## 1A. OTP qua Email (quên mật khẩu, xác minh email)

Backend Dart chịu trách nhiệm **tạo OTP, gửi email, xác thực và xử lý hết hạn**. Giá trị số lưu ở `system_settings` (chỉnh được không cần sửa code); giá trị dưới đây là **mặc định đề xuất**.

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-OTP-01 | OTP là chuỗi số ngẫu nhiên an toàn mật mã (CSPRNG), độ dài `otp.length` (6). Không bao giờ ghi log, không trả về API, không lưu thô. | BE + DB (không có cột nào chứa OTP thô – có test) |
| BR-OTP-02 | **Lưu an toàn:** `code_hash = HMAC-SHA256(khóa bí mật server, salt ‖ user_id ‖ purpose ‖ OTP)`, kèm `code_salt` ngẫu nhiên riêng từng lần gửi. Không dùng SHA-256 trần (OTP 6 số chỉ có 1.000.000 khả năng, dò ngược gần như tức thì nếu lộ DB). Khóa bí mật `OTP_HMAC_SECRET` chỉ ở `.env` của server. So sánh bằng thuật toán thời gian hằng định. | BE + DB (`code_hash`, `code_salt`) |
| BR-OTP-03 | **Hết hạn:** hiệu lực `otp.ttl_minutes` (5 phút). Quá hạn ⇒ không dùng được; so sánh thời gian bằng đồng hồ DB (UTC) để tránh lệch giờ giữa các máy. | DB (`chk_verification_tokens_expiry`) + BE |
| BR-OTP-04 | **Giới hạn số lần thử:** tối đa `otp.max_attempts` (5) lần nhập sai cho mỗi mã; đạt ngưỡng ⇒ mã bị khóa, phải xin mã mới. Tăng lượt thử bằng câu lệnh nguyên tử `UPDATE … SET attempt_count=attempt_count+1 WHERE … AND attempt_count < max_attempts` **trước** khi so sánh mã (không cho đoán song song vượt giới hạn). | DB (`chk_verification_tokens_attempts`) + BE |
| BR-OTP-05 | **Giới hạn gửi lại:** tối thiểu `otp.resend_cooldown_seconds` (60 s) giữa 2 lần gửi; tối đa `otp.max_sends_per_hour` (5) lần/giờ cho mỗi (tài khoản, mục đích); thêm giới hạn theo IP ở tầng rate-limit. | BE (đếm theo `idx_verification_tokens_rate`) |
| BR-OTP-06 | **Mỗi (user, mục đích) chỉ có tối đa 1 mã đang hiệu lực.** Gửi lại = vô hiệu mã cũ (`invalidated_at`) rồi tạo mã mới trong cùng transaction. Hai yêu cầu đồng thời: chỉ một thắng, bên còn lại nhận `1062`/deadlock `1213` ⇒ trả “vui lòng chờ”/thử lại. | DB `uk_verification_tokens_active` (có test đa luồng C9) |
| BR-OTP-07 | Dùng thành công ⇒ `consumed_at` được đặt **nguyên tử** (`WHERE consumed_at IS NULL`, kiểm `affected_rows = 1`) để một OTP chỉ dùng được một lần. | BE |
| BR-OTP-08 | **Chống dò tài khoản (enumeration):** yêu cầu OTP luôn trả cùng một thông điệp và thời gian xấp xỉ dù email có tồn tại hay không; lỗi xác thực dùng một thông điệp chung (“Mã OTP không hợp lệ hoặc đã hết hạn”). | BE |
| BR-OTP-09 | Mã gửi tới email **đã lưu lúc yêu cầu** (`target_email`); đổi email sau đó không làm mã cũ bị gửi nhầm. Đặt lại mật khẩu thành công ⇒ thu hồi mọi refresh token, vô hiệu mọi OTP còn lại của user, ghi `activity_logs`. | DB + BE |
| BR-OTP-10 | **Gửi email** qua `EmailSender` cấu hình bằng biến môi trường (SMTP hoặc API của nhà cung cấp). Trạng thái gửi ghi ở `send_status` (`PENDING/SENT/FAILED`, `sent_at`, `send_error` – không chứa OTP). Gửi lỗi ⇒ trả thông điệp chung và cho phép yêu cầu lại (tính vào giới hạn). Không gửi email trong transaction giữ khóa. Chế độ in OTP ra console **chỉ** cho `APP_ENV=development/test`. | BE + DB |
| BR-OTP-11 | OTP email dùng cho: **xác minh email** (`EMAIL_VERIFY`, bắt buộc trước khi đặt hàng), **quên mật khẩu** (`PASSWORD_RESET`), **đổi email** (`EMAIL_CHANGE`, gửi tới email mới), **xác thực lại thao tác nhạy cảm** (`SENSITIVE_ACTION`, ví dụ duyệt/xử lý hoàn tiền ⚠). Cùng cơ chế hạn dùng, giới hạn thử và giới hạn gửi lại. `PHONE_VERIFY` là giá trị dự phòng, v1 không dùng. | DB (`verification_tokens.purpose`) + BE |

## 2. Nhà hàng & thực đơn

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-RST-01 | Nhà hàng mới đăng ký ở `PENDING`; chỉ hiển thị cho khách và nhận đơn khi Admin duyệt ⇒ `ACTIVE`. | BE |
| BR-RST-02 | Duyệt/từ chối nhà hàng ghi `approved_by`, `approved_at`, `status_reason`; từ chối bắt buộc có lý do. | BE |
| BR-RST-03 | Người dùng chỉ quản lý nhà hàng mà mình là thành viên `ACTIVE` (`restaurant_members`). | BE |
| BR-RST-04 | `PAUSED` (tạm nghỉ dài) và `SUSPENDED` (Admin đình chỉ) không nhận đơn mới; đơn đang xử lý vẫn tiếp tục. | DB (cổng đặt hàng) + BE |
| BR-RST-05 | Khách **chỉ đặt hàng tại nhà hàng đang mở cửa và đang nhận đơn**: `status=ACTIVE` **và** `is_accepting_orders=TRUE` **và** trong khung giờ `opening_time`–`closing_time` theo **giờ Việt Nam** (đóng < mở nghĩa là qua nửa đêm) **và** chưa xóa. Nhà hàng tự bật/tắt “đang nhận đơn”; nhà hàng mới được duyệt mặc định **chưa** nhận đơn cho tới khi chủ nhà hàng bật. Danh sách nhà hàng cho khách phản ánh đúng điều kiện này. | DB `ORDER_RESTAURANT_NOT_ACCEPTING` (status + accepting) + BE (giờ mở cửa) |
| BR-MENU-01 | Món thuộc đúng 1 nhà hàng và 1 danh mục. | DB (FK `NOT NULL`) |
| BR-MENU-02 | Danh mục riêng của nhà hàng A không được gán cho món của nhà hàng B. Danh mục hệ thống (`restaurant_id IS NULL`) dùng chung. | DB `FOOD_CATEGORY_BELONGS_TO_OTHER_RESTAURANT` |
| BR-MENU-03 | Tên danh mục duy nhất trong phạm vi (hệ thống / từng nhà hàng), không phân biệt hoa-thường-dấu. | DB `uk_categories_scope_name` |
| BR-MENU-04 | Giá món ≥ 0 (VND). Đổi giá **không** ảnh hưởng đơn đã đặt (snapshot). | DB `chk_foods_price` + snapshot |
| BR-MENU-05 | “Hết món” = `is_available=FALSE` (nhà hàng bật/tắt trong ngày). “Xóa” món = xóa mềm `deleted_at`; **không bao giờ xóa cứng** món đã nằm trong đơn. | DB (FK `RESTRICT`) + BE |
| BR-MENU-06 | Danh mục có món đang dùng không được xóa cứng; ẩn bằng `is_active=FALSE`/`deleted_at`. | DB (FK `RESTRICT`) |
| BR-MENU-07 | Tìm kiếm món theo tên dùng `LIKE '%từ khóa%'` trên collation không phân biệt dấu/hoa-thường (gõ “pho” ra “Phở”). Chỉ trả món chưa xóa, đang bán, của nhà hàng `ACTIVE`. | DB (collation) + BE |

## 3. Địa chỉ, giỏ hàng, yêu thích

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-ADR-01 | Mỗi user có nhiều địa chỉ nhưng **tối đa 1 địa chỉ mặc định** (không tính địa chỉ đã xóa mềm). Đặt mặc định mới ⇒ BE bỏ cờ mặc định của địa chỉ cũ trong cùng transaction. | DB `uk_user_addresses_default` |
| BR-ADR-02 | Sửa/xóa địa chỉ **không** ảnh hưởng đơn cũ (đơn lưu snapshot địa chỉ). | DB (cột `*_snapshot`) |
| BR-CART-01 | Mỗi user có đúng 1 giỏ hàng đang hoạt động; “xóa giỏ” là xóa các `cart_items`. | DB `uk_carts_user` |
| BR-CART-02 | Giỏ chỉ chứa món của **1 nhà hàng** (`carts.restaurant_id`). Thêm món nhà hàng khác ⇒ BE hỏi khách có muốn xóa giỏ cũ; DB chặn nếu BE bỏ sót. | DB `CART_RESTAURANT_CONFLICT` + BE |
| BR-CART-03 | Số lượng mỗi dòng từ 1 đến 99; mỗi món xuất hiện tối đa 1 dòng (tăng số lượng thay vì thêm dòng). | DB `chk_cart_items_quantity`, `uk_cart_items_cart_food` |
| BR-CART-04 | Giỏ **không lưu giá**. Giá luôn lấy từ `foods.price` tại thời điểm hiển thị/đặt; món hết hàng/đã xóa được cảnh báo khi xem giỏ. | DB (không có cột giá) + BE |
| BR-FAV-01 | Mỗi (user, món) tối đa 1 bản ghi yêu thích; thêm/xóa lặp lại phải idempotent (không báo lỗi). | DB PK + BE |

## 4. Đặt hàng & tính tiền

### 4.1 Điều kiện tạo đơn (Backend kiểm tra toàn bộ, **không tin dữ liệu giá từ Android**)

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-ORD-01 | Client chỉ gửi: địa chỉ, phương thức thanh toán, mã giảm giá (tùy chọn), ghi chú. **Danh sách món và số lượng lấy từ giỏ hàng trên server**; mọi số tiền do Backend tính. | BE |
| BR-ORD-02 | Một đơn chỉ thuộc **1 nhà hàng** (v1). | DB `ORDER_ITEM_DIFFERENT_RESTAURANT` |
| BR-ORD-03 | Nhà hàng phải đang mở cửa và đang nhận đơn (BR-RST-05); mọi món còn bán (`is_available`, chưa xóa); `subtotal ≥ min_order_amount`. | DB (cổng) + BE |
| BR-ORD-04 | Địa chỉ giao phải thuộc chính khách đặt; khoảng cách nhà hàng - khách (do `MapService` ước lượng, v1 bằng Haversine) không vượt `delivery.max_distance_km`. Tọa độ lấy từ địa chỉ/nhà hàng trong DB, **không hardcode**. | BE |
| BR-ORD-05 | Header `Idempotency-Key` bắt buộc khi tạo đơn: gửi lại cùng key (do mạng chập chờn) trả về đơn đã tạo, không tạo đơn thứ hai. | DB `uk_orders_customer_idem` |
| BR-ORD-06 | Tạo đơn là **một transaction**: khóa giỏ → kiểm tra món → snapshot `order_items` → tính tiền → lưu `orders`, `payments`, (`coupon_usages`) → ghi `order_status_history` + `realtime_events` → commit. Lỗi ở bất kỳ bước nào ⇒ rollback toàn bộ. | BE (chi tiết ở `database-design.md`) |
| BR-ORD-07 | Sau khi tạo đơn thành công ⇒ xóa các `cart_items` của khách. | BE (cùng transaction) |
| BR-ORD-08 | **Chỉ khách đã xác minh email mới đặt được.** | DB `ORDER_REQUIRES_VERIFIED_EMAIL` + BE |
| BR-ORD-09 | Khi tạo đơn Backend đặt `confirm_deadline_at = bây giờ + order.restaurant_confirm_timeout_minutes` (**mặc định 5 phút, cấu hình được**). Đơn thanh toán online: hạn được đặt lại khi thanh toán `PAID` (lúc nhà hàng thực sự thấy đơn). | DB (`confirm_deadline_at`) + BE |

### 4.2 Phí giao hàng, hoa hồng và công thức tính tiền

Cấu hình MVP (**giả định ban đầu để kiểm thử, không phải giá cố định**): phí giao **15.000 VNĐ cố định**; shipper nhận **100%** phí giao; nền tảng thu **10% hoa hồng trên tiền món**; nhà hàng nhận **90%** tiền món. Các số này nằm ở bảng `fee_configs` (có phiên bản), **không** hardcode ở Backend hay Android.

```
line_total          = unit_price × quantity                    (unit_price = foods.price tại thời điểm đặt)
subtotal            = Σ line_total                             (tiền món)
delivery_fee        = fee_config.delivery_fee_flat             (công thức FLAT_FEE_PERCENT_COMMISSION; MVP 15.000)
discount_amount     = coupon.PERCENT      : min( ⌊subtotal × % / 100⌋ , max_discount_amount )
                    = coupon.FIXED_AMOUNT : min( discount_value , subtotal )
total_amount        = subtotal + delivery_fee − discount_amount   (số tiền khách trả)

platform_commission = round(subtotal × platform_commission_rate)  (MVP: 10% tiền món)
restaurant_payout   = subtotal − platform_commission              (MVP: 90% tiền món)
shipper_payout      = round(delivery_fee × shipper_share_rate)    (MVP: 100% phí giao)
```

Ví dụ đơn demo #1: tiền món 110.000đ ⇒ hoa hồng 11.000đ, nhà hàng nhận 99.000đ; phí giao 15.000đ ⇒ shipper nhận 15.000đ; giảm giá 11.000đ ⇒ khách trả 114.000đ.

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-PRC-01 | `line_total = unit_price × quantity`, `total = subtotal + delivery_fee − discount`, `discount ≤ subtotal`, mọi số tiền ≥ 0. | DB `chk_order_items_values`, `chk_orders_total`, `chk_orders_amounts` |
| BR-PRC-02 | **Backend tự tính toàn bộ**; Android không gửi và không biết công thức/số tiền cố định, chỉ hiển thị kết quả server trả về. | BE |
| BR-PRC-03 | **Snapshot tại thời điểm đặt hàng:** `fee_config_id`, `fee_formula_code`, `platform_commission_rate`, `platform_commission`, `restaurant_payout`, `shipper_share_rate`, `shipper_payout`, `distance_km`, `distance_source` được lưu vào đơn và **bất biến** (cùng tiền/khách/nhà hàng/mã đơn và các dòng `order_items`). Đổi cấu hình phí sau đó không làm đổi đơn cũ. | DB `ORDER_FINANCIALS_IMMUTABLE`, `ORDER_ITEMS_IMMUTABLE` |
| BR-PRC-04 | Hoa hồng không vượt tiền món và khớp `tỷ lệ × tiền món` (sai số làm tròn < 1 VND); `restaurant_payout = subtotal − hoa hồng` đúng từng đồng; `shipper_payout ≤ delivery_fee` và khớp tỷ lệ. | DB `chk_orders_commission`, `chk_orders_shipper_payout`, `chk_orders_rates` |
| BR-PRC-05 | **Cấu hình phí có phiên bản.** Mỗi phạm vi (toàn hệ thống hoặc riêng từng nhà hàng, ghi đè) chỉ có **một** cấu hình `ACTIVE`; Backend chọn cấu hình riêng của nhà hàng nếu có, ngược lại cấu hình chung, theo `effective_from/to`. | DB `uk_fee_configs_active_scope` + BE |
| BR-PRC-06 | **Đổi công thức/mức phí:** tạo bản `DRAFT` → kích hoạt (bản cũ chuyển `ARCHIVED`) trong một transaction. Bản `ACTIVE`/`ARCHIVED` **bất biến**. Công thức mới = mã `formula_code` mới + một `FeeCalculator` mới ở Backend (không đổi schema). Cột dự phòng `delivery_fee_per_km`, `free_distance_km` cho công thức tính theo km. | DB `FEE_CONFIG_IMMUTABLE` + BE |
| BR-PRC-07 | Làm tròn về đồng VNĐ (half-up). Giảm giá chỉ áp lên **tiền món**, không áp lên phí giao. **Chi phí mã giảm giá do nền tảng chịu**: hoa hồng và tiền nhà hàng nhận tính trên tiền món **trước** giảm giá. ⚠ giả định, chờ xác nhận. | BE |
| BR-PRC-08 | Doanh thu nhà hàng = Σ `restaurant_payout` của đơn `DELIVERED`; doanh thu nền tảng = hoa hồng + (phí giao − tiền shipper) − chi phí giảm giá. Ngày báo cáo theo giờ VN (UTC+7). | DB views `v_restaurant_daily_revenue`, `v_platform_daily_revenue` |
| BR-PRC-09 | Thu nhập shipper = `orders.shipper_payout` của chuyến **`DELIVERED`** (ghi vào `deliveries.shipper_earning`); chuyến thất bại không có thu nhập (đền bù chuyến thất bại chưa mô hình hóa ⚠). | BE |
| BR-PRC-10 | **Chưa thiết kế quyết toán/chi trả (payout)** cho nhà hàng và shipper, cũng như đối soát tiền mặt COD: v1 chỉ lưu snapshot số tiền. ⚠ | – |
| BR-PRC-11 | Xem cấu hình phí: SUPER_ADMIN, ADMIN_FINANCE (`FEE_CONFIG_VIEW`); tạo/kích hoạt: chỉ SUPER_ADMIN (`FEE_CONFIG_MANAGE`). | BE + RBAC |

### 4.3 Vòng đời, hủy đơn, hết hạn

Sơ đồ và **ma trận “ai được chuyển trạng thái nào”** sinh trực tiếp từ DB: [đơn hàng](order-status-matrix.md) · [giao hàng](delivery-status-matrix.md) · [thanh toán](payment-status-matrix.md) · [hoàn tiền](refund-status-matrix.md).

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-STA-01 | Chỉ các chuyển trạng thái có trong `order_status_transitions` mới hợp lệ. Trạng thái cuối: `DELIVERED`, `CANCELLED`, `EXPIRED`. **`DELIVERY_FAILED` KHÔNG phải trạng thái cuối** (chờ Admin quyết định, mục 5). | DB `ORDER_INVALID_STATUS_TRANSITION` |
| BR-STA-02 | **Khách không được tự đổi trạng thái** ngoại trừ hủy đơn khi còn `PENDING_CONFIRMATION`. | DB (ma trận, có test) + BE |
| BR-STA-03 | **Nhà hàng được hủy/từ chối đơn trước khi bắt đầu chuẩn bị** (khi `PENDING_CONFIRMATION` và `CONFIRMED`), **bắt buộc có lý do**. **Sau khi bắt đầu chuẩn bị (`PREPARING`), nhà hàng không tự hủy được; việc hủy cần Admin xử lý** (ADMIN_OPERATIONS hoặc SUPER_ADMIN, bắt buộc lý do). | DB (ma trận + `chk_orders_cancel`) + BE |
| BR-STA-04 | `PICKED_UP`, `DELIVERING`, `DELIVERED` yêu cầu chuyến giao tương ứng và **chỉ shipper được phân công** mới thực hiện được (shipper khác ⇒ `403`). | DB `ORDER_REQUIRES_ASSIGNED_SHIPPER` + BE |
| BR-STA-05 | `DELIVERED` chỉ hợp lệ khi chuyến giao `DELIVERED`; `DELIVERY_FAILED` chỉ khi có chuyến `FAILED`. Thứ tự trong transaction: cập nhật `deliveries` trước, `orders` sau. | DB `ORDER_DELIVERED_REQUIRES_DELIVERY_DELIVERED`, `ORDER_FAILED_REQUIRES_DELIVERY_FAILED` |
| BR-STA-06 | Mỗi lần đổi trạng thái ghi **một dòng** `order_status_history` (ai, vai trò, khi nào, ghi chú) trong cùng transaction; bảng chỉ ghi thêm. | DB `APPEND_ONLY_TABLE` + BE |
| BR-STA-07 | Hủy/hết hạn bắt buộc có `cancel_actor` và `cancellation_reason` (khách không nhập ⇒ Backend điền “Khách hàng hủy đơn”). | DB `chk_orders_cancel` |
| BR-STA-08 | **Không xóa cứng đơn hàng**; hủy = chuyển `CANCELLED`, hết hạn = `EXPIRED`. | DB `ORDER_HARD_DELETE_FORBIDDEN` |
| BR-STA-09 | **Hết hạn xác nhận:** đơn `PENDING_CONFIRMATION` quá `confirm_deadline_at` (**mặc định 5 phút**, cấu hình `order.restaurant_confirm_timeout_minutes`) ⇒ job của Backend chuyển `EXPIRED` (`cancel_actor=SYSTEM`) và **trong cùng transaction**: hủy chuyến giao nếu có; trả mã giảm giá (`coupon_usages → RELEASED`, giảm `used_count`); thanh toán chưa thu ⇒ `CANCELLED`; **đã thanh toán online ⇒ tạo yêu cầu hoàn tiền** (BR-RFD-02); ghi `notifications` và phát sự kiện `ORDER_EXPIRED` cho **khách hàng và nhà hàng**. Backend **từ chối xác nhận sau hạn** (so bằng đồng hồ DB). Đơn online chưa thanh toán kịp hạn thanh toán (BR-PAY-04) cũng `EXPIRED`. | DB (`EXPIRED` chỉ SYSTEM, `idx_orders_confirm_deadline`) + BE (job) |
| BR-STA-10 | Hủy đơn (khách/nhà hàng/Admin): trước hết **đóng mọi chuyến giao** (hủy chuyến, trả ô cho shipper), rồi mới chuyển đơn `CANCELLED` — DB không cho hủy khi còn chuyến mở; cùng transaction: trả mã giảm giá, xử lý thanh toán (COD/chưa thu ⇒ `CANCELLED`, không hoàn; online đã `PAID` ⇒ yêu cầu hoàn tiền). | DB `ORDER_REQUIRES_DELIVERY_CLOSED` + BE |
| BR-STA-11 | Không thể hủy đơn khi hàng đang trên đường (`PICKED_UP`/`DELIVERING`): chỉ báo giao thất bại (mục 5). | DB (ma trận + trigger) |

### 4.4 Bản đồ và khoảng cách

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-MAP-01 | Dữ liệu bản đồ lấy từ **OpenStreetMap**. Khoảng cách ước lượng đường chim bay bằng **Haversine** (`distance_source=HAVERSINE`); có thể tích hợp **OSRM** sau để tính tuyến thực tế (`OSRM`). | BE + DB (`orders.distance_source`) |
| BR-MAP-02 | Mọi tính toán/truy vấn bản đồ đi qua **`MapService`** (interface: `distance`, `geocode`, `route`) để thay nhà cung cấp không ảnh hưởng nghiệp vụ. v1 chỉ hiện thực Haversine. | BE ([service-abstractions.md](../architecture/service-abstractions.md)) |
| BR-MAP-03 | **Không hardcode tọa độ** (nhà hàng, khu vực, mặc định): lấy từ `restaurants`, `user_addresses`; thiếu tọa độ ⇒ Backend từ chối tạo đơn với lỗi rõ ràng. | BE |
| BR-MAP-04 | Khoảng cách chỉ dùng cho giới hạn `delivery.max_distance_km` và snapshot; **phí giao v1 là phí cố định** nên không phụ thuộc khoảng cách. | BE |
| BR-MAP-05 | Dịch vụ tile/geocoding công cộng của OpenStreetMap có chính sách sử dụng hạn chế: dùng nhà cung cấp tile/geocoder phù hợp hoặc tự host khi triển khai thật. ⚠ chưa xác minh chính sách hiện hành. | Vận hành |

## 5. Giao hàng & shipper

Phiên bản đầu: **Admin phân công thủ công**. Thiết kế mở rộng được cho điều phối tự động và giao ghép (chỉ thêm logic, không đổi schema).

```mermaid
flowchart TD
    A[Nhà hàng xác nhận đơn] --> B[Tạo lần giao: WAITING_FOR_ASSIGNMENT]
    B --> C[Admin chọn shipper: ASSIGNED]
    C --> D{Shipper phản hồi}
    D -- xác nhận --> E[ACCEPTED]
    D -- từ chối hoặc quá hạn --> B
    E --> F[PICKED_UP]
    F --> G[DELIVERING]
    G -- giao xong --> H[DELIVERED: đóng chuyến]
    F -- không giao được --> I[FAILED: shipper ghi lý do]
    G -- không giao được --> I
    I --> J[Shipper trả món về nhà hàng]
    J --> K[Nhà hàng xác nhận nhận lại: RETURNED, đóng chuyến]
    K --> L{Admin quyết định}
    L -- giao lại --> M[Đơn READY_FOR_PICKUP, lần giao tiếp theo]
    M --> B
    L -- kết thúc đơn --> N[Đơn CANCELLED]
```

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-SHP-01 | Shipper mới ở `PENDING`; chỉ được phân công sau khi Admin duyệt hồ sơ (`APPROVED`). Chỉ bật “sẵn sàng” (`is_available`) khi đã `APPROVED`. | DB `chk_shipper_profiles_available` + BE |
| BR-SHP-02 | Shipper `REJECTED`/`SUSPENDED` không được phân công; đang giao dở thì hoàn tất chuyến hiện tại. | BE |
| BR-DLV-01 | Khi nhà hàng xác nhận đơn, Backend tạo **lần giao** (`deliveries`, `attempt_no=1`) ở trạng thái **`WAITING_FOR_ASSIGNMENT`** (chờ Admin phân công) trong cùng transaction. “Chờ phân công” là trạng thái của lần giao (khách thấy “Đang tìm shipper”); nhà hàng vẫn chuẩn bị song song ⚠. | DB + BE |
| BR-DLV-02 | **Phân công thủ công:** Admin có quyền `DELIVERY_ASSIGN` chọn shipper đủ điều kiện (đã duyệt, đang sẵn sàng, còn ô trống) ⇒ chuyến `ASSIGNED`, ghi `delivery_assignment_attempts` (`OFFERED`, `assigned_by_user_id`, `strategy=MANUAL_ADMIN`), **gửi thông báo cho shipper** (TCP khi app mở, kèm `notifications`). Shipper **xác nhận** (`ACCEPTED`) trong `assignment.offer_timeout_seconds` (60 giây). **Từ chối (kèm lý do) hoặc quá hạn** ⇒ lời mời `REJECTED`/`EXPIRED`, chuyến quay về `WAITING_FOR_ASSIGNMENT`, **thông báo Admin để phân công lại**; hệ thống **không tự mời shipper khác** ở v1. | DB (`uk_assignment_open_offer`, ma trận giao hàng) + BE (job hết hạn lời mời) |
| BR-DLV-03 | Sau `assignment.max_attempts` (5) lần phân công không thành công cho cùng một lần giao, hệ thống cảnh báo Admin ưu tiên xử lý. | BE |
| BR-DLV-04 | **v1: mỗi shipper chỉ giao 1 đơn đang hoạt động tại một thời điểm.** Chuyến chiếm một **ô** (`slot_no`) từ lúc `ASSIGNED` tới khi **đóng chuyến**: `DELIVERED`, `RETURNED` (nhà hàng xác nhận nhận lại món sau giao thất bại) hoặc `CANCELLED`; hoặc khi chuyến quay về `WAITING_FOR_ASSIGNMENT`. **`FAILED` vẫn giữ ô** vì shipper còn đang mang đơn về. Chỉ sau khi chuyến đóng hợp lệ shipper mới được phân công đơn mới. | DB `uk_deliveries_shipper_slot`, `chk_deliveries_slot_matches_status` |
| BR-DLV-04a | **Mở rộng giao ghép:** `shipper_profiles.max_concurrent_deliveries` (v1 = 1). `UNIQUE(shipper_id, slot_no)` + trigger `DELIVERY_SLOT_EXCEEDS_SHIPPER_LIMIT` đảm bảo không vượt giới hạn kể cả khi đua nhau; tăng giới hạn bằng một câu `UPDATE`, không đổi schema. Backend cấp ô trống nhỏ nhất sau khi khóa hàng `shipper_profiles`. | DB (test đơn lẻ + đa luồng C3, C10) |
| BR-DLV-05 | Backend đồng bộ `orders.status` với chuyến giao trong **cùng transaction**: `ACCEPTED→PICKED_UP`⇔đơn `PICKED_UP`; `DELIVERING`⇔`DELIVERING`; `DELIVERED`⇔`DELIVERED`; `FAILED`⇔`DELIVERY_FAILED`. | DB (trigger đơn) + BE |
| BR-DLV-06 | Trạng thái có người nhận thì bắt buộc có `shipper_id` **và** `slot_no`; `WAITING_FOR_ASSIGNMENT` không có `shipper_id`; trạng thái đã đóng không giữ `slot_no`; `FAILED/RETURNED` bắt buộc `failure_reason`; `RETURNED` bắt buộc `returned_at`. | DB `chk_deliveries_*` |
| BR-DLV-07 | **Giao thất bại:** shipper phải ghi **lý do** (`failure_reason`, bắt buộc) ⇒ chuyến `FAILED` + đơn `DELIVERY_FAILED` (cùng transaction), Backend lưu lịch sử. Giao thất bại **không bao giờ tự động được coi là hoàn tất** và **không tự hoàn tiền**. | DB + BE |
| BR-DLV-08 | **Trả món:** shipper trả món về nhà hàng; **chủ/nhân viên nhà hàng xác nhận đã nhận lại** (`FAILED→RETURNED`, ghi `returned_at`, `return_confirmed_by`, ghi chú) ⇒ chuyến đóng, shipper được trả ô. Trường hợp nhà hàng không xác nhận được, Admin có thể đóng chuyến thay (có lý do, ghi `activity_logs`) ⚠. | DB (ma trận: `FAILED→RETURNED` chỉ RESTAURANT/ADMIN) + BE |
| BR-DLV-09 | **Quyết định của Admin** (chỉ sau khi chuyến đã đóng; DB chặn nếu còn chuyến mở): (a) **giao lại** ⇒ đơn `DELIVERY_FAILED→READY_FOR_PICKUP` và tạo lần giao `attempt_no+1` ở `WAITING_FOR_ASSIGNMENT`; (b) **kết thúc đơn** ⇒ đơn `CANCELLED` (có lý do). Cả hai cần `ORDER_MANAGE`. | DB `ORDER_REQUIRES_DELIVERY_CLOSED` + BE |
| BR-DLV-10 | **Nhiều lần giao:** mỗi đơn có nhiều lần giao theo thời gian (`attempt_no`), tại một thời điểm chỉ 1 lần còn mở. v1 giới hạn `delivery.max_attempts_per_order` = **2** (1 lần đầu + 1 giao lại) ⚠; nâng lên tối đa 10 bằng cấu hình. | DB `uk_deliveries_open_attempt`, `DELIVERY_ATTEMPT_LIMIT_REACHED` (test) |
| BR-DLV-11 | **Mở rộng điều phối tự động:** `dispatch.mode = MANUAL` (v1). Giao diện `DispatchStrategy` ở Backend; mỗi lần phân công ghi `strategy` (`MANUAL_ADMIN`, sau này `AUTO_NEAREST`...) và ma trận giao hàng đã cho phép tác nhân `SYSTEM` phân công, nên bật tự động chỉ cần thêm cài đặt + đổi cấu hình. | DB (`strategy`, ma trận) + BE |
| BR-DLV-12 | Nhật ký trạng thái giao hàng chỉ ghi thêm. | DB `APPEND_ONLY_TABLE` |
| BR-DLV-13 | (Tùy chọn v1.1) Vị trí shipper: bảng đã có sẵn, **chưa có API/UI trong v1**; cần chính sách xóa dữ liệu cũ. | DB |
| BR-DLV-14 | Đánh giá shipper tính cho shipper của chuyến **`DELIVERED`** (đơn có thể có nhiều lần giao). | DB `REVIEW_SHIPPER_MISMATCH` |

## 6. Thanh toán

Ba phương thức: **COD** (tiền mặt khi nhận hàng), **MoMo** (ví điện tử), **PayOS** (thanh toán ngân hàng qua mã QR). Thiết kế Payment Service: [payment-service.md](../architecture/payment-service.md). Hướng dẫn đăng ký sandbox: [payment-sandbox-registration.md](../guides/payment-sandbox-registration.md).

> **Hiện chưa có tài khoản sandbox MoMo/PayOS ⇒ chưa có tích hợp thanh toán online nào hoạt động.** Hệ thống **không giả lập** giao dịch thật và **không tuyên bố** thanh toán online đã chạy.

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-PAY-01 | Mỗi đơn đúng 1 `payments`; số tiền **bằng** `orders.total_amount`. Thử thanh toán lại ⇒ thêm `payment_transactions`. | DB `uk_payments_order`, `PAYMENT_AMOUNT_MISMATCH` |
| BR-PAY-02 | **Phương thức online (MoMo, PayOS) mặc định TẮT.** DB **không cho bật** (`is_active`) nếu Backend chưa gọi thử cổng thành công bằng credentials thật (`credentials_verified_at`, `environment` SANDBOX/PRODUCTION). Ứng dụng chỉ liệt kê phương thức `is_active`. Không có đường chạy “giả thành công” trong Backend runtime; test double chỉ dùng trong test tự động và không bao giờ có mặt ở bản chạy thật. | DB `chk_payment_methods_online_verified` (có test) + BE |
| BR-PAY-03 | **Online: nhà hàng chỉ thấy/xác nhận đơn sau khi `payments.status = PAID`**; COD xác nhận được ngay. | DB `ORDER_REQUIRES_PAYMENT` + BE |
| BR-PAY-04 | Thanh toán online có hạn `payment.online_expiry_minutes` (15; mỗi giao dịch có `expires_at`). Quá hạn ⇒ `payments=EXPIRED` và đơn `EXPIRED` (lý do “Quá hạn thanh toán”) ⚠. | BE (job) |
| BR-PAY-05 | **COD:** payment `PAID` khi shipper xác nhận giao thành công (ghi `collected_by`). **Giao thất bại thì chưa thu tiền ⇒ payment `CANCELLED` khi đơn kết thúc, không cần hoàn tiền.** Đối soát nộp tiền mặt của shipper chưa thiết kế ⚠. | BE |
| BR-PAY-06 | Backend là nơi **duy nhất** gọi cổng. Credentials (`MOMO_*`, `PAYOS_*`) chỉ ở biến môi trường server, **không bao giờ** ở Android hay DB. Backend từ chối khởi động nếu bật cổng mà thiếu credentials. | BE |
| BR-PAY-07 | Mỗi lần gọi cổng sinh `request_reference` duy nhất (idempotency). PayOS có thể yêu cầu mã đơn **dạng số** ⇒ sinh mã số duy nhất toàn cục ⚠ chưa xác minh. Mã giao dịch của cổng duy nhất theo (nhà cung cấp, mã, loại). | DB `uk_payment_tx_request`, `uk_payment_tx_provider_tx` |
| BR-PAY-08 | Mọi callback/webhook phải **kiểm tra chữ ký** trước khi xử lý (thuật toán theo từng cổng). Sai chữ ký ⇒ ghi `REJECTED_BAD_SIGNATURE`, không đổi trạng thái. | BE |
| BR-PAY-09 | Callback **idempotent**: sự kiện hợp lệ trùng `event_id` chỉ xử lý 1 lần; sự kiện giả mạo không “chiếm chỗ” sự kiện thật. | DB `uk_webhook_provider_event` |
| BR-PAY-10 | Callback phải đối chiếu số tiền và `request_reference` với DB; lệch ⇒ không đánh dấu PAID, cảnh báo. | BE |
| BR-PAY-11 | **Thanh toán đến muộn** (cổng báo thành công sau khi payment/đơn đã `EXPIRED`/`CANCELLED`): ghi nhận `PAID` rồi **tự tạo yêu cầu hoàn tiền** (`LATE_PAYMENT`). | DB (ma trận `EXPIRED/CANCELLED → PAID` chỉ SYSTEM) + BE |
| BR-PAY-12 | Mọi chuyển trạng thái thanh toán theo [ma trận](payment-status-matrix.md) và ghi `payment_status_history` (chỉ ghi thêm). | DB `PAYMENT_INVALID_STATUS_TRANSITION`, `APPEND_ONLY_TABLE` |
| BR-PAY-13 | `PAID`/`REFUNDED`/`PARTIALLY_REFUNDED` bắt buộc có `paid_at`; `REFUNDED` ⇔ hoàn đủ; `PARTIALLY_REFUNDED` ⇔ 0 < hoàn < tổng. | DB `chk_payments_paid_at`, `chk_payments_refund_status` |
| BR-PAY-14 | Không xóa cứng `payments`/`payment_transactions`. | DB `PAYMENT_HARD_DELETE_FORBIDDEN` |
| BR-PAY-15 | Không lưu số thẻ, CVV, mật khẩu ngân hàng. `raw_response`/`payload` phải loại dữ liệu nhạy cảm. Dữ liệu QR/link thanh toán (`qr_payload`, `payment_url`, `deeplink`) không chứa bí mật. | BE |
| BR-PAY-16 | Job đối soát: truy vấn cổng cho giao dịch `PROCESSING` quá lâu để chốt trạng thái (cần credentials; làm khi tích hợp). | BE ⚠ |

### 6B. Hoàn tiền

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-RFD-01 | Chỉ thanh toán **online đã thu** có hoàn tiền. **COD chưa thu tiền thì không cần hoàn tiền.** | DB `REFUND_NOT_ALLOWED_FOR_PAYMENT` |
| BR-RFD-02 | **Nguồn yêu cầu:** (a) hệ thống tự tạo khi đơn `EXPIRED`/`CANCELLED` mà đã thanh toán online, hoặc thanh toán đến muộn; (b) Admin (`REFUND_REQUEST`: ADMIN_OPERATIONS, ADMIN_FINANCE, SUPER_ADMIN) cho đơn hủy sau khi chuẩn bị, giao thất bại bị kết thúc, khiếu nại khách. | BE + RBAC |
| BR-RFD-03 | **Hạn mức:** tổng yêu cầu hoàn còn hiệu lực ≤ số đã thu; cho phép hoàn nhiều lần (một phần). Yêu cầu bị từ chối/hủy giải phóng hạn mức. Khi nhiều yêu cầu đồng thời chỉ yêu cầu hợp lệ được tạo. | DB `REFUND_EXCEEDS_PAYMENT` + `refund_reserved_amount` (test C11) |
| BR-RFD-04 | **Duyệt:** yêu cầu do hệ thống tạo được **tự duyệt** khi `refund.auto_approve_system = true` ⚠; yêu cầu khác cần `REFUND_APPROVE` (ADMIN_FINANCE/SUPER_ADMIN). Từ chối bắt buộc có ghi chú. | DB `chk_payment_refunds_rejected` + BE |
| BR-RFD-05 | **Xử lý:** theo `payment_methods.refund_mode`: `GATEWAY_API` (gọi API hoàn tiền của cổng) hoặc `MANUAL_TRANSFER` (kế toán chuyển khoản và ghi **mã giao dịch** `manual_reference`, bắt buộc để hoàn tất). Mặc định **thủ công** cho tới khi xác minh cổng hỗ trợ hoàn tiền bằng API ⚠. | DB `chk_payment_refunds_completed` |
| BR-RFD-06 | **Theo dõi trạng thái:** `REQUESTED → APPROVED → PROCESSING → COMPLETED` (hoặc `REJECTED`, `FAILED` thử lại được, `CANCELLED`) theo [ma trận](refund-status-matrix.md); mỗi bước ghi `payment_refund_history`; khách nhận thông báo (in-app + sự kiện `REFUND_UPDATED`). | DB `REFUND_INVALID_STATUS_TRANSITION` |
| BR-RFD-07 | Khi `COMPLETED`, **cùng transaction** cập nhật `payments.refunded_amount` và trạng thái (`PARTIALLY_REFUNDED`/`REFUNDED`). Thất bại phải có lý do. | DB (CHECK) + BE; bất biến có test |
| BR-RFD-08 | Số tiền hoàn bất biến; mã yêu cầu duy nhất (idempotency khi gọi cổng hoặc job tạo lặp). | DB `REFUND_AMOUNT_IMMUTABLE`, `uk_payment_refunds_request` |
| BR-RFD-09 | Duyệt/xử lý hoàn tiền là thao tác nhạy cảm: yêu cầu xác thực lại bằng OTP email (`SENSITIVE_ACTION`) và ghi `activity_logs`. ⚠ giả định. | BE |

## 7. Khuyến mãi

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-CPN-01 | Mã chỉ hợp lệ khi `status=ACTIVE`, trong `[starts_at, ends_at]`, `subtotal ≥ min_order_amount`, đúng nhà hàng (nếu mã giới hạn nhà hàng). | BE |
| BR-CPN-02 | Mỗi đơn dùng tối đa 1 mã (v1). | DB `uk_coupon_usages_order` |
| BR-CPN-03 | Giới hạn lượt: tổng (`usage_limit_total`) và mỗi người (`usage_limit_per_user`). Tăng `used_count` **nguyên tử**: `UPDATE … SET used_count = used_count + 1 WHERE id=? AND (usage_limit_total IS NULL OR used_count < usage_limit_total)`; 0 dòng bị ảnh hưởng ⇒ hết lượt. | DB `chk_coupons_usage` + BE |
| BR-CPN-04 | Đơn bị hủy ⇒ `coupon_usages` → `RELEASED`, giảm `used_count`. | BE |
| BR-CPN-05 | Giá trị hợp lệ: PERCENT ∈ (0,100]; thời gian kết thúc > bắt đầu; mã duy nhất không phân biệt hoa-thường. Chỉ Admin tạo/sửa. | DB `chk_coupons_value`, `chk_coupons_period`, `uk_coupons_code` |
| BR-CPN-06 | Chi phí giảm giá do **nền tảng** chịu (xem BR-PRC-07). ⚠ | BE |

## 8. Đánh giá

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-REV-01 | Chỉ khách **của đơn đó** được đánh giá, chỉ khi đơn `DELIVERED`, tối đa 1 đánh giá/đơn, trong `review.window_days` (7) ngày. | DB `REVIEW_ORDER_NOT_DELIVERED`, `REVIEW_ORDER_MISMATCH`, `uk_reviews_order` + BE (hạn 7 ngày) |
| BR-REV-02 | Điểm nhà hàng (1–5) bắt buộc; điểm shipper (1–5) tùy chọn và phải đúng shipper đã giao đơn; điểm từng món tùy chọn và món phải thuộc đơn đó. | DB `chk_reviews_*`, `REVIEW_SHIPPER_MISMATCH`, `REVIEW_ITEM_ORDER_MISMATCH` |
| BR-REV-03 | Nhà hàng được phản hồi 1 lần (`restaurant_reply`). Admin có thể ẩn đánh giá vi phạm (`HIDDEN`); đánh giá ẩn không tính vào điểm trung bình. | BE + DB views `v_*_ratings` |
| BR-REV-04 | Điểm trung bình tính từ dữ liệu gốc qua view (không lưu cột trung bình ⇒ không bao giờ lệch). | DB views |

## 8A. Thông báo và ràng buộc **CẤM FIREBASE**

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-NTF-01 | **CẤM TUYỆT ĐỐI mọi dịch vụ và SDK Firebase**, dưới bất kỳ hình thức nào: Realtime Database, Firestore, Cloud Messaging (FCM), Authentication, Storage, Analytics, Crashlytics và mọi thành phần Firebase khác. Không dùng WebSocket, Socket.IO. Realtime bắt buộc là **TCP Socket thuần** (Backend `dart:io` `ServerSocket`/`Socket`; app Flutter `dart:io` `Socket`); REST dùng `retrofit` (Dart); lưu ảnh dùng Cloudinary/Object Storage độc lập Firebase. Ràng buộc kiến trúc bắt buộc, **không được thay đổi**. | Kiến trúc + script `check_no_firebase.py` (chạy trong `verify_all.sh`) |
| BR-NTF-02 | **Khi ứng dụng đang mở:** nhận sự kiện qua TCP Socket; thông báo trên máy do app tự tạo từ sự kiện (thông báo cục bộ). | TCP + Android |
| BR-NTF-03 | **Khi ứng dụng chạy nền hoặc đã đóng: KHÔNG mặc định nhận được thông báo tức thời.** Giao diện và tài liệu không hứa điều này. Khi người dùng mở lại ứng dụng, **luôn đồng bộ qua REST** (đơn, thông báo chưa đọc). | Android + BE |
| BR-NTF-04 | **`NotificationService` độc lập:** một điểm vào duy nhất cho mọi thông báo; mỗi thông báo ghi vào `notifications` (hộp thư, nguồn chính qua REST) rồi chuyển qua các **kênh** cắm được (`IN_APP`, `TCP`, `EMAIL`). Có thể bổ sung kênh Push **không phụ thuộc Firebase** sau này (nhà cung cấp chưa chọn, chưa hiện thực) mà không đổi nghiệp vụ. | BE ([service-abstractions.md](../architecture/service-abstractions.md)) |
| BR-NTF-05 | Ứng dụng **Nhà hàng** và **Shipper** có chế độ “đang trực”: giữ kết nối TCP bằng foreground service có thông báo thường trực để nhận đơn/lời mời khi chuyển nền. Chính sách foreground service của Android cần xác minh (R-09). Tắt chế độ trực ⇒ nhà hàng tự tắt “đang nhận đơn”/shipper tắt “sẵn sàng”. | Android ⚠ |
| BR-NTF-06 | Sự kiện hết hạn/hủy gửi cho **cả khách hàng và nhà hàng**; phân công gửi cho **shipper**; giao thất bại/đòi trả món gửi cho **nhà hàng và Admin**; hoàn tiền gửi cho **khách** (và Admin tài chính khi cần xử lý). | BE |

Bảng sự kiện → người nhận → kênh:

| Sự kiện | Người nhận | Kênh |
|---|---|---|
| `ORDER_CREATED` (COD, hoặc online sau khi PAID) | Nhà hàng | TCP + in-app |
| `ORDER_EXPIRED` | Khách, nhà hàng | TCP + in-app |
| `ORDER_CONFIRMED` / `ORDER_PREPARING` / `ORDER_READY` / `ORDER_CANCELLED` | Khách (và nhà hàng khi do Admin hủy) | TCP + in-app |
| `DELIVERY_WAITING_ASSIGNMENT` | Admin vận hành | TCP + in-app |
| `DELIVERY_ASSIGNED` | Shipper được chọn | TCP + in-app |
| `DELIVERY_UNASSIGNED` (từ chối/quá hạn) | Admin vận hành | TCP + in-app |
| `PICKED_UP` / `ON_THE_WAY` / `ORDER_DELIVERED` | Khách | TCP + in-app |
| `DELIVERY_FAILED` / `DELIVERY_RETURNED` | Nhà hàng, Admin vận hành (khách khi Admin đã quyết định) | TCP + in-app |
| `PAYMENT_UPDATED` | Khách | TCP + in-app |
| `REFUND_UPDATED` | Khách; Admin tài chính khi cần duyệt/xử lý | TCP + in-app |
| OTP | Người dùng | EMAIL |

## 9A. File & ảnh (Cloudinary)

Nhà cung cấp đã chọn: **Cloudinary** (cấu trúc dữ liệu vẫn tổng quát, `provider` có thể thêm Object Storage sau). Hướng dẫn: [cloudinary-setup.md](../guides/cloudinary-setup.md).

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-FILE-01 | Ảnh món ăn, ảnh nhà hàng (logo, bìa), ảnh đại diện, ảnh danh mục và **hồ sơ pháp lý** lưu ở **Cloudinary**. **MySQL chỉ lưu URL và metadata** (`media_assets`), **không lưu nội dung file**. | DB (test: không có cột BLOB/BINARY nào) |
| BR-FILE-02 | **Android tải ảnh trực tiếp lên Cloudinary bằng chữ ký do Backend cấp**; Backend không nhận byte ảnh. Chữ ký có thời hạn `media.upload_signature_ttl_seconds` (300 giây) và ràng buộc thư mục/khóa do server sinh. **API Secret không bao giờ ở Android.** | BE |
| BR-FILE-03 | Sau khi tải lên Backend **xác minh kết quả** với Cloudinary (tồn tại, dung lượng, MIME, kích thước ảnh, **loại tài nguyên đúng với mục đích**), **kiểm quyền sở hữu** (người xin chữ ký = người gắn file; `owner_user_id`; thực thể thuộc về người đó), rồi mới `READY` và lưu URL + metadata. File Cloudinary chưa xác minh **không thể** ở trạng thái `READY`. | DB `chk_media_assets_verified` + BE |
| BR-FILE-04 | Truy cập tách theo `visibility`: **PUBLIC** (ảnh công khai qua CDN, có `url`, kiểu phân phối `upload`) và **PRIVATE** (hồ sơ pháp lý; **không có URL công khai**, kiểu phân phối `authenticated`/`private`, chỉ xem bằng URL ký ngắn hạn `media.private_url_ttl_seconds` sau khi kiểm quyền: chủ hồ sơ hoặc Admin có quyền). | DB `chk_media_assets_cloudinary_private/_public` + BE |
| BR-FILE-05 | **Hồ sơ nhà hàng/shipper phải là file PRIVATE**; không gắn được file PUBLIC làm hồ sơ và không “công khai hóa” file đang là hồ sơ. | DB `DOCUMENT_ASSET_MUST_BE_PRIVATE` |
| BR-FILE-06 | Khóa lưu trữ (`storage_key`, Cloudinary `public_id`) **do server sinh ngẫu nhiên** theo mẫu có mục đích và chủ sở hữu, không dùng tên file của client; duy nhất theo (provider, key). | DB `uk_media_assets_provider_key` + BE |
| BR-FILE-07 | Giới hạn do Backend kiểm tra trước khi cấp chữ ký và **xác minh lại sau tải**: ảnh ≤ 5 MiB (jpeg/png/webp), hồ sơ ≤ 10 MiB (pdf/jpeg/png); cấu hình `media.*`. Không chấp nhận file thực thi/SVG chứa script. | BE |
| BR-FILE-08 | Vòng đời: `PENDING` (đã cấp chữ ký, có `upload_expires_at`) → `READY` (đã xác minh) → `DELETED`. Job xóa file trên Cloudinary cho `PENDING` quá hạn và `DELETED`. Provider `EXTERNAL` (demo/di trú) không bao giờ bị hệ thống xóa. | BE (job) + DB (`idx_media_assets_cleanup`) |
| BR-FILE-09 | Không xóa cứng `media_assets` đang là hồ sơ (FK `RESTRICT`); xóa asset ảnh thì thực thể chỉ mất liên kết (`SET NULL`). | DB |
| BR-FILE-10 | **Giữ nguyên các cột `*_url` hiện có.** Giai đoạn chuyển tiếp: Backend ghi **cả `*_asset_id` lẫn `*_url`** (URL công khai là bản sao tiện hiển thị) trong **cùng một transaction**. **Chưa xóa cột nào** khi chưa có kế hoạch migration rõ ràng; kế hoạch gỡ cột `*_url` (4 giai đoạn, cần chủ dự án duyệt) ở [database-design.md §14](../database/database-design.md#14-kế-hoạch-gỡ-các-cột-_url-chưa-thực-hiện). | DB + BE |
| BR-FILE-11 | Tên loại tài nguyên/phân phối của Cloudinary (`image|raw|video`, `upload|authenticated|private`) theo hiểu biết hiện tại: **đối chiếu tài liệu chính thức** khi tích hợp. | Tích hợp ⚠ |

## 9. Quản trị, kiểm toán, dữ liệu

| ID | Quy tắc | Thực thi |
|---|---|---|
| BR-ADM-01 | Nhóm `/api/v1/admin/*` chỉ dành cho tài khoản có vai trò Admin (SUPER_ADMIN, ADMIN_OPERATIONS, ADMIN_FINANCE) với phiên `app=ADMIN`; mỗi endpoint kiểm **quyền cụ thể** theo [ma trận RBAC](admin-rbac-matrix.md). Ví dụ: phân công shipper cần `DELIVERY_ASSIGN` (OPERATIONS, SUPER); duyệt hoàn tiền cần `REFUND_APPROVE` (FINANCE, SUPER); đổi cấu hình phí chỉ SUPER. | BE + DB (`role_permissions`) |
| BR-ADM-02 | Mọi hành động quản trị (khóa/mở khóa, duyệt, đổi role, hủy đơn, ẩn đánh giá, đổi cấu hình, hoàn tiền) ghi `activity_logs` (ai, làm gì, trên đối tượng nào, IP, trước/sau). Không ghi mật khẩu/token/secret. | BE |
| BR-ADM-03 | Nhật ký hoạt động và lịch sử trạng thái **không được sửa** (xóa chỉ qua job lưu trữ có kiểm soát). | DB `APPEND_ONLY_TABLE` |
| BR-DAT-01 | Mọi thời điểm lưu **UTC**; chuyển múi giờ Việt Nam ở lớp hiển thị/báo cáo. Server MySQL phải chạy `time_zone='+00:00'` (đã cấu hình trong Docker Compose; test kiểm tra). | DB cấu hình + test |
| BR-DAT-02 | Tiền dùng `DECIMAL(12,2)`, đơn vị VND; không dùng số thực dấu phẩy động. | DB |
| BR-DAT-03 | Dữ liệu liên quan giao dịch (user, nhà hàng, món, đơn, thanh toán, đánh giá) dùng khóa ngoại `RESTRICT`, chỉ xóa mềm. | DB |
| BR-RT-01 | Sự kiện realtime chỉ được tạo **trong cùng transaction** với thay đổi trạng thái (bảng outbox `realtime_events`) và chỉ phát qua TCP **sau khi commit**. TCP không phải nguồn dữ liệu chính. | DB (outbox) + BE |

## 10. Phân quyền theo vai trò (tóm tắt)

| Chức năng | Customer | Restaurant | Shipper | SUPER_ADMIN | ADMIN_OPERATIONS | ADMIN_FINANCE |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Xem nhà hàng/món công khai | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Hồ sơ, địa chỉ, giỏ, yêu thích **của mình** | ✓ | | | | | |
| Đặt đơn (cần email đã xác minh), hủy khi chờ xác nhận, đánh giá | ✓ | | | | | |
| Menu, giá, còn/hết món; bật/tắt “đang nhận đơn” | | ✓ (của mình) | | ✓ | ✓ | |
| Xác nhận/từ chối/chuẩn bị/sẵn sàng; hủy **trước khi chuẩn bị** | | ✓ (đơn của mình) | | ✓ | ✓ | |
| Hủy đơn **sau khi chuẩn bị**, xử lý đơn giao thất bại (giao lại/kết thúc) | | | | ✓ | ✓ | |
| Phân công / phân công lại shipper, đóng chuyến thay | | | | ✓ | ✓ | |
| Xác nhận/từ chối lời phân công, lấy món, giao, báo giao thất bại (**chỉ đơn được phân công**) | | | ✓ | | | |
| Xác nhận **đã nhận lại món** sau giao thất bại | | ✓ (đơn của mình) | | ✓ | ✓ | |
| Duyệt nhà hàng/shipper, khóa tài khoản khách | | | | ✓ | ✓ | |
| Xem thanh toán, yêu cầu hoàn tiền | | | | ✓ | (yêu cầu) | ✓ |
| **Duyệt/xử lý hoàn tiền**, báo cáo tài chính | | | | ✓ | | ✓ |
| Xem cấu hình phí | | | | ✓ | | ✓ |
| **Đổi cấu hình phí/hoa hồng**, tham số hệ thống, bật/tắt phương thức thanh toán | | | | ✓ | | |
| Gán vai trò Admin, tạo/khóa tài khoản Admin, xem nhật ký hoạt động | | | | ✓ | | |
| Khuyến mãi, danh mục hệ thống, kiểm duyệt đánh giá | | | | ✓ | ✓ | |

Quyền chi tiết (27 quyền) và vai trò nào có quyền nào: [admin-rbac-matrix.md](admin-rbac-matrix.md) (sinh tự động từ DB).

## 11. Giả định còn lại

Mọi câu hỏi mở đã được trả lời. Các **giả định còn lại** (đánh dấu ⚠ ở trên) và nhật ký quyết định: [decision-log.md](decision-log.md). Trạng thái từng câu hỏi gốc: [system-overview.md §14](../architecture/system-overview.md#14-câu-hỏi-mở-cần-chủ-dự-án-quyết-định).
