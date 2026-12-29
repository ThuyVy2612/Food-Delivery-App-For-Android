# Fealen Delivery

Hệ thống giao đồ ăn gồm 4 nhóm người dùng: **Khách hàng · Nhà hàng · Shipper · Quản trị viên**.

| Thành phần | Công nghệ |
|---|---|
| Ứng dụng di động (4 app Android) | Flutter · Dart · MVVM + Clean Architecture · Riverpod · retrofit (Dart) + dio · drift · flutter_secure_storage · go_router · json_serializable |
| Backend | Dart · Dart Frog · MySQL 8 · JWT · OpenAPI |
| Realtime | **TCP Socket thuần** (`dart:io`), có framing, heartbeat, reconnect. **Không** WebSocket/Socket.IO. **CẤM FIREBASE dưới mọi hình thức** (Realtime Database, Firestore, FCM, Authentication, Storage, Analytics…) |
| Thanh toán | COD · MoMo · PayOS (QR ngân hàng). **Chưa có credentials sandbox ⇒ MoMo/PayOS đang TẮT, chưa tích hợp thật** |
| Ảnh/hồ sơ | Cloudinary (Android tải trực tiếp bằng chữ ký Backend cấp) · Bản đồ: OpenStreetMap + Haversine · Android minSdk 26 |

## Trạng thái dự án

| Giai đoạn | Nội dung | Trạng thái |
|---|---|:-:|
| Phase 0 | Phân tích workspace & môi trường | ✅ [báo cáo](docs/architecture/phase0-workspace-analysis.md) |
| **Phase 1 (+1.2)** | **Kiến trúc & Database MySQL**; đã cập nhật theo các quyết định của chủ dự án ngày 11/12 và 14/12/2026 ([nhật ký quyết định](docs/requirements/decision-log.md)) | ✅ **Hoàn thành và đã kiểm thử** (xem dưới) |
| Chuẩn bị Phase 2 | [Hồ sơ sẵn sàng Phase 2](docs/architecture/phase2-readiness.md) | ✅ Tài liệu; **chưa viết code Backend** |
| Phase 2 | Backend nền tảng (Dart Frog) | ⏳ Chưa bắt đầu – cần máy có Dart SDK |
| Phase 3–4 | Flutter core + 4 ứng dụng | ⏳ Chưa bắt đầu – cần Flutter SDK và Android SDK |
| Phase 5 | Giỏ hàng, đơn hàng, phân công, TCP realtime | ⏳ |
| Phase 6 | Thanh toán COD / MoMo sandbox / cổng ngân hàng | ⏳ |
| Phase 7–8 | Kiểm thử toàn diện, tài liệu | ⏳ |

> Hiện **chưa có** Backend, TCP Server và ứng dụng Android mới. Chỉ có tầng dữ liệu và tài liệu thiết kế. Source cũ (`FealenDelivery/`, `fealen_delivery/`) giữ nguyên ở ngoài thư mục này, chưa được kiểm chứng là chạy được.

### Đã kiểm chứng ở Phase 1 (trên MySQL 8.0.46)

- **49 bảng, 6 view, 43 trigger, 90 khóa ngoại, 58 CHECK** nạp sạch từ 14 migration.
- **275 kiểm tra ràng buộc** (`database/tests/test_schema.py`) và **14 kiểm tra đa luồng** (`test_concurrency.py`): đều đạt. Kiểm thử đột biến chứng minh test phát hiện được lỗi.
- Quy trình vận hành: migrate (có checksum), `schema.sql`, seed, backup → xóa DB → restore (khớp 100%), chạy bằng tài khoản ứng dụng hạn chế quyền.
- ERD và từ điển dữ liệu **sinh tự động từ DB**; mọi sơ đồ Mermaid qua parser chính thức.

### Chưa kiểm chứng (nói thẳng)

