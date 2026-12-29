# Yêu cầu chức năng – Fealen Delivery (v1)

Phiên bản: 1.2 (Phase 1 + quyết định của chủ dự án ngày 11/12 và 14/12/2026, xem [decision-log.md](decision-log.md)). Nguồn: đặc tả của chủ dự án (Phần 2) + các bổ sung cần thiết để hệ thống chạy được.

**Cách đọc**

- **Ưu tiên:** `P0` = bắt buộc cho bản chạy được end-to-end · `P1` = cần có, làm sau khi P0 ổn · `P2` = mở rộng.
- **Phase:** giai đoạn triển khai theo kế hoạch (2 Backend · 3 Core Android · 4 Bốn app · 5 Đơn hàng & Realtime · 6 Thanh toán).
- **Dữ liệu chính:** bảng MySQL liên quan (xem [data-dictionary](../database/data-dictionary.md)).
- Quy tắc chi tiết của từng chức năng nằm ở [business-rules.md](business-rules.md); mã `BR-…` được tham chiếu ở cột cuối.
- 🆕 = chức năng **không có trong đặc tả gốc** nhưng cần thiết (được thêm để hệ thống vận hành được); chủ dự án có thể loại bỏ.

## 1. Dùng chung (mọi ứng dụng)

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-COM-01 | Đăng nhập bằng số điện thoại + mật khẩu; trả access token + refresh token | P0 | 2–3 | `users`, `refresh_tokens` | BR-AUTH-01..07 |
| FR-COM-02 | Tự động làm mới access token (refresh rotation); hết phiên ⇒ về màn đăng nhập | P0 | 3 | `refresh_tokens` | BR-AUTH-04,05 |
| FR-COM-03 | Đăng xuất (thu hồi refresh token của thiết bị) | P0 | 2–3 | `refresh_tokens` | BR-AUTH-05 |
| FR-COM-04 | **Quên mật khẩu bằng OTP qua Email**: yêu cầu mã (gửi lại có giới hạn và thời gian chờ), nhập OTP + mật khẩu mới; OTP có hạn, giới hạn số lần thử | P0 | 2–4 | `verification_tokens`, `system_settings` | BR-AUTH-08, BR-OTP-01..11 |
| FR-COM-05 | Xem & cập nhật thông tin cá nhân, đổi mật khẩu, ảnh đại diện | P0 | 4 | `users` | BR-AUTH-03 |
| FR-COM-06 | 🆕 Danh sách thông báo trong ứng dụng, đánh dấu đã đọc. Thông báo đi qua `NotificationService` độc lập; **không có push khi app chạy nền/đóng** và **cấm Firebase** | P1 | 5 | `notifications` | BR-NTF-01..06 |
| FR-COM-07 | Khi app **đang hoạt động**: nhận cập nhật trạng thái đơn realtime qua TCP Socket; tự reconnect và đồng bộ lại qua REST; mở lại app luôn đồng bộ lại | P0 | 5 | `realtime_events`, `order_status_history` | BR-RT-01, BR-NTF-02,03 |
| FR-COM-08 | Toàn bộ giao diện tiếng Việt; hiển thị thời gian theo giờ Việt Nam | P0 | 3–4 | – | BR-DAT-01 |
| FR-COM-09 | Cấu hình địa chỉ API/TCP theo môi trường (không hardcode) | P0 | 3 | – | – |
| FR-COM-10 | **Xác minh email bằng OTP** (bắt buộc trước khi đặt hàng); đổi email và thao tác nhạy cảm cũng dùng OTP email | P0 | 2–4 | `verification_tokens`, `users.email_verified_at` | BR-AUTH-14, BR-OTP-11 |
| FR-COM-11 | Chọn ảnh đại diện, tải lên Cloudinary/Object Storage bằng quyền tải lên do Backend cấp | P1 | 4 | `media_assets`, `users.avatar_asset_id` | BR-FILE-01..09 |
| FR-COM-12 | Đăng nhập theo ứng dụng: mỗi app có phiên riêng (claim `app`), app không đủ role bị từ chối | P0 | 2–3 | `refresh_tokens.client_app`, `user_roles` | BR-AUTH-12 |

