# Kiến trúc tổng thể – Fealen Delivery

Phiên bản: 1.2 (Phase 1 + quyết định của chủ dự án ngày 11/12 và 14/12/2026) · Phạm vi tài liệu: kiến trúc mục tiêu + trạng thái xác minh thực tế.

> **Cập nhật 1.2 (14/12/2026):** chủ dự án đã trả lời toàn bộ câu hỏi mở: thanh toán **MoMo + PayOS + COD** (chưa có credentials sandbox), **Admin phân công thủ công**, phí giao 15.000đ cố định + hoa hồng 10% (cấu hình có phiên bản), quy trình **hủy / hết hạn 5 phút / giao thất bại → trả món → giao lại**, **OpenStreetMap + Haversine**, **minSdk 26**, **Cloudinary**, email bắt buộc + OTP, RBAC 3 vai trò Admin, và ràng buộc **CẤM FIREBASE**. Nhật ký đối chiếu và giả định còn lại: [decision-log.md](../requirements/decision-log.md). Kiến trúc nền (TCP thuần, REST/MySQL là nguồn chính) **không đổi**.

> **Trạng thái xác minh (trung thực):** hiện chỉ có **tầng dữ liệu (MySQL 8) được hiện thực và kiểm thử thật**. Backend Dart Frog, Android và TCP Socket **mới ở mức thiết kế**; môi trường phân tích không có Dart SDK và không truy cập được `pub.dev`, nên các lựa chọn package Dart (mục 12, R-01/R-02) **chưa được xác minh** và sẽ được kiểm chứng bằng spike ở đầu Phase 2.

## 1. Mục tiêu & phạm vi

Fealen là hệ thống giao đồ ăn gồm 4 nhóm người dùng (Khách hàng, Nhà hàng, Shipper, Quản trị viên). v1 phục vụ: đặt món từ **một** nhà hàng/đơn, thanh toán COD/MoMo/cổng ngân hàng, nhà hàng xác nhận–chuẩn bị, phân công shipper, theo dõi trạng thái đơn **realtime**, đánh giá, quản trị. Danh sách chức năng: [functional-requirements.md](../requirements/functional-requirements.md). Quy tắc: [business-rules.md](../requirements/business-rules.md).

## 2. Bối cảnh hệ thống

```mermaid
flowchart LR
    subgraph Android["Ứng dụng Android (Flutter, minSdk 26)"]
        CUS[Customer App]
        RST[Restaurant App]
        SHP[Shipper App]
        ADM[Admin App]
    end
    subgraph Server["Backend (Dart)"]
        API["REST API<br/>Dart Frog /api/v1"]
        TCP["TCP Socket Server<br/>dart:io ServerSocket"]
        JOBS["Job nền<br/>hết hạn, outbox, dọn file"]
    end
    DB[("MySQL 8<br/>nguồn dữ liệu chính")]
    MOMO["MoMo<br/>(chưa có credentials)"]
    PAYOS["PayOS - QR ngân hàng<br/>(chưa có credentials)"]
    CLD["Cloudinary<br/>ảnh + hồ sơ"]
    MAIL["Dịch vụ Email (SMTP/API)<br/>gửi OTP, cấu hình bằng env"]
    OSM["OpenStreetMap<br/>bản đồ, OSRM sau này"]

    CUS & RST & SHP & ADM -- "HTTPS: CRUD, JWT" --> API
    CUS & RST & SHP & ADM -- "TCP+TLS: sự kiện khi app mở" --> TCP
    API --> DB
    JOBS --> DB
    TCP -- "đọc outbox / nhận thông báo in-process" --> DB
    API -- "tạo thanh toán" --> MOMO
    MOMO -- "webhook có chữ ký" --> API
    API -- "tạo link/QR" --> PAYOS
    PAYOS -- "webhook có chữ ký" --> API
    API -- "chữ ký, xác minh, URL ký" --> CLD
    CUS & RST & SHP & ADM -. "tải ảnh trực tiếp" .-> CLD
    API -- "gửi OTP" --> MAIL
    CUS & RST & SHP & ADM -. "hiển thị bản đồ" .-> OSM
```

**Nguyên tắc nền tảng**

1. **REST + MySQL là nguồn dữ liệu chính thức.** TCP **chỉ truyền sự kiện cập nhật**; mất TCP không làm mất dữ liệu.
2. **Backend là nơi duy nhất ra quyết định nghiệp vụ** (giá, tổng tiền, quyền, chuyển trạng thái). Android chỉ hiển thị và gửi ý định của người dùng.
3. **Phòng thủ nhiều lớp:** quy tắc trọng yếu có ràng buộc/trigger ở DB, nên lỗi Backend không thể làm hỏng dữ liệu.
4. **Sự kiện chỉ phát sau khi commit** (outbox), không bao giờ có sự kiện “ma”.

## 3. Thành phần & trách nhiệm

| Thành phần | Trách nhiệm | Công nghệ | Trạng thái |
|---|---|---|---|
| MySQL | Lưu trữ, ràng buộc toàn vẹn, outbox sự kiện | MySQL 8.0, InnoDB, utf8mb4, UTC | ✅ **Đã hiện thực & kiểm thử** (Phase 1) |
| REST API | Xác thực, RBAC, validate, nghiệp vụ, transaction, webhook thanh toán | Dart + Dart Frog | 📐 Thiết kế (Phase 2) |
| Lớp truy cập DB | Repository + driver MySQL cho Dart, transaction, câu lệnh tham số hóa | Driver chưa chốt (R-01) | 📐 Spike đầu Phase 2 |
| TCP Server | Xác thực JWT, quản lý kết nối/phòng, phát sự kiện, heartbeat | `dart:io` `ServerSocket` | 📐 Thiết kế (Phase 5) |
| Job nền | Đơn quá hạn xác nhận → `EXPIRED`, hết hạn thanh toán/lời mời, phát lại outbox chưa gửi, dọn OTP hết hạn và file rác | Dart (cùng tiến trình v1) | 📐 Phase 5–6 |
| EmailSender | Gửi OTP qua Email; nhà cung cấp (SMTP hoặc API) chọn bằng biến môi trường; ghi trạng thái gửi | Interface `EmailSender` + cài đặt cấu hình được | 📐 Phase 2 |
| MediaService | Cấp chữ ký tải lên ngắn hạn (Android tải **trực tiếp** lên Cloudinary), xác minh kết quả, kiểm quyền sở hữu + loại tài nguyên, ghi metadata, cấp URL ký cho hồ sơ riêng tư, dọn file | Interface `StorageProvider`, cài đặt **Cloudinary** | 📐 Phase 4 |
| PaymentService | `PaymentProvider` cho COD / MoMo / PayOS; idempotency; webhook có chữ ký; hết hạn; hoàn tiền. **Chưa tích hợp thật** (chưa có credentials) | Interface + cài đặt từng cổng | 📐 Phase 6, [payment-service.md](payment-service.md) |
| NotificationService | Điểm vào duy nhất cho thông báo; kênh IN_APP, TCP, EMAIL; mở rộng được kênh push **không phụ thuộc Firebase** | Interface `NotificationChannel` | 📐 Phase 5 |
| MapService | `distance`, `geocode`, `route` (v1 Haversine, mở rộng OSRM) | Interface + cài đặt Haversine | 📐 Phase 5 |
| DispatchService | `DispatchStrategy` (v1 `MANUAL_ADMIN`, mở rộng tự động) + quy trình phân công/hết hạn lời mời | Interface | 📐 Phase 5 |
| FeeCalculator | Tính phí/hoa hồng theo `fee_configs.formula_code` (v1 `FLAT_FEE_PERCENT_COMMISSION`) | Interface theo mã công thức | 📐 Phase 5 |
| Ứng dụng ×4 | UI Flutter, MVVM + Clean, retrofit, drift, Riverpod, TCP client | Dart | 📐 Phase 3–4 (code cũ: xem [phase0](phase0-workspace-analysis.md)) |

