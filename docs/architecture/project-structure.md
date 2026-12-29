# Cấu trúc dự án (Monorepo) – Fealen Delivery

Phiên bản: 1.0 (Phase 1). Cấu trúc dưới đây dựa trên cấu trúc định hướng của chủ dự án, **có điều chỉnh** ở những chỗ ghi “⟲” kèm lý do.

> **Trạng thái:** `database/`, `docs/`, `docker-compose.yml`, `.env.example` đã được hiện thực (Phase 1). `backend/` và `android/` hiện chỉ có thư mục giữ chỗ; nội dung chi tiết bên dưới là **thiết kế** cho Phase 2–4.

## 1. Cây thư mục tổng thể

```
fealen/
├── README.md
├── docker-compose.yml                 ✅ MySQL 8 (UTC, utf8mb4)
├── .env.example                       ✅ giá trị giả; .env thật KHÔNG commit
├── .gitignore                         ✅
│
├── database/                          ✅ Phase 1
│   ├── migrations/                    001..008_*.sql (chỉ thêm file mới, không sửa file đã áp dụng)
│   ├── seeds/                         001_reference.sql (production-safe) · 002_demo.sql (chỉ dev)
│   ├── scripts/                       migrate · seed · reset_db · backup · restore · build_schema · generate_docs
│   ├── tests/                         test_schema.py (275 kiểm tra) · test_concurrency.py (14 kiểm tra đa luồng)
│   ├── erd/                           fealen-overview.mmd (sinh tự động)
│   ├── backups/                       (gitignored) nơi backup.sh ghi file
│   └── schema.sql                     tự sinh từ migrations/ – cài mới bằng 1 lệnh
│
├── docs/                              ✅ Phase 1
│   ├── architecture/                  system-overview · project-structure · phase0-workspace-analysis
│   ├── database/                      erd · data-dictionary · database-design · setup-guide · schema.sql · seed.sql
│   ├── requirements/                  functional-requirements · business-rules · order-status-matrix
│   ├── api/                           (Phase 2) OpenAPI + tài liệu từng endpoint
│   └── socket/                        (Phase 5) đặc tả giao thức TCP
│
├── backend/                           📐 Phase 2 (Dart + Dart Frog)
│   ├── pubspec.yaml
│   ├── .env.example                   ⟲ dùng .env.example ở gốc (một nơi cấu hình) – xem §5
│   ├── routes/                        định tuyến theo file của Dart Frog
│   │   ├── _middleware.dart           request-id, logging, lỗi thống nhất, CORS
│   │   └── api/v1/
│   │       ├── auth/ users/ restaurants/ categories/ foods/ favorites/
│   │       ├── carts/ orders/ deliveries/ payments/ reviews/ admin/
│   │       └── payments/webhooks/     callback cổng thanh toán (không dùng JWT, dùng chữ ký)
│   ├── lib/
│   │   ├── config/                    đọc .env, kiểm tra cấu hình bắt buộc khi khởi động
│   │   ├── core/                      lỗi, Result, đồng hồ (Clock), JWT, băm mật khẩu, rate limit, logging
│   │   │   ├── email/                 EmailSender (interface) + SMTP/API cấu hình bằng env, mẫu email OTP tiếng Việt
│   │   │   └── storage/               StorageProvider (interface) + Cloudinary: ký tải lên, xác minh kết quả, URL ký
│   │   ├── services/                  ⟲ MỚI: lớp trừu tượng (xem service-abstractions.md)
│   │   │   ├── payment/               PaymentProvider + COD (MoMo/PayOS chỉ thêm khi có credentials), RefundService, webhook
│   │   │   ├── notification/          NotificationService + kênh IN_APP, TCP, EMAIL (KHÔNG Firebase)
│   │   │   ├── map/                   MapService (Haversine; OSRM sau này)
│   │   │   ├── dispatch/              DispatchStrategy (MANUAL_ADMIN; tự động sau này)
│   │   │   └── fees/                  FeeCalculator theo formula_code
│   │   ├── common/                    phân trang, envelope phản hồi, validator dùng chung
│   │   ├── database/                  pool kết nối, TransactionRunner, ánh xạ mã lỗi trigger → lỗi nghiệp vụ
│   │   ├── modules/                   auth (gồm OTP) users restaurants categories foods carts favorites media
│   │   │   └── <module>/              orders deliveries payments reviews notifications admin
│   │   │       ├── <m>_dto.dart           request/response + validate
│   │   │       ├── <m>_repository.dart    interface + triển khai MySQL (SQL tham số hóa)
│   │   │       └── <m>_service.dart       nghiệp vụ + transaction
│   │   ├── jobs/                      ⟲ MỚI: job nền (hết hạn xác nhận/thanh toán/lời mời, quét outbox)
│   │   ├── socket/                    TCP server: frame_codec, connection_registry, auth, rooms, publisher
│   │   └── main.dart                  ⟲ xem ghi chú entrypoint bên dưới
│   └── test/                          unit/ · integration/ (cần MySQL) · socket/
│
└── mobile/                            📐 Phase 3–4 (Flutter)
    ├── pubspec.yaml                   khai báo workspace dùng chung
    ├── apps/                          customer/ restaurant/ shipper/ admin/  (4 ứng dụng mỏng)
    └── packages/                      code dùng chung (xem §3)
```