## 2. Customer App

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-CUS-01 | Đăng ký tài khoản khách hàng (**email bắt buộc**) | P0 | 2–4 | `users`, `user_roles` | BR-AUTH-01,02,14 |
| FR-CUS-02 | Quản lý địa chỉ giao hàng (thêm/sửa/xóa, đặt mặc định) | P0 | 4 | `user_addresses` | BR-ADR-01,02 |
| FR-CUS-03 | Xem danh sách nhà hàng (phân trang, lọc theo danh mục, sắp xếp theo đánh giá/khoảng cách); **chỉ hiển thị là “đặt được” với nhà hàng đang mở cửa và đang nhận đơn** | P0 | 4 | `restaurants`, `v_restaurant_ratings` | BR-RST-01,04,05 |
| FR-CUS-04 | Xem danh mục món ăn | P0 | 4 | `categories` | BR-MENU-03 |
| FR-CUS-05 | Tìm kiếm món ăn theo tên (không phân biệt dấu) | P0 | 4 | `foods` | BR-MENU-07 |
| FR-CUS-06 | Xem chi tiết món ăn (ảnh, giá, mô tả, đánh giá) | P0 | 4 | `foods`, `food_images`, `media_assets`, `v_food_ratings` | BR-MENU-05, BR-FILE-02 |
| FR-CUS-07 | Thêm / xóa món yêu thích; xem danh sách yêu thích | P1 | 4 | `favorites` | BR-FAV-01 |
| FR-CUS-08 | Thêm món vào giỏ; cập nhật số lượng; xóa món khỏi giỏ; xem giỏ (giá tính lại từ server) | P0 | 5 | `carts`, `cart_items` | BR-CART-01..04 |
| FR-CUS-09 | Đặt hàng: chọn địa chỉ, phương thức thanh toán (chỉ hiện phương thức đang bật), nhập mã giảm giá; xem phí ship & tổng tiền **do server tính** (Android không chứa số tiền/công thức). Cần email đã xác minh | P0 | 5 | `orders`, `order_items`, `payments`, `coupons`, `fee_configs` | BR-ORD-01..09, BR-PRC-* |
| FR-CUS-10 | Thanh toán COD | P0 | 5 | `payments` | BR-PAY-04 |
| FR-CUS-11 | Thanh toán **MoMo** — **chỉ làm khi có tài khoản sandbox/credentials**; chưa có thì phương thức tắt | P0 | 6 | `payments`, `payment_transactions`, `payment_methods` | BR-PAY-02..16 ⚠ chờ credentials |
| FR-CUS-12 | Thanh toán ngân hàng qua **mã QR PayOS** — **chỉ làm khi có tài khoản sandbox/credentials** | P0 | 6 | như trên (`qr_payload`) | BR-PAY-02..16 ⚠ chờ credentials |
| FR-CUS-13 | Xem lịch sử đơn hàng (phân trang, lọc theo trạng thái) và chi tiết đơn | P0 | 5 | `orders`, `order_items` | – |
| FR-CUS-14 | Theo dõi trạng thái đơn realtime (timeline từ lịch sử trạng thái) | P0 | 5 | `order_status_history`, TCP | BR-STA-06 |
| FR-CUS-15 | Hủy đơn khi còn “Chờ nhà hàng xác nhận”; **xem đơn hết hạn** (nhà hàng không xác nhận trong 5 phút) và **theo dõi trạng thái hoàn tiền** nếu đã thanh toán online | P0 | 5 | `orders`, `payment_refunds` | BR-STA-02,07,09,10, BR-RFD-06 |
| FR-CUS-16 | Đánh giá đơn hàng (nhà hàng, shipper) và từng món | P1 | 5 | `reviews`, `review_items` | BR-REV-* |
| FR-CUS-17 | 🆕 Thanh toán lại khi giao dịch online thất bại/chưa hoàn tất trong hạn | P1 | 6 | `payment_transactions` | BR-PAY-01,03 |
| FR-CUS-18 | 🆕 Theo dõi **yêu cầu hoàn tiền** (trạng thái, số tiền, lý do) | P1 | 6 | `payment_refunds`, `payment_refund_history` | BR-RFD-06 |