Công nghệ đã chốt: **Flutter (Dart)** cho 4 app Android (**minSdk 26**), đổi từ Kotlin ngày 29/12/2026 · Backend Dart + Dart Frog · MySQL 8 · REST · **JWT + Refresh Token** · MVVM + Clean Architecture · **TCP Socket thuần** (`dart:io` `ServerSocket`/`Socket`) · Cloudinary · OpenStreetMap. **Cấm Firebase (mọi dịch vụ), WebSocket, Socket.IO.** Phía app: Flutter · Dart · MVVM + Clean Architecture · Riverpod · retrofit (Dart) + dio · drift · flutter_secure_storage · go_router · json_serializable. Phía server: Dart + Dart Frog + MySQL + JWT + OpenAPI.

## 4. Luồng chính: đặt hàng → giao hàng

```mermaid
sequenceDiagram
    autonumber
    participant C as Customer App
    participant A as REST API
    participant D as MySQL
    participant T as TCP Server
    participant R as Restaurant App
    participant M as Admin App
    participant S as Shipper App

    C->>A: POST /orders (Idempotency-Key, địa chỉ, phương thức TT)
    A->>D: BEGIN, khóa giỏ, snapshot món, FeeCalculator tính tiền + hoa hồng
    A->>D: INSERT orders (snapshot, confirm_deadline_at = +5 phút), payments, history, outbox
    A->>D: COMMIT
    A-->>C: 201 đơn (số tiền do server tính)
    Note over A,T: Chỉ SAU commit mới phát sự kiện
    T-->>R: ORDER_CREATED (COD ngay, online sau khi PAID)
    alt nhà hàng xác nhận trong 5 phút
        R->>A: POST /orders/{id}/confirm
        A->>D: BEGIN, CAS PENDING_CONFIRMATION sang CONFIRMED, tạo lần giao WAITING_FOR_ASSIGNMENT, history, outbox, COMMIT
        T-->>C: ORDER_CONFIRMED
        T-->>M: DELIVERY_WAITING_ASSIGNMENT
        M->>A: POST /deliveries/{id}/assign (shipper)
        A->>D: BEGIN, cấp ô trống, WAITING sang ASSIGNED, ghi assignment attempt, COMMIT
        T-->>S: DELIVERY_ASSIGNED
        alt shipper xác nhận
            S->>A: POST /deliveries/{id}/accept
        else từ chối hoặc quá hạn
            A->>D: ASSIGNED về WAITING, trả ô
            T-->>M: DELIVERY_UNASSIGNED (Admin phân công lại)
        end
    else quá 5 phút không xác nhận
        A->>D: job: CAS sang EXPIRED, tạo yêu cầu hoàn tiền nếu đã thanh toán online, thông báo
        T-->>C: ORDER_EXPIRED
        T-->>R: ORDER_EXPIRED
    end
    R->>A: ready
    S->>A: pickup, on-the-way, delivered
    T-->>C: PICKED_UP, ON_THE_WAY, ORDER_DELIVERED
```