**Ghi chú entrypoint Backend (⟲, chưa xác minh):** sơ đồ gốc đặt `main.dart` trong `lib/`. Dart Frog thường dùng entrypoint tùy biến là `main.dart` ở **gốc** project `backend/` (để khởi chạy thêm `ServerSocket` cùng REST). Vì môi trường Phase 1 không có Dart SDK để kiểm chứng, vị trí chính xác sẽ được chốt ở spike đầu Phase 2 (rủi ro R-02). Logic thật vẫn nằm trong `lib/`; file entrypoint chỉ khởi tạo và nối các phần.

## 2. Điều chỉnh so với cấu trúc định hướng (⟲) và lý do

| Điều chỉnh | Lý do |
|---|---|
| Thêm `database/scripts`, `tests`, `erd`, `backups` | Vận hành DB (migrate, backup, restore) và kiểm thử DB là một phần của sản phẩm |
| `docs/database/schema.sql` & `seed.sql` là **bản sao sinh tự động** của `database/schema.sql` & `seeds/` | Giữ đúng danh sách tài liệu bạn yêu cầu mà không có hai nguồn sự thật: script `build_schema.sh` ghi cả hai nơi |
| Thêm `backend/lib/jobs/` | Cần job nền cho timeout/outbox (FR-SYS-07) |
| Thêm `backend/lib/database/` tách khỏi `modules/` | Cô lập driver MySQL để đổi được nếu spike R-01 yêu cầu |
| `mobile/packages/` | Dùng chung code giữa 4 app, đúng yêu cầu “tránh sao chép code” |
| `.env.example` đặt ở **gốc repo** | Docker Compose, script DB và Backend dùng chung một file cấu hình mẫu; `backend/.env.example` sẽ là liên kết/bản trích nếu cần |

## 3. Flutter: các package