## 3. Restaurant App

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-RST-01 | 🆕 Đăng ký nhà hàng (thông tin + hồ sơ pháp lý tải lên kho **riêng tư**) và chờ Admin duyệt | P0 | 2–4 | `restaurants`, `restaurant_members`, `restaurant_documents`, `media_assets` | BR-RST-01,02, BR-FILE-03 |
| FR-RST-02 | Xem & cập nhật thông tin nhà hàng (tên, địa chỉ, giờ mở cửa, ảnh); **bật/tắt “đang nhận đơn”** (và chế độ “trực”) | P0 | 4 | `restaurants.is_accepting_orders` | BR-RST-03..05, BR-NTF-05 |
| FR-RST-03 | Quản lý danh mục riêng của nhà hàng (thêm/sửa/ẩn) | P1 | 4 | `categories` | BR-MENU-02,03,06 |
| FR-RST-04 | Thêm / sửa món ăn (tên, mô tả, ảnh tải lên Cloudinary/Object Storage, danh mục) | P0 | 4 | `foods`, `food_images`, `media_assets` | BR-MENU-01,02, BR-FILE-* |
| FR-RST-05 | Cập nhật giá món | P0 | 4 | `foods` | BR-MENU-04 |
| FR-RST-06 | Bật/tắt “còn món / hết món” nhanh | P0 | 4 | `foods` | BR-MENU-05 |
| FR-RST-07 | Xóa (mềm) hoặc ẩn món ăn | P0 | 4 | `foods` | BR-MENU-05 |
| FR-RST-08 | Nhận đơn mới realtime (âm báo) **khi app đang chạy / đang ở chế độ “trực”** | P0 | 5 | TCP, `orders` | BR-PAY-02, BR-RT-01, BR-NTF-04 |
| FR-RST-09 | Xác nhận đơn **trong 5 phút** (cấu hình được); quá hạn đơn tự `EXPIRED` | P0 | 5 | `orders`, `deliveries` | BR-STA-01,03,09, BR-DLV-01 |
| FR-RST-10 | Từ chối / hủy đơn **trước khi bắt đầu chuẩn bị**, bắt buộc lý do (sau khi chuẩn bị cần Admin) | P0 | 5 | `orders` | BR-STA-03,07,10 |
| FR-RST-11 | Cập nhật “đang chuẩn bị” | P0 | 5 | `orders` | BR-STA-01 |
| FR-RST-12 | Xác nhận “món đã sẵn sàng” (kích hoạt shipper lấy món) | P0 | 5 | `orders` | BR-STA-01 |
| FR-RST-13 | Xem lịch sử đơn hàng (lọc theo ngày/trạng thái) | P0 | 5 | `orders` | – |
| FR-RST-14 | Xem doanh thu theo ngày/tháng | P1 | 5 | `v_restaurant_daily_revenue` | BR-PRC-06 |
| FR-RST-15 | Xem đánh giá; phản hồi đánh giá | P1 | 5 | `reviews` | BR-REV-03 |
| FR-RST-16 | 🆕 Quản lý nhân viên của nhà hàng (thêm/khóa thành viên) | P2 | 4 | `restaurant_members` | BR-RST-03 |
| FR-RST-17 | 🆕 **Xác nhận đã nhận lại món** khi shipper giao thất bại và trả món về (đóng chuyến giao) | P0 | 5 | `deliveries` (`RETURNED`) | BR-DLV-07,08 |

## 4. Shipper App

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-SHP-01 | 🆕 Đăng ký shipper (thông tin + hồ sơ tải lên kho **riêng tư**) và chờ Admin duyệt | P0 | 2–4 | `shipper_profiles`, `shipper_documents`, `media_assets` | BR-SHP-01, BR-FILE-03 |
| FR-SHP-02 | Quản lý hồ sơ shipper (phương tiện, biển số) và thông tin cá nhân | P0 | 4 | `shipper_profiles`, `users` | – |
| FR-SHP-03 | Bật/tắt trạng thái hoạt động (sẵn sàng nhận đơn) | P0 | 4 | `shipper_profiles` | BR-SHP-01 |
| FR-SHP-04 | Nhận **thông báo được Admin phân công** (khi app mở / chế độ “trực”). **Mỗi lúc chỉ 1 đơn hoạt động**; chỉ nhận đơn tiếp theo sau khi chuyến đóng | P0 | 5 | `delivery_assignment_attempts`, `deliveries.slot_no`, TCP | BR-DLV-02,04, BR-NTF-05 |
| FR-SHP-05 | **Xác nhận** hoặc **từ chối** (kèm lý do) lời phân công trong thời hạn; quá hạn Admin phân công lại | P0 | 5 | `delivery_assignment_attempts`, `deliveries` | BR-DLV-02 |
| FR-SHP-06 | Xem thông tin nhà hàng (địa chỉ, SĐT) | P0 | 5 | `restaurants` | – |
| FR-SHP-07 | Xem địa chỉ & SĐT khách của đơn **được phân công** | P0 | 5 | `orders` | BR-STA-04 |
| FR-SHP-08 | Xác nhận đã lấy món | P0 | 5 | `deliveries`, `orders` | BR-STA-04, BR-DLV-05 |
| FR-SHP-09 | Xác nhận đang giao hàng | P0 | 5 | như trên | như trên |
| FR-SHP-10 | Xác nhận giao thành công (COD: xác nhận đã thu tiền) | P0 | 5 | `deliveries`, `orders`, `payments` | BR-STA-05, BR-PAY-04 |
| FR-SHP-11 | Báo **giao thất bại kèm lý do (bắt buộc)** rồi **trả món về nhà hàng**; chỉ khi nhà hàng xác nhận nhận lại, shipper mới nhận đơn mới | P0 | 5 | `deliveries` (`FAILED`→`RETURNED`) | BR-DLV-04,07,08 |
| FR-SHP-12 | Xem lịch sử giao hàng | P0 | 5 | `deliveries` | – |
| FR-SHP-13 | Xem thu nhập theo ngày/tháng | P1 | 5 | `v_shipper_daily_earnings` | BR-PRC-05 |
| FR-SHP-14 | Xem đánh giá của khách | P1 | 5 | `v_shipper_ratings`, `reviews` | BR-REV-04 |