Mỗi bước đổi trạng thái là **một transaction**: kiểm quyền → CAS `UPDATE … WHERE status = trạng thái cũ` (trigger DB kiểm ma trận) → ghi lịch sử → ghi outbox → `COMMIT` → phát TCP. **Giao thất bại** có luồng riêng: shipper ghi lý do (chuyến `FAILED`, đơn `DELIVERY_FAILED`) → trả món → nhà hàng xác nhận nhận lại (`RETURNED`, đóng chuyến, shipper được nhận đơn mới) → Admin chọn giao lại hoặc kết thúc đơn; sơ đồ: [business-rules.md §5](../requirements/business-rules.md#5-giao-hàng--shipper). Chi tiết khóa/thứ tự: [database-design.md §6](../database/database-design.md#6-transaction-và-khóa).

## 5. Realtime qua TCP Socket (thiết kế sơ bộ – đặc tả đầy đủ ở Phase 5, `docs/socket/`)

### 5.1 Framing (không giả định TCP tự tách tin nhắn)

TCP là **luồng byte**, một lần `write` có thể bị gộp/cắt khi đọc. Giao thức dùng **length-prefix**:

```
+----------------+---------------------------+
| 4 byte         | N byte                    |
| độ dài N       | JSON UTF-8                |
| (uint32, BE)   |                           |
+----------------+---------------------------+
```

- Bên nhận đọc đủ 4 byte → biết N → đọc đủ N byte → parse JSON; bộ đệm có thể chứa nhiều/ít hơn một khung.
- **Giới hạn** N ≤ 64 KiB; vượt ⇒ gửi `ERROR` rồi đóng kết nối (chống tấn công cạn bộ nhớ).
- Khung rỗng hoặc JSON hỏng ⇒ `ERROR` (`BAD_FRAME`/`BAD_JSON`); vi phạm lặp lại ⇒ đóng kết nối.

### 5.2 Phong bì tin nhắn

```json
{ "v": 1, "type": "ORDER_CONFIRMED", "id": 8421, "ts": "2026-12-10T08:15:30.123Z",
  "data": { "orderId": 5, "status": "CONFIRMED" } }
```

- `type` thuộc tập sự kiện bên dưới; `id` của **sự kiện server** chính là `realtime_events.id` (tăng đơn điệu) – dùng để khôi phục; tin nhắn điều khiển (`PING`, `JOIN_ORDER`…) mang `reqId` do client sinh để ghép phản hồi.
- `ts` là UTC (ISO-8601).

### 5.3 Tập sự kiện

| Nhóm | Sự kiện | Hướng |
|---|---|---|
| Kết nối | `AUTH`, `AUTH_SUCCESS`, `AUTH_FAILED`, `PING`, `PONG`, `ERROR` | hai chiều |
| Phòng | `JOIN_ORDER`, `LEAVE_ORDER` | client → server (kèm phản hồi) |
| Đơn hàng | `ORDER_CREATED`, `ORDER_CONFIRMED`, `ORDER_PREPARING`, `ORDER_READY`, `ORDER_DELIVERED`, `ORDER_CANCELLED`, **`ORDER_EXPIRED`** | server → client |
| Giao hàng | `DELIVERY_WAITING_ASSIGNMENT`, `DELIVERY_ASSIGNED`, `DELIVERY_UNASSIGNED`, `PICKED_UP`, `ON_THE_WAY`, **`DELIVERY_FAILED`**, **`DELIVERY_RETURNED`** | server → client |
| Thanh toán | `PAYMENT_UPDATED`, **`REFUND_UPDATED`** | server → client |

Người nhận từng sự kiện: bảng ở [business-rules.md §8A](../requirements/business-rules.md#8a-thông-báo-và-ràng-buộc-cấm-firebase). Mỗi sự kiện là một dòng `realtime_events` (outbox).

### 5.4 Xác thực & phân quyền

1. Sau khi mở socket, client phải gửi `AUTH` (kèm access token JWT) **trong 10 giây**, nếu không server đóng kết nối.
2. Token hợp lệ ⇒ `AUTH_SUCCESS`, ngược lại `AUTH_FAILED` rồi đóng. Token hết hạn khi đang kết nối ⇒ server gửi `ERROR(TOKEN_EXPIRED)`; client làm mới token qua REST rồi `AUTH` lại.
3. `JOIN_ORDER` chỉ được chấp nhận nếu user là: **khách của đơn**, **thành viên nhà hàng của đơn**, **shipper được phân công**, hoặc **admin**. Ngoài ra ⇒ `ERROR(FORBIDDEN)`.
4. Kênh ngầm định: sau `AUTH`, server tự đăng ký người dùng vào kênh của họ (nhà hàng nhận `ORDER_CREATED` của nhà hàng mình; shipper nhận `DELIVERY_ASSIGNED` gửi cho mình) vì họ chưa thể `JOIN_ORDER` một đơn mà họ chưa biết.
5. Client **không được gửi** sự kiện đổi trạng thái đơn qua TCP; mọi thay đổi đi qua REST. TCP của client chỉ có `AUTH`, `JOIN/LEAVE`, `PING/PONG`.

### 5.5 Heartbeat, timeout, reconnect, khôi phục

| Cơ chế | Giá trị đề xuất |
|---|---|
| Client gửi `PING` | mỗi 15 s |
| Server đóng kết nối nếu không nhận được gì | sau 45 s (3 chu kỳ) |
| Timeout kết nối/`AUTH` | 10 s |
| Reconnect | backoff lũy thừa 1→2→4→…→30 s có jitter; reset khi `AUTH_SUCCESS` |

**Khôi phục sau mất kết nối:** client lưu `lastEventId` của mỗi đơn đang theo dõi. Sau khi `AUTH` lại:

1. Gọi REST `GET /orders/{id}` để lấy **trạng thái hiện tại đúng** (nguồn chính thức).
2. Gửi `JOIN_ORDER {orderId, lastEventId}`; server phát lại các sự kiện có `id > lastEventId` từ `realtime_events`; nếu quá nhiều/đã bị dọn ⇒ trả `RESYNC_REQUIRED` và client chỉ dùng kết quả REST.
3. Khi app quay lại foreground, luôn làm bước 1 vì Android có thể đã cắt socket mà không báo.

### 5.5b Khi ứng dụng ở nền hoặc đã đóng

**Ràng buộc kiến trúc bắt buộc: CẤM FIREBASE** dưới mọi hình thức (Realtime Database, Firestore, Cloud Messaging, Authentication, Storage, Analytics, Crashlytics, mọi SDK/dịch vụ Firebase), cấm WebSocket và Socket.IO. Realtime chỉ bằng TCP Socket thuần. Hệ quả thiết kế:

- Ứng dụng **đang mở**: nhận sự kiện qua TCP; thông báo trên máy do app tự tạo từ sự kiện.
- Ứng dụng **chạy nền hoặc đã đóng**: **không mặc định có thông báo tức thời**; giao diện không hứa điều này. Mở lại app ⇒ **luôn đồng bộ qua REST**.
- `NotificationService` độc lập (kênh IN_APP/TCP/EMAIL) có điểm mở rộng cho kênh push **không phụ thuộc Firebase** trong tương lai; chưa chọn nhà cung cấp, chưa hiện thực.
- Ứng dụng **Nhà hàng** và **Shipper** có chế độ “đang trực” bằng foreground service giữ TCP (R-09). Nhà hàng không mở app ⇒ khách không đặt được (nhà hàng phải “đang nhận đơn”) và đơn chưa xác nhận trong 5 phút sẽ `EXPIRED` + hoàn tiền (R-10).

### 5.6 Outbox – vì sao sự kiện không bao giờ “ma” và không bị mất

```mermaid
flowchart LR
    A["Backend thay đổi trạng thái"] --> B["BEGIN"]
    B --> C["UPDATE orders<br/>INSERT history<br/>INSERT realtime_events"]
    C --> D{"COMMIT?"}
    D -- "lỗi → ROLLBACK" --> X["không có sự kiện"]
    D -- "thành công" --> E["phát TCP ngay (in-process)<br/>+ đặt published_at"]
    E -.-> F["job quét realtime_events<br/>published_at IS NULL → phát lại<br/>(nếu tiến trình chết giữa chừng)"]
```

Sự kiện chỉ tồn tại nếu transaction đã commit; nếu tiến trình chết giữa “commit” và “phát”, job quét bù. Hệ quả: **giao ít nhất một lần** (at-least-once), nên client phải **idempotent theo `id` sự kiện** (bỏ qua `id` đã xử lý).

## 6. Thanh toán

| Phương thức | Luồng | Trạng thái hiện tại |
|---|---|---|
| **COD** | Tạo đơn ⇒ `payments(PENDING)`; shipper giao xong thu tiền ⇒ `PAID`; giao thất bại chưa thu ⇒ không hoàn tiền | ✅ Dùng được (không cần cổng) |
| **MoMo** (ví điện tử) | Backend tạo giao dịch ⇒ app mở ví/trang thanh toán ⇒ MoMo gọi **webhook** ⇒ Backend kiểm chữ ký ⇒ `PAID` | ⛔ **TẮT**: chưa có credentials/sandbox |
| **PayOS** (ngân hàng qua QR) | Backend tạo link/QR ⇒ app hiển thị mã QR ⇒ PayOS gọi **webhook** ⇒ kiểm chữ ký ⇒ `PAID` | ⛔ **TẮT**: chưa có credentials/sandbox |

**Không giả lập giao dịch thật và không tuyên bố đã hoạt động khi chưa có credentials.** DB chặn bật phương thức online (`is_active`) khi chưa có `credentials_verified_at` + `environment` (Backend chỉ ghi sau khi gọi thử cổng thành công). Thiết kế đầy đủ (interface, idempotency, webhook, hết hạn, hoàn tiền, đối soát, cấu hình): [payment-service.md](payment-service.md). Hướng dẫn đăng ký sandbox: [payment-sandbox-registration.md](../guides/payment-sandbox-registration.md).

Tính chất bắt buộc: Payment Service riêng; mỗi lần gọi cổng có `request_reference` duy nhất; webhook **kiểm chữ ký → ghi `payment_webhook_events` (UNIQUE) → đối chiếu số tiền → cập nhật trong transaction**; trùng chỉ xử lý một lần; hết hạn ⇒ `EXPIRED`; thanh toán đến muộn ⇒ ghi nhận rồi **tự hoàn tiền**; **hoàn tiền có quy trình** (`payment_refunds`: yêu cầu → duyệt → xử lý → hoàn tất, theo dõi từng bước); khóa bí mật chỉ ở `.env` server; không lưu dữ liệu thẻ. Quy tắc: [business-rules.md §6](../requirements/business-rules.md#6-thanh-toán).

## 7. Bảo mật

| Hạng mục | Thiết kế |
|---|---|
| OTP email | CSPRNG, **HMAC-SHA256 + salt** (không lưu thô, không SHA-256 trần), hết hạn 5 phút, tối đa 5 lần thử, giới hạn gửi lại (cooldown 60 s, 5 lần/giờ), 1 mã hiệu lực/(user, mục đích), chống dò tài khoản bằng phản hồi chung. Khóa HMAC `OTP_HMAC_SECRET` chỉ ở server |
| File | Hồ sơ pháp lý luôn **PRIVATE** (DB chặn gắn file PUBLIC), xem qua URL ký ngắn hạn sau khi kiểm quyền; khóa lưu trữ do server sinh; kiểm MIME/dung lượng trước và sau khi tải; khóa API Cloudinary/Object Storage chỉ ở server |
| Phiên theo ứng dụng | Access token có claim `app`, refresh token gắn `client_app`: token của app Khách không dùng được cho API Admin; endpoint Admin kiểm `role=ADMIN` **và** `app=ADMIN` |
| OTP email | CSPRNG, **HMAC-SHA256 + salt** (không lưu thô, không SHA-256 trần), hết hạn 5 phút, tối đa 5 lần thử, giới hạn gửi lại (cooldown 60 s, 5 lần/giờ), 1 mã hiệu lực/(user, mục đích), chống dò tài khoản bằng phản hồi chung. Khóa HMAC `OTP_HMAC_SECRET` chỉ ở server |
| File (Cloudinary) | Android tải trực tiếp bằng **chữ ký ngắn hạn do Backend cấp**; **API Secret chỉ ở server**; Backend xác minh kết quả + kiểm quyền sở hữu + loại tài nguyên trước khi `READY` (DB chặn); hồ sơ pháp lý luôn **PRIVATE** (kiểu phân phối `authenticated/private`, DB chặn file công khai), xem qua URL ký ngắn hạn; khóa lưu trữ do server sinh |
| Thanh toán | Credentials MoMo/PayOS chỉ ở env server; webhook kiểm chữ ký + idempotent; DB chặn bật cổng chưa xác minh; hoàn tiền cần duyệt và xác thực lại OTP; không lưu dữ liệu thẻ |
| RBAC Admin | 3 vai trò (SUPER_ADMIN, ADMIN_OPERATIONS, ADMIN_FINANCE) với 27 quyền chi tiết; không đăng ký Admin công khai; luôn còn ≥ 1 Super Admin (DB, có test đa luồng); chỉ Super Admin gán vai trò Admin |
| Phiên theo ứng dụng | Access token có claim `app`, refresh token gắn `client_app`: token của app Khách không dùng được cho API Admin; endpoint Admin kiểm quyền cụ thể **và** `app=ADMIN` |
| Mật khẩu | bcrypt cost ≥ 12 (hoặc Argon2id); chỉ lưu hash. Seed demo dùng bcrypt `$2a$12$`; **cần xác minh tương thích với thư viện Dart ở spike Phase 2** |
| Token | JWT access ngắn hạn (15 phút); refresh token ngẫu nhiên, lưu SHA-256, **rotation + phát hiện tái sử dụng** |
| Phân quyền | RBAC theo role **và** kiểm quyền sở hữu (khách của đơn, nhà hàng của đơn, shipper được phân công) |
| Đầu vào | Validate request; **câu lệnh SQL tham số hóa 100%**, cấm nối chuỗi |
| Chống lạm dụng | Rate limit theo IP/tài khoản; khóa tạm khi đăng nhập sai nhiều lần |
| Truyền tải | HTTPS cho REST; **TLS cho TCP** (`SecureSocket`/`SSLSocketFactory`); môi trường dev có thể dùng TCP thường qua cấu hình |
| Bí mật | `.env` (không commit), `.env.example` giá trị giả; Android **không chứa** secret thanh toán |
| Dữ liệu | Hồ sơ pháp lý ở kho riêng tư; log không ghi mật khẩu/token/dữ liệu thẻ |
| Kiểm toán | `activity_logs` chỉ ghi thêm (trigger chặn UPDATE); lịch sử trạng thái chỉ ghi thêm |
| DB | Tài khoản MySQL của ứng dụng chỉ có quyền DML trên schema (không `DROP`/`GRANT`); migration chạy bằng tài khoản riêng |

## 8. Môi trường & triển khai

| Môi trường | Mô tả |
|---|---|
| Dev | `docker compose up -d` dựng MySQL 8 (UTC, utf8mb4); Backend chạy `dart_frog dev`; Android Emulator gọi `10.0.2.2` |
| Test | DB riêng, `reset_db.sh --yes` rồi chạy bộ test |
| Prod (đề xuất) | Backend + TCP sau reverse proxy TLS; MySQL có backup định kỳ; `APP_ENV=production` chặn nạp seed demo |

Phase 1 cung cấp: `docker-compose.yml` (MySQL), `.env.example`, `database/scripts/*` (migrate, seed, reset, backup, restore, build_schema). Hướng dẫn: [setup-guide.md](../database/setup-guide.md).

## 9. Nhất quán dữ liệu & đồng thời (tóm tắt)

- **Đua nhau cập nhật cùng một đơn** (2 shipper cùng nhận, nhà hàng bấm trùng): dùng khóa hàng `SELECT … FOR UPDATE` theo thứ tự cố định trong transaction + ràng buộc UNIQUE (vd `uk_assignment_open_offer`) làm chốt cuối.
- **Mã giảm giá hết lượt**: `UPDATE … WHERE used_count < limit` (nguyên tử), kiểm `affected_rows`.
- **Thử lại do mạng yếu**: `Idempotency-Key` khi tạo đơn; `request_reference` khi gọi cổng; `event_id` khi nhận callback.

## 10. Chất lượng & kiểm thử

| Tầng | Cách kiểm chứng | Trạng thái |
|---|---|---|
| Database | **275** kiểm tra ràng buộc/trigger/bất biến + **14** kiểm tra đa luồng chạy trên MySQL 8.0.46 thật; thử đột biến chứng minh test phát hiện được lỗi | ✅ Đạt |
| Vận hành DB | migrate/idempotent/checksum, `schema.sql`, seed, backup→restore | ✅ Đã chạy thử |
| Tài liệu | ERD & từ điển **sinh từ DB**; Mermaid qua parser chính thức; tên ràng buộc trích dẫn đối chiếu schema | ✅ Đạt |
| Backend / Android / TCP / Payment | Unit, integration, API, UI test | ⏳ Các Phase sau |

## 11. Quyết định kiến trúc (ADR)

| # | Quyết định | Lý do | Hệ quả / điều kiện xem lại |
|---|---|---|---|
| ADR-01 | **Monorepo** `mobile/ backend/ database/ docs/` | Đồng bộ hợp đồng API/DB, một PR sửa cả hai phía | Cần quy ước thư mục rõ ([project-structure.md](project-structure.md)) |
| ADR-02 | **REST là nguồn chính, TCP chỉ sự kiện** | Mất TCP không mất dữ liệu; dễ kiểm thử | Client phải resync qua REST sau reconnect |
| ADR-03 | **Outbox `realtime_events`** | Không sự kiện ma; replay theo `id` | Sự kiện at-least-once ⇒ client idempotent; cần job dọn bảng |
| ADR-04 | **Máy trạng thái đơn dạng dữ liệu** (`order_status_transitions`) + trigger | Một nguồn sự thật cho Backend, DB và tài liệu | Đổi luồng nghiệp vụ = đổi dữ liệu seed + migration |
| ADR-05 | **Quy tắc trọng yếu có chốt chặn ở DB** (CHECK/UNIQUE/trigger) | Lỗi Backend không làm hỏng dữ liệu; đã chứng minh schema gốc chấp nhận dữ liệu sai | Trigger làm DB “thông minh” hơn: bắt buộc có test + migration có kiểm soát |
| ADR-06 | **Lưu UTC**, chuyển giờ VN ở lớp hiển thị; view báo cáo dùng offset `+07:00` | Tránh lỗi múi giờ/DST | Server MySQL **phải** chạy UTC (Docker Compose + test kiểm tra) |
| ADR-07 | **Tìm kiếm món bằng `LIKE '%q%'`** trên collation `utf8mb4_0900_ai_ci` | Đã thực nghiệm: chính xác, không phân biệt dấu; FULLTEXT ngram cho kết quả nhiễu | Xem lại nếu số món > ~50.000 (khi đó dùng bảng chỉ mục tìm kiếm/engine tìm kiếm) |
| ADR-08 | **Danh mục:** hệ thống (Admin) + riêng nhà hàng (`restaurant_id`) | Đáp ứng cả “Admin quản lý danh mục” và “Nhà hàng quản lý danh mục” | ⚠ Chủ dự án xác nhận |
| ADR-09 | **v1: mỗi shipper 1 chuyến hoạt động, nhưng theo mô hình “ô” (slot)**: `max_concurrent_deliveries` + `UNIQUE(shipper_id, slot_no)` | Đúng quyết định của chủ dự án và **mở rộng giao ghép bằng một câu `UPDATE`**, không đổi schema; vẫn an toàn khi đua nhau (đã test đa luồng) | ✅ Đã chốt 11/12/2026. Cần logic điều phối khi thật sự bật giao ghép |
| ADR-10 | **bcrypt** làm mặc định băm mật khẩu v1, đổi Argon2id được nhờ tiền tố trong hash (rehash khi đăng nhập) | Hệ sinh thái Dart ổn định hơn; seed đã dùng | Spike Phase 2 xác minh package |
| ADR-11 | **Admin là ứng dụng Android riêng** (Flutter), chung Backend, RBAC riêng; phiên đăng nhập gắn `client_app` | ✅ Đã chốt 11/12/2026 | Báo cáo/bảng lớn trên điện thoại kém tiện hơn web (chấp nhận) |
| ADR-12 | **Package Dart dùng chung** (`mobile/packages/*`) cho 4 app | Tránh sao chép code | Xem [project-structure.md](project-structure.md) |
| ADR-13 | **Không dùng WebSocket/Firebase Realtime/Firestore**; TCP thuần có framing riêng | Yêu cầu bắt buộc | Tự chịu trách nhiệm framing, heartbeat, reconnect |
| ADR-14 | **OTP email lưu bằng HMAC + salt**, không SHA-256 trần; ràng buộc “1 mã hiệu lực/(user, mục đích)” ở DB | OTP 6 số dễ bị dò ngược nếu lộ DB; ràng buộc DB chống đua khi gửi lại | Cần quản lý khóa `OTP_HMAC_SECRET` (đổi khóa làm mã đang chờ mất hiệu lực, chấp nhận được vì mã sống 5 phút) |
| ADR-15 | **`media_assets` là sổ đăng ký file**; MySQL chỉ lưu URL + metadata; **Cloudinary đã chọn**; Android tải trực tiếp bằng chữ ký do Backend cấp; Backend xác minh kết quả trước khi `READY`; truy cập tách PUBLIC/PRIVATE; `StorageProvider` giữ khả năng thêm Object Storage | Không lộ API Secret; hồ sơ pháp lý không bao giờ công khai (DB chặn); thêm nhà cung cấp không đổi nghiệp vụ | Giai đoạn chuyển tiếp còn cả `*_url` lẫn `*_asset_id` (BR-FILE-10); kế hoạch gỡ cột ở database-design §14 |
| ADR-16 | **CẤM FIREBASE dưới mọi hình thức** (Realtime Database, Firestore, FCM, Authentication, Storage, Analytics, Crashlytics, mọi SDK). Realtime = TCP thuần khi app mở; mở lại app resync REST; `NotificationService` độc lập, mở rộng kênh push không phụ thuộc Firebase | ✅ Ràng buộc bắt buộc 14/12/2026; kiểm tự động bằng `check_no_firebase.py` | Không có thông báo tức thời khi app nền/đóng (R-03, R-10) |
| ADR-17 | **Admin phân công shipper thủ công** (`dispatch.mode=MANUAL`); `DispatchStrategy` + cột `strategy` + ma trận giao hàng đã cho phép tác nhân `SYSTEM` | Đúng quyết định A2; bật điều phối tự động sau này chỉ thêm cài đặt, không đổi schema | Admin phải trực để phân công; shipper từ chối/quá hạn ⇒ Admin phân công lại (không tự mời) |
| ADR-18 | **`fee_configs` có phiên bản + snapshot** hoa hồng/phí/tiền nhà hàng/tiền shipper vào đơn; `FeeCalculator` chọn theo `formula_code`; MVP: 15.000đ cố định, shipper 100%, hoa hồng 10% | Đổi công thức không động tới đơn cũ; không hardcode ở Android | Chưa có quyết toán/chi trả (BR-PRC-10) |
| ADR-19 | **Giao thất bại không phải trạng thái cuối**: `FAILED` giữ ô → trả món → nhà hàng xác nhận `RETURNED` → Admin giao lại/kết thúc; mỗi đơn có nhiều lần giao (`attempt_no`, giới hạn cấu hình, mặc định 2) | Đúng A2/A4/N5; shipper chỉ nhận đơn mới khi chuyến đóng hợp lệ | Thêm trạng thái và trigger; đơn `DELIVERY_FAILED` chờ Admin |
| ADR-20 | **Phương thức thanh toán online mặc định TẮT; DB chặn bật khi Backend chưa xác minh credentials thật** | Không giả lập/tuyên bố thanh toán hoạt động khi chưa có sandbox (A1) | Phase 6 phụ thuộc việc chủ dự án có tài khoản sandbox |
| ADR-21 | **Bốn máy trạng thái dạng dữ liệu** (đơn, giao hàng, thanh toán, hoàn tiền) + trigger chốt chặn + ma trận sinh tự động | Một nguồn sự thật cho Backend, DB và tài liệu | Đổi luồng = đổi dữ liệu seed (+ migration cho enum) |
| ADR-22 | **RBAC Admin theo quyền chi tiết** (`permissions`/`role_permissions`, 3 vai trò, 27 quyền); bộ đếm Super Admin chống mất hết Super Admin kể cả khi đua nhau | Đúng N6; MySQL không cho khóa-đọc chính bảng đang sửa trong trigger nên dùng bộ đếm khóa dòng | Bộ đếm cần được test đối chiếu |
| ADR-23 | **OpenStreetMap + Haversine + `MapService`**; OSRM là mở rộng; không hardcode tọa độ | Đúng B5 | Chính sách tile/geocoding công cộng của OSM cần xem xét khi triển khai (R-11) |
| ADR-24 | **Email bắt buộc; email đã xác minh là điều kiện đặt hàng** (trigger DB `ORDER_REQUIRES_VERIFIED_EMAIL`) | Đúng N2 | Đăng ký phải có luồng xác minh OTP trước khi dùng được đặt hàng |
| ADR-25 | **Hoàn tiền là thực thể có quy trình** (`payment_refunds`: yêu cầu → duyệt → xử lý → hoàn tất), mặc định xử lý thủ công, bộ đếm `refund_reserved_amount` chống hoàn quá | Đúng A4; chưa xác minh API hoàn tiền của MoMo/PayOS | Bật `GATEWAY_API` chỉ sau khi xác minh |
| ADR-26 | **Source cũ giữ để tham khảo/lưu trữ, không là nền tảng chính**; xây Monorepo Fealen mới | Đúng B7; kiến trúc cũ (1 module, polling) không phù hợp | Chỉ đã sửa 2 dòng chữ trong source cũ (README và 1 comment) để loại đề xuất trái ràng buộc cấm |

## 12. Rủi ro & biện pháp

| ID | Rủi ro | Mức | Biện pháp |
|---|---|:-:|---|
| R-01 | **Driver MySQL cho Dart chưa xác minh** (transaction, prepared statement, connection pool, TLS, `caching_sha2_password` của MySQL 8; mức bảo trì của package). Môi trường phân tích không truy cập được `pub.dev`. | Cao | Spike 1–2 ngày đầu Phase 2 trên máy có Dart: thử bộ test giao dịch + đa luồng. Bọc sau interface `Database`/`Repository` để đổi driver không ảnh hưởng nghiệp vụ. Phương án dự phòng: hạ `default_authentication_plugin` cho user ứng dụng (đánh đổi bảo mật) hoặc viết lớp kết nối riêng. |
| R-02 | **Dart Frog + TCP Server chung tiến trình:** quy ước entrypoint tùy biến (`main.dart` ở gốc `backend/` hay `lib/main.dart` như sơ đồ gốc) và khả năng chạy `ServerSocket` song song chưa được xác minh. | Trung bình | Spike cùng R-01. Nếu vướng ⇒ chạy TCP Server là tiến trình Dart riêng đọc outbox (thiết kế outbox đã hỗ trợ). |
| R-03 | **Android hạn chế kết nối nền** (Doze, tối ưu pin, đổi mạng) và **không có Firebase nên không có cơ chế đánh thức app** (ràng buộc đã chốt): TCP không đảm bảo sống khi app nền/đóng. | Cao | Realtime chỉ đảm bảo khi app mở; chế độ “đang trực” bằng foreground service cho Nhà hàng/Shipper; luôn resync REST khi mở lại; có thể thêm kênh push **không phụ thuộc Firebase** sau này (chưa chọn). |
| R-04 | **Chưa có tài khoản sandbox MoMo/PayOS** (đã xác nhận): không thể tích hợp/kiểm thử thanh toán online. | Cao (cho Phase 6) | Hai phương thức TẮT, DB chặn bật; làm COD trước; hướng dẫn đăng ký ở `guides/payment-sandbox-registration.md`; Phase 6 chỉ bắt đầu khi có credentials; **không giả lập**. |
| R-05 | **Trigger gây khó debug/di chuyển DB** | Thấp | Mã lỗi chuẩn hóa (`ORDER_…`), bảng mã lỗi trong database-design.md, test phủ từng trigger. |
| R-06 | **Một instance Backend** là điểm lỗi đơn | Thấp (v1) | Outbox + job quét cho phép tách/nhân bản về sau. |
| R-07 | **Quy mô thực tế chưa đo** (NFR-05 là mục tiêu, không phải số đo) | Trung bình | Đo ở Phase 7 với dữ liệu giả lập lớn; chỉ mục đã thiết kế theo truy vấn chính. |
| R-08 | **Gửi OTP email thất bại/vào spam**, lộ OTP qua log, hoặc bị lạm dụng gửi hàng loạt (email bombing). | Trung bình | `EmailSender` cấu hình được + ghi `send_status`; không ghi OTP vào log; giới hạn gửi lại ở DB/BE/IP; cấu hình SPF/DKIM ở nhà cung cấp khi triển khai; chế độ in OTP ra console chỉ cho dev/test. |
| R-09 | **Foreground service dài hạn trên Android**: theo hiểu biết của tôi, từ Android 14 phải khai báo loại foreground service và một số loại có giới hạn thời gian ở Android 15; chính sách Google Play cho loại phù hợp với kết nối TCP dài hạn cần kiểm tra. **Chưa xác minh trong phiên này** (không truy cập được tài liệu). | Trung bình | Spike ở Phase 3 trên thiết bị thật theo API mục tiêu; xác định loại foreground service hợp lệ; nếu bị hạn chế ⇒ quay lại phương án hiển thị “đang trực” + tự kết nối lại. |
| R-10 | **Nhà hàng/shipper không mở app ⇒ bỏ lỡ đơn/lời phân công.** Đã giảm thiểu: khách chỉ đặt được ở nhà hàng **đang nhận đơn**; đơn quá **5 phút** chưa xác nhận ⇒ `EXPIRED` + hoàn tiền + thông báo cả hai bên; lời phân công quá hạn ⇒ Admin phân công lại. | Trung bình | Nhà hàng tắt “đang nhận đơn” khi nghỉ; chế độ trực; cảnh báo nhà hàng mất kết nối lâu; thời gian cấu hình được. |
| R-11 | **Chính sách sử dụng tile/geocoding công cộng của OpenStreetMap** (giới hạn khi dùng thương mại/khối lượng lớn). **Chưa xác minh chính sách hiện hành.** | Trung bình | Qua `MapService` để đổi nhà cung cấp; tự host hoặc dùng nhà cung cấp tile phù hợp khi triển khai thật; v1 chỉ cần Haversine (không gọi dịch vụ ngoài). |
| R-12 | **Hành vi API của MoMo/PayOS chưa xác minh** (thuật toán chữ ký webhook, mã đơn dạng số của PayOS, có hỗ trợ API hoàn tiền không, giới hạn hạn thanh toán). | Trung bình | Thiết kế trung lập qua `PaymentProvider`; hoàn tiền mặc định thủ công; đối chiếu tài liệu chính thức khi có sandbox. |
| R-13 | **Tên loại tài nguyên/phân phối của Cloudinary** (`image/raw`, `upload/authenticated/private`) và cách xác minh kết quả chưa đối chiếu tài liệu chính thức. | Thấp | Cột là `VARCHAR`; ràng buộc DB chỉ yêu cầu hồ sơ riêng tư không dùng kiểu công khai; đối chiếu khi tích hợp. |
| R-14 | **Độ trễ job hết hạn:** đơn có thể “quá 5 phút” vài giây trước khi job chạy. | Thấp | Backend **từ chối xác nhận sau `confirm_deadline_at`** (kiểm bằng đồng hồ DB) và job quét mỗi vài chục giây. |

## 13. Lộ trình các giai đoạn

| Phase | Nội dung | Điều kiện hoàn thành |
|---|---|---|
| 0–1 | Phân tích, kiến trúc, DB | ✅ (tài liệu này) |
| 2 | Backend nền tảng (spike R-01/R-02 trước) | Chạy được, gọi API thật, test auth/validation |
| 3 | Core Flutter (packages dùng chung, Riverpod/retrofit/drift/go_router, giao diện chung, auth) | Đăng nhập thật từ app |
| 4 | Bốn ứng dụng | Mỗi app chạy với Backend thật |
| 5 | Giỏ hàng → đơn → phân công → TCP realtime | Luồng đặt-giao end-to-end có test |
| 6 | Thanh toán COD/MoMo sandbox | Callback có chữ ký, idempotent, có test |
| 7 | Kiểm thử toàn diện | Unit/Integration/API/DB/TCP/UI/Auth/Payment |
| 8 | Tài liệu & hướng dẫn | README đầy đủ |

## 14. Câu hỏi mở cần chủ dự án quyết định

Cập nhật 14/12/2026: **chủ dự án đã trả lời toàn bộ 12 câu hỏi gốc và 6 câu N1–N6**. **Nội dung câu hỏi gốc được giữ nguyên văn**; chỉ thêm trạng thái và quyết định. Nhật ký đối chiếu và danh sách giả định còn lại: [decision-log.md](../requirements/decision-log.md).

Tóm tắt: ✅ 12/12 câu gốc đã trả lời · ✅ 6/6 câu N1–N6 đã trả lời · ⚠ còn **các giả định** do tôi đặt ra cần xác nhận (14.3).

### 14.1 Mười hai câu hỏi gốc

| # | Câu hỏi (nguyên văn) | Trạng thái | Quyết định của chủ dự án | Ảnh hưởng | Giả định trước đó |
|---|---|---|---|---|---|
| 1 | **Cổng thanh toán ngân hàng nào** (VNPay, PayOS, ZaloPay…)? Đã có tài khoản sandbox MoMo/cổng chưa? | ✅ Đã trả lời | **MoMo** (ví điện tử), **PayOS** (ngân hàng qua QR), **COD**. Hiện **chưa có** tài khoản sandbox MoMo/PayOS ⇒ chưa tích hợp thật, không giả lập; đã có hướng dẫn đăng ký và thiết kế Payment Service. → BR-PAY-*, [payment-service.md](payment-service.md), [guides](../guides/payment-sandbox-registration.md) | Phase 6 | `BANK_GATEWAY` tắt; MoMo làm khi có sandbox |
| 2 | **Cách phân công shipper:** tự động (gần nhất/ngẫu nhiên), Admin chọn tay, hay shipper tự nhận từ danh sách? | ✅ Đã trả lời | **Admin phân công thủ công**: nhà hàng xác nhận ⇒ chờ phân công ⇒ Admin chọn shipper ⇒ shipper xác nhận; từ chối/quá hạn ⇒ Admin phân công lại. Thiết kế sẵn mở rộng điều phối tự động. → BR-DLV-02, 11; ADR-17 | Luồng giao hàng Phase 5 | Hệ thống mời lần lượt từng shipper; Admin có thể chỉ định tay |
| 3 | **Gửi OTP/email** (quên mật khẩu, xác minh) bằng dịch vụ nào? | ✅ Đã trả lời | **OTP qua Email**; Backend Dart tạo/gửi/xác thực/xử lý hết hạn; lưu HMAC + salt, có hạn, giới hạn thử và gửi lại; dịch vụ email cấu hình bằng env. → BR-OTP-* | FR-COM-04 | Chưa có kênh; chỉ thiết kế bảng |
| 4 | **Lưu trữ ảnh & hồ sơ** ở đâu (đĩa server, S3-compatible, dịch vụ khác)? | ✅ Đã trả lời | **Cloudinary**; Android tải trực tiếp bằng chữ ký Backend cấp; Backend xác minh + kiểm quyền + lưu URL/metadata; không lưu API Secret trong Android; giữ nguyên cột `*_url`. → BR-FILE-*; ADR-15 | Upload ảnh món/hồ sơ | Chỉ lưu URL trong DB |
| 5 | **Phí ship, thu nhập shipper, hoa hồng nền tảng**: công thức và con số? | ✅ Đã trả lời | MVP: phí giao **15.000đ cố định**; shipper **100%** phí giao; nền tảng thu **10%** trên tiền món; nhà hàng **90%**. Bảng cấu hình có phiên bản, Backend tự tính, snapshot vào đơn, không hardcode ở Android. → BR-PRC-*; ADR-18 | Tính tiền | Mặc định trong `system_settings` (15.000đ/3 km + 5.000đ/km; shipper 80%; chưa có hoa hồng) |
| 6 | **Cho phép dùng FCM** để báo khi app bị đóng? | ✅ Đã trả lời | **Cấm Firebase tuyệt đối** (mọi dịch vụ). Khi app mở: TCP; nền/đóng: không mặc định có thông báo tức thời; mở lại: đồng bộ REST. → BR-NTF-*; ADR-16 | R-03 | Không dùng |
| 7 | **Admin trên Android hay web?** | ✅ Đã trả lời | **Admin là ứng dụng Android riêng** (Flutter), RBAC 3 vai trò: SUPER_ADMIN, ADMIN_OPERATIONS, ADMIN_FINANCE. → BR-AUTH-12,13; ADR-22 | Phạm vi Phase 4 | Android theo đặc tả |
| 8 | Nhà hàng có được **hủy đơn sau khi xác nhận**? Chính sách **hoàn tiền khi giao thất bại**? | ✅ Đã trả lời | Nhà hàng hủy **trước khi chuẩn bị** (có lý do); sau khi chuẩn bị cần Admin. Giao thất bại: shipper ghi lý do, Admin quyết định giao lại/hủy. COD chưa thu không hoàn tiền; online có **quy trình hoàn tiền** theo dõi trạng thái. → BR-STA-03, BR-DLV-07..09, BR-RFD-* | Ma trận trạng thái | Được hủy ở `CONFIRMED`, không tự hoàn tiền khi thất bại |
| 9 | Shipper được **giao ghép nhiều đơn**? | ✅ Đã trả lời | Mỗi shipper **1 đơn hoạt động** (v1); nhận đơn mới sau khi **hoàn thành hoặc hủy/đóng chuyến hợp lệ**; DB mở rộng được giao ghép. → BR-DLV-04, 04a | Ràng buộc DB | Tối đa 1 |
| 10 | **Dịch vụ bản đồ/khoảng cách** (Google Maps/OSM) hay Haversine? | ✅ Đã trả lời | **OpenStreetMap** + **Haversine** (đường chim bay); OSRM tích hợp sau; **`MapService`** để thay nhà cung cấp; không hardcode tọa độ. → BR-MAP-*; ADR-23 | Phí ship, địa chỉ | Haversine |
| 11 | Mức Android tối thiểu (đề xuất API 26)? | ✅ Đã trả lời | **API 26 (Android 8.0)**. → NFR-09 | Gradle | API 26 |
| 12 | Source cũ (app Android đơn, skeleton Flutter): **giữ/lưu trữ/xóa**? | ✅ Đã trả lời | **Giữ lại** để tham khảo và lưu trữ; **không xóa**; không dùng làm nền tảng chính; xây **Monorepo Fealen mới**. (Chỉ sửa 2 dòng chữ: 1 ở README cũ, 1 comment trong mã, để loại đề xuất trái ràng buộc cấm.) → ADR-26 | Dọn workspace | Không đụng; xem [phase0](phase0-workspace-analysis.md) |

### 14.2 Câu hỏi phát sinh N1–N6

| # | Câu hỏi (nguyên văn) | Vì sao phát sinh | Giả định tạm thời trước đó | Trạng thái | Quyết định của chủ dự án |
|---|---|---|---|---|---|
| N1 | Xác nhận lại về FCM: câu trả lời ghi “KHÔNG ĐỒNG Ý sử dụng FCM để gửi Push khi app chạy nền hoặc đã đóng” và “FCM chỉ dùng để gửi thông báo, tuyệt đối không dùng Realtime Database/Firestore”. Có đúng là **v1 không dùng FCM cho bất kỳ mục đích nào** không? | Hai câu có thể hiểu: (a) không dùng FCM; (b) chỉ cho phép FCM ở vai trò gửi thông báo | (a): không dùng FCM | ✅ Đã trả lời | **Cấm Firebase dưới mọi hình thức** (Realtime Database, Firestore, FCM, Authentication, Storage, Analytics, mọi SDK); không WebSocket/Socket.IO; TCP thuần. Đã rà soát toàn bộ tài liệu và source, loại bỏ đề xuất; kiểm tự động. → BR-NTF-01 |
| N2 | **Email có bắt buộc khi đăng ký** (mọi vai trò) không? Có bắt buộc **xác minh email** trước khi dùng ứng dụng không? | Quên mật khẩu qua OTP Email cần mọi tài khoản có email; DB hiện cho phép `email NULL` | Backend bắt buộc email khi đăng ký; xác minh email là tùy chọn | ✅ Đã trả lời | **Email bắt buộc khi đăng ký; phải xác minh email trước khi đặt hàng**; OTP email cho xác minh email, quên mật khẩu và các xác thực cần thiết (có hạn, giới hạn thử/gửi lại). → BR-AUTH-14, BR-OTP-11 |
| N3 | Vì không có FCM, khi **nhà hàng hoặc shipper không mở app** thì đơn xử lý thế nào: (a) vẫn tự hủy sau timeout; (b) chỉ cho khách đặt khi nhà hàng đang “trực”; (c) khác? | App đóng ⇒ không nhận được báo đơn/lời mời | (a) tự hủy sau timeout (10 phút xác nhận, 60 giây lời mời shipper) | ✅ Đã trả lời | **Chỉ đặt ở nhà hàng đang mở cửa và đang nhận đơn**; **5 phút** để xác nhận (cấu hình được); hết hạn Backend tự xử lý (`EXPIRED`), hoàn tiền nếu đã thanh toán online, thông báo khách và nhà hàng. → BR-RST-05, BR-STA-09 |
| N4 | Tải file: app **tải trực tiếp lên Cloudinary/Object Storage bằng chữ ký do Backend cấp** (đề xuất) hay gửi file qua Backend? Sau khi có MediaService, có **bỏ các cột `*_url` cũ** và chỉ giữ `*_asset_id` không? | Ảnh hưởng thiết kế upload và giai đoạn chuyển tiếp 2 cột | Tải trực tiếp; giữ cả hai cột trong giai đoạn chuyển tiếp | ✅ Đã trả lời | **Cloudinary**, Android tải trực tiếp bằng chữ ký Backend cấp (có thời hạn); Backend xác minh, kiểm quyền sở hữu và loại tài nguyên, lưu URL + metadata; giữ các cột `*_url` chưa có kế hoạch migration. → BR-FILE-02..10 |
| N5 | Chuyến **giao thất bại (`FAILED`)** có được tính là kết thúc chuyến để shipper nhận đơn tiếp không? (Bạn đã nêu “hoàn thành hoặc hủy đơn hợp lệ”) | `FAILED` không nằm trong hai trường hợp đó | Có, `FAILED` cũng trả ô | ✅ Đã trả lời | Giao thất bại **không tự hoàn tất**: shipper ghi lý do ⇒ lưu lịch sử ⇒ Admin quyết định giao lại/kết thúc ⇒ chỉ khi chuyến đóng hợp lệ shipper mới nhận đơn mới; hỗ trợ nhiều lần giao lại. → BR-DLV-07..10 |
| N6 | **Admin có cần phân cấp** (ví dụ siêu quản trị / vận hành / hỗ trợ) không, và **tài khoản Admin đầu tiên** tạo bằng cách nào (script vận hành)? | “RBAC riêng” chưa nói mức chi tiết | Một role `ADMIN` duy nhất; tạo bằng script/seed vận hành | ✅ Đã trả lời | **RBAC**: SUPER_ADMIN (toàn quyền), ADMIN_OPERATIONS (đơn, nhà hàng, shipper, giao hàng), ADMIN_FINANCE (thanh toán, hoàn tiền, báo cáo tài chính); SUPER_ADMIN đầu tiên tạo bằng CLI/seed bảo mật; không đăng ký Admin công khai. → BR-AUTH-13, 13a; [ma trận](../requirements/admin-rbac-matrix.md) |

### 14.3 Giả định còn lại cần xác nhận

Danh sách đầy đủ (kèm tác động nếu sai) ở [decision-log.md §6](../requirements/decision-log.md#6-giả-định-còn-lại-cần-xác-nhận). Các giả định lớn nhất: chi phí giảm giá do nền tảng chịu; hoàn tiền xử lý thủ công mặc định; danh mục hệ thống + riêng nhà hàng; shipper không có đền bù chuyến thất bại; chưa có quyết toán/chi trả; giới hạn 2 lần giao; thời hạn lời phân công 60 giây; Admin ops được tạo yêu cầu hoàn tiền; thao tác hoàn tiền yêu cầu OTP; foreground service cho chế độ trực.

