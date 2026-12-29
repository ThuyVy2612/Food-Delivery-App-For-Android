# Hồ sơ sẵn sàng Phase 2 – Backend Foundation

Ngày: 14/12/2026 (cập nhật) · Trạng thái: **chuẩn bị, chưa viết code Backend**. Căn cứ: [decision-log.md](../requirements/decision-log.md), [system-overview.md](system-overview.md).

## 1. Kết luận

| Câu hỏi | Trả lời |
|---|---|
| Về nghiệp vụ, có thể bắt đầu Phase 2 chưa? | **Có.** Mọi câu hỏi mở đã được trả lời (12 câu gốc + N1–N6, xem [system-overview.md §14](system-overview.md#14-câu-hỏi-mở-cần-chủ-dự-án-quyết-định)). Còn các **giả định** ở [decision-log.md §6](../requirements/decision-log.md#6-giả-định-còn-lại-cần-xác-nhận): không giả định nào chặn Phase 2. |
| Điều kiện bắt buộc trước khi viết code | **Một máy có Dart SDK** (môi trường phân tích không có Dart và không truy cập được `pub.dev`) và hoàn thành **spike §4** để chốt package. |
| Điều gì chặn thật sự về sau? | **Phase 6 (thanh toán online) cần tài khoản sandbox MoMo/PayOS (hiện chưa có)** — xem [hướng dẫn đăng ký](../guides/payment-sandbox-registration.md). Phase 2–5 không phụ thuộc. |
| Có nên bắt đầu code ngay không? | Chạy spike trước (1–2 ngày). Nếu R-01 (driver MySQL) thất bại thì kế hoạch Phase 2 phải đổi. |

## 2. Các quyết định tác động tới Phase 2

| Quyết định | Việc cho Phase 2 |
|---|---|
| Email bắt buộc + xác minh trước khi đặt hàng; OTP email | `register` bắt buộc email; luồng OTP (`EMAIL_VERIFY`, `PASSWORD_RESET`, `EMAIL_CHANGE`, `SENSITIVE_ACTION`) với giới hạn thử/gửi lại; `EmailSender` |
| Admin app riêng, RBAC 3 vai trò, 27 quyền | Đăng nhập theo `clientApp` (ADMIN chỉ cho tài khoản có vai trò Admin); middleware kiểm **quyền cụ thể** từ `role_permissions`; **lệnh CLI tạo SUPER_ADMIN đầu tiên** (mật khẩu nhập lúc chạy); không có đăng ký Admin công khai |
| Cấm Firebase | Không thêm package/SDK Firebase; `check_no_firebase.py` chạy trong CI |
| Cấu hình phí, hoa hồng | Chưa làm ở Phase 2 (Phase 5); Phase 2 chỉ cần đọc `system_settings` |
| Thanh toán MoMo/PayOS | Chỉ **định nghĩa interface** `PaymentProvider`; **không viết tích hợp thật** khi chưa có credentials |
| Cloudinary | Phase 4; Phase 2 chỉ đặt interface `StorageProvider` và biến môi trường |

## 3. Phạm vi Phase 2

**Làm:**

- Khởi tạo Dart Frog; cấu hình môi trường (kiểm tra bắt buộc, từ chối cổng thanh toán bật mà thiếu credentials) (`.env`, kiểm tra cấu hình bắt buộc khi khởi động, từ chối giá trị mẫu của secret).
- Lớp truy cập MySQL: kết nối, pool, `TransactionRunner`, **ánh xạ lỗi** (1062 → 409, 3819 → 422, mã `SIGNAL` → lỗi nghiệp vụ theo bảng ở `database-design.md §5`, thử lại 1213/1205).
- Repository Pattern; Authentication: đăng ký, đăng nhập theo `clientApp`, JWT access, refresh rotation + phát hiện tái sử dụng, đăng xuất, **quên/đặt lại mật khẩu bằng OTP email**, (tùy chọn) xác minh email.
- Middleware: request-id, logging có cấu trúc, xác thực JWT, **RBAC theo role và theo `app`**, rate limit, lỗi thống nhất, CORS.
- Validation request; `EmailSender` (SMTP + chế độ console cho dev/test); `activity_logs`.
- OpenAPI; test (unit + integration với MySQL thật); `GET /users/me`, `PATCH /users/me`, đổi mật khẩu.

**Không làm trong Phase 2:** đơn hàng, giỏ hàng, **thanh toán (kể cả MoMo/PayOS)**, TCP Server, upload file lên Cloudinary (Phase 4), ứng dụng Android, bản đồ.

## 4. Spike bắt buộc (chạy trên máy có Dart SDK)

| # | Cần xác minh | Tiêu chí đạt | Nếu không đạt |
|---|---|---|---|
| S1 | **Driver MySQL cho Dart** (R-01) | Kết nối MySQL 8 (xác thực `caching_sha2_password`, thử TLS); câu lệnh tham số hóa; transaction commit/rollback; **đọc `DECIMAL` chính xác (không qua `double`)**, `DATETIME(3)` UTC, JSON, `utf8mb4`; đọc được `MESSAGE_TEXT` của lỗi `SIGNAL 45000`; 50 truy vấn song song qua pool; chạy lại được ≥ 10 ca của `test_schema.py` qua driver | Thử driver khác; hoặc tạo user ứng dụng dùng `mysql_native_password` (đánh đổi bảo mật); hoặc viết lớp kết nối riêng |
| S2 | **Dart Frog + entrypoint tùy biến** (R-02) | Một tiến trình chạy REST và `ServerSocket` thử nghiệm; vị trí `main.dart` đúng quy ước; tắt máy chủ êm | Chạy TCP Server là tiến trình riêng (outbox đã hỗ trợ) |
| S3 | **Băm mật khẩu** | Package Dart **xác thực được hash demo `$2a$12$…`** trong `002_demo.sql`; đo thời gian cost 12; chạy trong isolate riêng để không chặn máy chủ | Đổi cost/thuật toán; sinh lại hash demo |
| S4 | **JWT** | Ký/kiểm HS256 với `exp`, `jti`, `sub`, `roles`, `app`; từ chối token hết hạn/sai chữ ký/`alg=none` | Chọn package khác hoặc tự hiện thực bằng `crypto` |
| S5 | **OTP** | CSPRNG (`Random.secure()`), HMAC-SHA256 (`crypto`), so sánh thời gian hằng định; vector kiểm thử cố định | – |
| S6 | **Gửi email SMTP** | Gửi qua SMTP thử nghiệm (ví dụ máy chủ SMTP giả như MailHog/Mailpit) với STARTTLS; timeout; lỗi ánh xạ sang `send_status=FAILED` | Dùng API HTTP của nhà cung cấp email |
| S7 | **OpenAPI** | Chọn cách: viết tay `openapi.yaml` + kiểm tra hợp lệ, hoặc sinh từ mã; ưu tiên cách không lệch với code | – |

Mỗi spike ghi kết quả vào `docs/architecture/spike-results.md` và **cập nhật R-01/R-02** trước khi bắt đầu viết module.

## 5. Bản nháp API xác thực (sẽ được chốt ở `docs/api/` trong Phase 2)

| Method | Endpoint | Auth | Mô tả |
|---|---|---|---|
| POST | `/api/v1/auth/register` | – | Đăng ký (họ tên, SĐT, **email bắt buộc**, mật khẩu, `clientApp` ∈ CUSTOMER/RESTAURANT/SHIPPER; **không có ADMIN**); tài khoản chưa xác minh email vẫn đăng nhập được nhưng **chưa đặt hàng được** |
| POST | `/api/v1/auth/login` | – | `phone`, `password`, `clientApp` ⇒ access + refresh token; từ chối nếu thiếu role của app |
| POST | `/api/v1/auth/refresh` | refresh token | Rotation; chỉ đổi được cho đúng `client_app` |
| POST | `/api/v1/auth/logout` | JWT | Thu hồi refresh token của thiết bị |
| POST | `/api/v1/auth/forgot-password` | – | `email` ⇒ **luôn** `202` cùng một thông điệp |
| POST | `/api/v1/auth/reset-password` | – | `email`, `otp`, `newPassword` |
| POST | `/api/v1/auth/verify-email/request` | JWT | Gửi OTP xác minh email (**bắt buộc trước khi đặt hàng**) |
| POST | `/api/v1/auth/verify-email/confirm` | JWT | `otp` |
| GET/PATCH | `/api/v1/users/me` | JWT | Xem/sửa hồ sơ |
| POST | `/api/v1/users/me/change-password` | JWT | Đổi mật khẩu (thu hồi phiên khác) |

```mermaid
sequenceDiagram
    autonumber
    participant App as Ứng dụng
    participant API as Backend
    participant DB as MySQL
    participant Mail as Dịch vụ Email

    App->>API: POST forgot-password (email)
    API->>DB: đếm lần gửi gần đây theo user, mục đích, thời gian
    alt quá giới hạn hoặc không có tài khoản
        API-->>App: 202 thông điệp chung
    else hợp lệ
        API->>DB: BEGIN, vô hiệu mã cũ, INSERT mã mới (HMAC, salt, PENDING), COMMIT
        API-->>App: 202 thông điệp chung
        API->>Mail: gửi email chứa OTP (ngoài transaction)
        API->>DB: cập nhật send_status SENT hoặc FAILED
    end
    App->>API: POST reset-password (email, otp, mật khẩu mới)
    API->>DB: tăng attempt_count có điều kiện (chưa hết hạn, chưa dùng, chưa vượt lượt)
    alt 0 dòng bị ảnh hưởng hoặc sai mã
        API-->>App: 400 Mã OTP không hợp lệ hoặc đã hết hạn
    else đúng mã
        API->>DB: BEGIN, consumed_at, đổi password_hash, thu hồi refresh token, ghi activity_logs, COMMIT
        API-->>App: 200
    end
```

Quy tắc chi tiết: [business-rules.md §1A](../requirements/business-rules.md#1a-otp-qua-email-quên-mật-khẩu-xác-minh-email).

## 6. Tiêu chí hoàn thành Phase 2 (Definition of Done)

- [ ] Spike S1–S7 có kết quả bằng văn bản; R-01/R-02 được cập nhật.
- [ ] `dart analyze` sạch; test đơn vị và **test tích hợp với MySQL thật** đạt (kèm kiểm tra: ánh xạ lỗi trigger, giao dịch, đua tranh cơ bản).
- [ ] Luồng Auth chạy được bằng `curl`: đăng ký → đăng nhập → refresh (rotation, phát hiện tái sử dụng) → đăng xuất → quên mật khẩu OTP → đặt lại.
- [ ] Test an ninh: OTP sai quá giới hạn bị khóa; gửi lại vượt giới hạn bị chặn; OTP hết hạn; OTP dùng lại; token app Khách bị từ chối ở endpoint Admin; không có OTP/mật khẩu/token trong log.
- [ ] OpenAPI khớp với endpoint thực tế; `docs/api/` có mô tả từng endpoint (Method, Endpoint, Mô tả, Auth, Role, Request, Response, Lỗi).
- [ ] `check_no_firebase.py` đạt; không có secret trong repo; Backend từ chối khởi động với giá trị secret mẫu khi `APP_ENV=production`.
- [ ] Báo cáo trung thực: cái gì đã chạy và kiểm thử, cái gì chưa.

## 7. Danh sách kiểm tra môi trường trước khi bắt đầu

- [ ] Dart SDK (phiên bản ổn định mới nhất; ghim phiên bản sau spike) và Dart Frog CLI
- [ ] MySQL 8 qua `docker compose up -d` (đã có), `database/scripts/verify_all.sh --yes` đạt trên máy bạn
- [ ] `.env` thật tạo từ `.env.example`: `JWT_SECRET`, `OTP_HMAC_SECRET` (hai chuỗi **khác nhau**), `SMTP_*` (hoặc `EMAIL_PROVIDER=console` cho dev)
- [ ] Một máy chủ SMTP thử nghiệm cho S6
- [ ] Tài khoản MySQL: *migration* (cố định, không xóa) và *runtime* (chỉ DML), xem [setup-guide.md](../database/setup-guide.md#10-danh-sách-kiểm-tra-trước-khi-lên-production)