## 5. Admin (ứng dụng Android)

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-ADM-01 | **Ứng dụng Android Admin riêng** (Flutter); đăng nhập theo vai trò **SUPER_ADMIN / ADMIN_OPERATIONS / ADMIN_FINANCE**, mỗi vai trò chỉ thấy chức năng đúng quyền | P0 | 2–4 | `users`, `user_roles`, `role_permissions`, `refresh_tokens` | BR-ADM-01, BR-AUTH-12,13 |
| FR-ADM-02 | Dashboard: số đơn, doanh thu, đơn theo trạng thái, nhà hàng/shipper hoạt động | P1 | 4 | `orders`, views | – |
| FR-ADM-03 | Quản lý tài khoản & khách hàng: tìm kiếm, xem, khóa/mở khóa | P0 | 4 | `users` | BR-AUTH-07, BR-ADM-02 |
| FR-ADM-04 | Phân quyền: gán/thu hồi vai trò Admin (**chỉ SUPER_ADMIN**); xem ma trận quyền; tạo SUPER_ADMIN đầu tiên bằng CLI/seed bảo mật (không đăng ký công khai) | P0 | 2–4 | `user_roles`, `permissions` | BR-AUTH-13a |
| FR-ADM-05 | Quản lý nhà hàng; **duyệt/từ chối** đăng ký nhà hàng và hồ sơ | P0 | 4 | `restaurants`, `restaurant_documents` | BR-RST-01,02 |
| FR-ADM-06 | Quản lý shipper; **duyệt/từ chối** hồ sơ shipper (xem hồ sơ bằng URL ký có thời hạn); đặt giới hạn số chuyến đồng thời của shipper | P0 | 4 | `shipper_profiles`, `shipper_documents`, `media_assets` | BR-SHP-01,02, BR-DLV-04a, BR-FILE-04 |
| FR-ADM-07 | Quản lý danh mục hệ thống | P0 | 4 | `categories` | BR-MENU-03 |
| FR-ADM-08 | Quản lý món ăn (xem/ẩn/xóa mềm món vi phạm) | P1 | 4 | `foods` | BR-MENU-05 |
| FR-ADM-09 | Quản lý đơn hàng: tìm kiếm, xem chi tiết & lịch sử, hủy đơn theo ma trận quyền | P0 | 5 | `orders` | BR-STA-01 |
| FR-ADM-10 | **Phân công thủ công:** xem chuyến `WAITING_FOR_ASSIGNMENT`, chọn shipper (đủ điều kiện), **phân công lại** khi bị từ chối/quá hạn, đóng chuyến thay khi nhà hàng không xác nhận được; **quyết định giao lại hoặc kết thúc đơn** sau giao thất bại | P0 | 5 | `deliveries`, `delivery_assignment_attempts`, `orders` | BR-DLV-02,08,09 |
| FR-ADM-11 | **Thanh toán & hoàn tiền (ADMIN_FINANCE/SUPER_ADMIN):** xem giao dịch; **duyệt/từ chối/xử lý hoàn tiền** (gọi cổng hoặc ghi mã chuyển khoản thủ công), theo dõi trạng thái | P1 | 6 | `payments`, `payment_refunds` | BR-RFD-01..09 |
| FR-ADM-12 | Quản lý đánh giá: xem, ẩn/hiện | P1 | 5 | `reviews` | BR-REV-03 |
| FR-ADM-13 | Quản lý khuyến mãi (tạo/sửa/bật tắt mã) | P1 | 5 | `coupons` | BR-CPN-* |
| FR-ADM-14 | Báo cáo tài chính: doanh thu nhà hàng, **hoa hồng nền tảng**, thu nhập shipper, chi phí giảm giá, theo ngày (giờ VN) | P1 | 5 | `v_restaurant_daily_revenue`, `v_platform_daily_revenue` | BR-PRC-08 |
| FR-ADM-15 | Xem nhật ký hoạt động hệ thống (lọc theo người, hành động, đối tượng) | P1 | 4 | `activity_logs` | BR-ADM-02,03 |
| FR-ADM-16 | 🆕 **Cấu hình phí và hoa hồng có phiên bản** (SUPER_ADMIN tạo/kích hoạt; ADMIN_FINANCE xem); chỉnh tham số hệ thống; bật/tắt phương thức thanh toán (chỉ khi cổng đã xác minh) | P0 | 5 | `fee_configs`, `system_settings`, `payment_methods` | BR-PRC-05,06,11, BR-PAY-02 |