```
mobile/
├── apps/
│   ├── customer/          com.fealen.customer   (router + màn hình riêng của khách)
│   ├── restaurant/        com.fealen.restaurant
│   ├── shipper/           com.fealen.shipper
│   └── admin/             com.fealen.admin
└── packages/
    ├── core_model/        entity dùng chung (Order, OrderStatus, Money...) – Dart thuần
    ├── core_common/       Result/UiState, định dạng tiền & giờ Việt Nam, validator
    ├── core_network/      retrofit + dio, interceptor JWT, tự làm mới token, ánh xạ lỗi API
    ├── core_database/     drift (cache offline: nhà hàng, món, giỏ, đơn gần đây)
    ├── core_storage/      flutter_secure_storage (token), shared_preferences (tùy chọn)
    ├── core_media/        chọn ảnh, nén, tải lên Cloudinary bằng chữ ký do Backend cấp
    ├── core_socket/       TCP client (dart:io): frame codec, heartbeat, reconnect, TLS
    ├── core_ui/           theme, widget dùng chung, chuỗi tiếng Việt
    ├── feature_auth/      đăng nhập, đăng ký, quên mật khẩu (cả 4 app)
    ├── feature_profile/   thông tin cá nhân
    ├── feature_notifications/  danh sách thông báo
    └── feature_order_tracking/ timeline đơn + sự kiện socket (Customer, Restaurant, Admin)
```

Tính năng riêng của từng app đặt trong `apps/<tên>/lib/features/`, cùng bố cục lớp bên dưới. Khi app thứ hai cần dùng thì chuyển sang `packages/`.

### 3.1 Bố cục Clean Architecture trong mỗi tính năng

```
<feature>/
├── domain/                 Dart thuần (không import Flutter, dio, drift)
│   ├── model/
│   ├── repository/         interface Repository
│   └── usecase/            một UseCase = một hành động nghiệp vụ
├── data/
│   ├── remote/             retrofit API + DTO (json_serializable) + mapper → domain
│   ├── local/              bảng/DAO drift + mapper
│   └── repository/         *RepositoryImpl (REST là chính, drift làm cache)
└── presentation/
    ├── view_model/         Notifier (Riverpod) giữ UiState, gọi UseCase
    └── view/               Widget, không chứa logic nghiệp vụ
```

### 3.2 Quy tắc phụ thuộc

```mermaid
flowchart TD
    APP["apps/* (4 ứng dụng)"] --> FEAT["packages/feature_*"]
    APP --> CORE
    FEAT --> CORE["packages/core_*"]
    P["presentation"] --> D["domain"]
    DATA["data"] --> D
    D -. "KHÔNG phụ thuộc" .-> DATA
    D -. "KHÔNG phụ thuộc" .-> P
```

- `domain` không import Flutter, dio, retrofit, drift.
- Widget không gọi Repository trực tiếp, luôn qua ViewModel → UseCase.
- Dependency injection bằng provider của Riverpod.
- Không hardcode URL/host/cổng: cấu hình qua `--dart-define` (debug trỏ `10.0.2.2` cho emulator; release trỏ domain thật).
- Mọi chuỗi giao diện bằng **tiếng Việt**, gom một nơi.
- Các package nêu trên là đề xuất, chưa chạy thử; kiểm tra phiên bản ở đầu Phase 3.

## 4. Backend: phân lớp & luồng một request

```
Request → routes/api/v1/... (handler MỎNG: parse + gọi service + trả response)
        → middleware: request-id · logging · xác thực JWT · RBAC · rate limit
        → <module>_dto: validate đầu vào
        → <module>_service: nghiệp vụ, mở TransactionRunner
        → <module>_repository: SQL tham số hóa
        → MySQL (ràng buộc + trigger là chốt chặn cuối)
        ← lỗi trigger (SQLSTATE 45000, vd ORDER_INVALID_STATUS_TRANSITION) được lớp database/ ánh xạ sang lỗi nghiệp vụ + HTTP status
```

Quy tắc: handler không chứa nghiệp vụ; service không viết SQL; repository không quyết định nghiệp vụ; **mọi SQL dùng tham số**; transaction chỉ mở ở service.

## 5. Cấu hình & bí mật