`docker-compose.yml` chưa chạy thử bằng Docker · chưa chạy trên image `mysql:8.0` của Docker Hub · các package Dart (driver MySQL, Dart Frog, JWT, băm mật khẩu) chưa xác minh vì môi trường phân tích không có Dart SDK/pub.dev · chưa có số đo hiệu năng trên phần cứng thật.

## Bắt đầu nhanh (database)

```bash
cp .env.example .env                       # đổi mật khẩu trong .env
docker compose up -d                       # MySQL 8 (UTC, utf8mb4) + schema + dữ liệu tham chiếu
database/scripts/seed.sh demo              # (dev) dữ liệu demo — tài khoản demo xem setup-guide
pip install mysql-connector-python
python3 database/tests/test_schema.py      # kỳ vọng: 275/275 PASS
```

Không dùng Docker, backup/restore, xử lý sự cố: **[docs/database/setup-guide.md](docs/database/setup-guide.md)**.

## Tài liệu

| Nhóm | Tài liệu |
|---|---|
| Yêu cầu | [Nhật ký quyết định & giả định](docs/requirements/decision-log.md) · [Phân quyền Admin](docs/requirements/admin-rbac-matrix.md) · [Trạng thái giao hàng](docs/requirements/delivery-status-matrix.md) · [thanh toán](docs/requirements/payment-status-matrix.md) · [hoàn tiền](docs/requirements/refund-status-matrix.md) · [Yêu cầu chức năng](docs/requirements/functional-requirements.md) · [Quy tắc nghiệp vụ](docs/requirements/business-rules.md) · [Ma trận trạng thái đơn](docs/requirements/order-status-matrix.md) |
| Kiến trúc | [Tổng quan hệ thống](docs/architecture/system-overview.md) · [Cấu trúc dự án](docs/architecture/project-structure.md) · [Phase 0](docs/architecture/phase0-workspace-analysis.md) · [Sẵn sàng Phase 2](docs/architecture/phase2-readiness.md) · [Payment Service](docs/architecture/payment-service.md) · [Các lớp dịch vụ](docs/architecture/service-abstractions.md) · Hướng dẫn: [sandbox thanh toán](docs/guides/payment-sandbox-registration.md), [Cloudinary](docs/guides/cloudinary-setup.md) |
| Database | [Thiết kế DB](docs/database/database-design.md) · [ERD](docs/database/erd.md) · [Từ điển dữ liệu](docs/database/data-dictionary.md) · [schema.sql](docs/database/schema.sql) · [seed.sql](docs/database/seed.sql) · [Hướng dẫn cài đặt](docs/database/setup-guide.md) |
| Sắp có | `docs/api/` (Phase 2) · `docs/socket/` (Phase 5) |

## Cấu trúc thư mục

```
fealen/
├── database/    migrations · seeds · scripts · tests · erd · schema.sql      ✅
├── docs/        architecture · database · requirements · api · socket        ✅ (api, socket: sau)
├── backend/     (Phase 2)
├── mobile/      (Phase 3–4, Flutter)
├── docker-compose.yml · .env.example · .gitignore
```

## Quyết định và giả định

**Mọi câu hỏi mở đã được trả lời** (12 câu gốc + N1–N6). Còn một số **giả định do tôi đặt ra** cần bạn xác nhận (ví dụ: chi phí giảm giá do nền tảng chịu, hoàn tiền xử lý thủ công mặc định): [decision-log.md §6](docs/requirements/decision-log.md#6-giả-định-còn-lại-cần-xác-nhận). Việc chặn Phase 6 duy nhất: **chưa có tài khoản sandbox MoMo/PayOS** ([hướng dẫn đăng ký](docs/guides/payment-sandbox-registration.md)).

## Bảo mật

Không commit `.env`, mật khẩu, JWT secret, khóa thanh toán, file backup. `.env.example` chỉ chứa giá trị giả. Khóa cổng thanh toán chỉ nằm ở server, **không bao giờ** ở ứng dụng Android. Tài khoản demo **chỉ dùng cho dev/test**.