## 6. Hệ thống (Backend, nền tảng)

| ID | Yêu cầu | Ưu tiên | Phase | Dữ liệu chính | Quy tắc |
|---|---|:-:|:-:|---|---|
| FR-SYS-01 | REST API `/api/v1`, JSON, mã HTTP chính xác, lỗi thống nhất, phân trang/lọc/sắp xếp | P0 | 2 | – | – |
| FR-SYS-02 | JWT + RBAC + kiểm tra quyền sở hữu tài nguyên ở mọi endpoint | P0 | 2 | `user_roles` | BR-AUTH-09 |
| FR-SYS-03 | Validate request; chống SQL injection (câu lệnh tham số hóa); rate limit | P0 | 2 | – | – |
| FR-SYS-04 | Logging có cấu trúc (có `request_id`), không ghi dữ liệu nhạy cảm | P0 | 2 | – | BR-PAY-13 |
| FR-SYS-05 | OpenAPI/Swagger | P0 | 2 | – | – |
| FR-SYS-06 | TCP Socket Server riêng: AUTH (JWT), JOIN/LEAVE order, phát sự kiện, heartbeat, timeout, replay sau reconnect | P0 | 5 | `realtime_events` | BR-RT-01 |
| FR-SYS-07 | Công việc nền: đơn quá hạn xác nhận → `EXPIRED`, hết hạn thanh toán online, hết hạn lời mời shipper, phát lại outbox chưa gửi, dọn OTP hết hạn và file `PENDING`/`DELETED` | P0 | 5–6 | `orders`, `payments`, `delivery_assignment_attempts`, `realtime_events`, `verification_tokens`, `media_assets` | BR-STA-09, BR-PAY-03, BR-DLV-02, BR-FILE-06 |
| FR-SYS-08 | Webhook thanh toán: kiểm chữ ký, idempotent, đối chiếu số tiền | P0 | 6 | `payment_webhook_events` | BR-PAY-07..09 |
| FR-SYS-09 | Ghi `activity_logs` cho hành động quản trị | P0 | 2–4 | `activity_logs` | BR-ADM-02 |
| FR-SYS-10 | 🆕 **MediaService (Cloudinary):** cấp chữ ký tải lên có thời hạn, **xác minh kết quả**, kiểm quyền sở hữu + loại tài nguyên, lưu URL + metadata, cấp URL ký cho hồ sơ riêng tư, dọn file; Android tải **trực tiếp** lên Cloudinary | P0 | 4 | `media_assets`, các cột `*_asset_id` | BR-FILE-01..11 |
| FR-SYS-12 | 🆕 **EmailSender**: gửi email (OTP) qua SMTP/API cấu hình bằng biến môi trường; ghi trạng thái gửi; thử lại có giới hạn; không ghi OTP vào log | P0 | 2 | `verification_tokens.send_status` | BR-OTP-10 |
| FR-SYS-13 | 🆕 **PaymentService** (interface `PaymentProvider`: COD, MoMo, PayOS), idempotency, webhook có chữ ký, hết hạn, hoàn tiền. **Không hiện thực tích hợp thật khi chưa có credentials** | P0 | 6 | `payments`, `payment_transactions`, `payment_webhook_events`, `payment_refunds` | BR-PAY-*, BR-RFD-* |
| FR-SYS-14 | 🆕 **NotificationService** độc lập (kênh IN_APP, TCP, EMAIL; mở rộng kênh push không phụ thuộc Firebase) | P1 | 5 | `notifications` | BR-NTF-04,06 |
| FR-SYS-15 | 🆕 **MapService** (Haversine, mở rộng OSRM), **DispatchStrategy** (MANUAL, mở rộng tự động), **FeeCalculator** (theo `formula_code`) | P0 | 5 | `fee_configs`, `system_settings` | BR-MAP-*, BR-DLV-11, BR-PRC-06 |
| FR-SYS-16 | 🆕 Job hết hạn: đơn quá hạn xác nhận → `EXPIRED` + hoàn tiền + thông báo; thanh toán/lời mời quá hạn | P0 | 5–6 | `orders.confirm_deadline_at` | BR-STA-09, BR-PAY-04 |
| FR-SYS-11 | Sao lưu / khôi phục database có hướng dẫn và đã kiểm thử | P0 | 1 | – | – |