| Biến | Nơi dùng | Ghi chú |
|---|---|---|
| `DB_*`, `MYSQL_ROOT_PASSWORD` | Docker Compose, script DB, Backend | Giá trị mẫu giả trong `.env.example` |
| `JWT_SECRET`, TTL token | Backend | **Bắt buộc** đặt giá trị mạnh ở môi trường thật; Backend từ chối khởi động nếu còn giá trị mẫu (Phase 2) |
| `MOMO_*`, `PAYOS_*`, `PAYMENT_WEBHOOK_PUBLIC_BASE_URL` | Backend (PaymentService) | **Chỉ server**; mặc định `*_ENABLED=false`; Android không bao giờ chứa; chỉ dùng khi đã có credentials |
| `TCP_*`, `TLS_*` | Backend (TCP Server) | Cổng, đường dẫn chứng chỉ |
| `EMAIL_*`, `OTP_HMAC_SECRET` | Backend (EmailSender, OTP) | Nhà cung cấp email chọn bằng `EMAIL_PROVIDER`; **`OTP_HMAC_SECRET` chỉ ở server**, đặt giá trị mạnh khi lên môi trường thật |
| `STORAGE_PROVIDER`, `CLOUDINARY_*` | Backend (MediaService) | **API Secret chỉ ở server**; Android chỉ nhận chữ ký ngắn hạn và tải trực tiếp lên Cloudinary |
| `MAP_*`, `OSRM_BASE_URL` | Backend (MapService) | Mặc định chỉ Haversine (không cần cấu hình); OSRM chỉ khi tích hợp sau |
| `APP_ENV` | Script, Backend | `production` chặn nạp seed demo và `reset_db` |

`.env` thật nằm trong `.gitignore`. Không commit: `.env`, mật khẩu, JWT secret, khóa thanh toán, chứng chỉ riêng tư, file backup.

## 6. Quy ước

| Hạng mục | Quy ước |
|---|---|
| Đặt tên | Tên class/hàm/biến/bảng/cột bằng tiếng Anh; DB `snake_case`; Dart theo chuẩn ngôn ngữ; mã lỗi `UPPER_SNAKE_CASE` |
| Ngôn ngữ giao diện | Tiếng Việt; thông báo lỗi trả từ Backend là mã lỗi + thông điệp tiếng Việt |
| Thời gian | Truyền/lưu **UTC ISO-8601**; chỉ chuyển giờ VN khi hiển thị |
| Tiền | Chuỗi/số thập phân chính xác (`BigDecimal`/`Decimal`), không dùng `Double`/`float` |
| API | `/api/v1`, JSON, phân trang `page`+`pageSize` (mặc định 20, tối đa 100), lỗi thống nhất `{error:{code,message,details,requestId}}` |
| Migration | Chỉ **thêm** file mới `NNN_mota.sql`; không sửa file đã áp dụng (checksum chặn); sau khi thêm chạy `scripts/build_schema.sh` và `generate_docs.py` |
| Commit | Mỗi thay đổi schema đi kèm test trong `database/tests/` |
| Nhánh & CI (đề xuất) | `main` luôn xanh; PR bắt buộc chạy: test DB (MySQL service), `dart analyze/test`, `flutter analyze/test`. Workflow CI **chưa tạo** vì chưa thể chạy thử ở Phase 1 |

## 7. Xử lý source cũ (đã chốt 14/12/2026)

**Giữ lại để tham khảo và lưu trữ; không xóa; không dùng làm nền tảng chính; xây Monorepo Fealen mới.** Không di chuyển thư mục nào.

| Thư mục cũ | Hiện trạng |
|---|---|
| `FealenDelivery/` | Giữ nguyên làm **tham chiếu** (chỉ sửa 2 dòng chữ để loại bỏ đề xuất trái ràng buộc cấm: README và 1 comment, xem [phase0 §7](phase0-workspace-analysis.md)); chọn lọc **viết lại** các thành phần nền tảng vào `mobile/` ở Phase 3, không sao chép nguyên khối |
| `FealenDelivery.zip` / `FealenDelivery-Android.zip` | Bản gốc để đối chiếu |
| `fealen_delivery/` (Flutter) | Giữ nguyên, không dùng (bản sao trong sandbox phân tích đã mất khi môi trường bị đặt lại, xem decision-log) |