## 7. Yêu cầu phi chức năng

| ID | Yêu cầu | Cách kiểm chứng |
|---|---|---|
| NFR-01 | **Toàn vẹn dữ liệu:** các quy tắc nghiệp vụ trọng yếu có chốt chặn ở DB (không chỉ ở Backend). | `database/tests/test_schema.py` (275 kiểm tra) + `test_concurrency.py` (14 kiểm tra đa luồng) – đều đạt |
| NFR-02 | **Nhất quán giao dịch:** thay đổi trạng thái + lịch sử + sự kiện outbox nằm trong 1 transaction; sự kiện TCP chỉ phát sau commit. | Test tích hợp ở Phase 5 |
| NFR-03 | **Bảo mật:** hash mật khẩu, refresh rotation, RBAC theo app, **OTP lưu HMAC + giới hạn thử/gửi lại**, hồ sơ pháp lý ở kho riêng tư, HTTPS, TLS cho TCP, không để secret trong repo/Android. | Phase 2/5/7 (review + test) |
| NFR-04 | **Thời gian:** DB lưu UTC; hiển thị giờ Việt Nam. | Test `UTC` trong bộ test DB |
| NFR-05 | **Hiệu năng (mục tiêu v1):** API đọc phổ biến p95 < 300 ms ở 100 truy vấn/giây trên 1 máy; danh sách có phân trang (mặc định 20, tối đa 100). | Đo ở Phase 7 ⚠ chưa có số liệu thực |
| NFR-06 | **Kết nối realtime:** phát hiện kết nối chết trong ≤ 45 s (heartbeat); tự kết nối lại có backoff; sau reconnect trạng thái đúng trong ≤ 5 s. | Test TCP ở Phase 5/7 |
| NFR-07 | **Khả năng vận hành:** một lệnh dựng DB; migration có checksum; backup/restore đã chạy thử. | Đã kiểm thử ở Phase 1 |
| NFR-08 | **Khả năng mở rộng:** v1 chạy 1 instance Backend; thiết kế outbox cho phép tách TCP server hoặc nhân bản về sau. | Tài liệu kiến trúc |
| NFR-09 | **Khả dụng Android:** **minSdk = 26 (Android 8.0), đã chốt**; giao diện tiếng Việt; hỗ trợ chế độ sáng/tối (P2). | Phase 3–4 |

## 8. Ngoài phạm vi v1

Đơn nhiều nhà hàng · giao ghép nhiều đơn cho 1 shipper (**DB đã sẵn sàng mở rộng**, chỉ cần tăng `max_concurrent_deliveries`; chưa có logic điều phối) · hoa hồng nền tảng · đối soát tiền mặt COD · theo dõi vị trí shipper trên bản đồ (bảng đã có, chưa có API/UI) · đặt hàng hẹn giờ · chat · điểm thưởng · đa ngôn ngữ · push khi ứng dụng chạy nền/đã đóng (**cấm Firebase**, xem BR-NTF-01; có thể thêm kênh push không phụ thuộc Firebase sau này) · quyết toán/chi trả cho nhà hàng, shipper và đối soát tiền mặt COD · tích hợp OSRM và dịch vụ bản đồ trả phí.
