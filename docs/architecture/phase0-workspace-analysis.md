# PHASE 0 – Phân tích workspace & môi trường

> **Cập nhật 29/12/2026:** ứng dụng Android đổi sang **Flutter (Dart)** theo yêu cầu của giảng viên. Báo cáo dưới đây là khảo sát tại thời điểm Phase 0; các nhận định yêu cầu Kotlin + Compose không còn hiệu lực.

Ngày: 10/12/2026 · Phương pháp: đọc trực tiếp source, chạy lệnh kiểm tra, thử nạp schema gốc vào MySQL 8 thật. Mọi con số dưới đây là kết quả **đo/chạy**, không phải suy đoán.

**Nguyên tắc đã tuân thủ:** không xóa, không sửa, không di chuyển bất kỳ source cũ nào. Toàn bộ sản phẩm Phase 1 nằm ở thư mục mới `fealen/`.

## 1. Hiện trạng workspace

| Mục | Nội dung đo được | Nhận định |
|---|---|---|
| `FealenDelivery/` | App Android **một module** (Kotlin 2.0.21, Compose, Hilt, Retrofit, DataStore, Coil, Google Maps Compose), 58 file `.kt`, ~3.250 dòng, chỉ có `src/main` (**không có test**). Không có `.git`. | Bản dựng ban đầu cho luồng Customer + một màn Shipper. **Chưa biên dịch được ở đây** (không có Android SDK/Gradle) ⇒ không thể khẳng định nó chạy. |
| `FealenDelivery.zip` | Bản nén của `FealenDelivery/` – đã `diff`: **trùng hoàn toàn**. | Dư thừa, không có thông tin mới. |
| `fealen_delivery/` | Skeleton **Flutter** (15 file, `flutter` SDK ≥ 3.3). | **Ngoài công nghệ đã chốt** (Android phải là Kotlin + Compose). Không tái sử dụng. |
| `/mnt/user-data/outputs/README.md` | Giống hệt `FealenDelivery/README.md`. | Tài liệu của app cũ. |
| `/mnt/user-data/uploads/fealen_schema_mysql.sql` | Schema MySQL gốc do bạn cung cấp: 23 bảng, 16 KB. | **Dùng làm nền tham chiếu** cho Phase 1 – xem §4. |

## 2. Môi trường phát triển

| Công cụ | Trạng thái | Hệ quả |
|---|---|---|
| Dart SDK / Flutter | ❌ Không có | Chưa thể chạy/biên dịch Backend Dart ở môi trường này |
| `pub.dev`, kho Dart SDK | ❌ Không truy cập được (HTTP 000) | **Không thể xác minh package Dart** (Dart Frog, driver MySQL, JWT, hash mật khẩu) – xem rủi ro R-01/R-02 |
| Android SDK, Gradle, `kotlinc`, `javac`, `adb` | ❌ Không có (chỉ có JRE 21) | Chưa thể build/chạy Android ở môi trường này |
| Docker | ❌ Không có | `docker-compose.yml` **chưa chạy thử được** ở đây (xem §6) |
| MySQL | ⚠ Ban đầu không có ⇒ **tôi đã cài MySQL 8.0.46 (apt)** để kiểm thử thật | Toàn bộ DB Phase 1 được kiểm thử trên MySQL 8.0.46 thật |
| Python 3.12, Node 22, Git | ✅ | Dùng cho script sinh tài liệu, test DB, kiểm tra Mermaid |

**Kết luận:** Phase 1 (kiến trúc + DB) kiểm chứng được đầy đủ; Phase 2+ cần máy có Dart SDK và Android Studio. Đây là ràng buộc của môi trường phân tích, không phải của dự án.

## 3. Đánh giá source Android cũ – tái sử dụng hay xây mới

### 3.1 Có thể tái sử dụng (sau khi rà soát, đưa vào module dùng chung ở Phase 3)

| Thành phần cũ | Đánh giá | Đích |
|---|---|---|
| `core/network/TokenAuthenticator` | Đúng hướng: giới hạn 2 lần thử, đồng bộ để tránh làm mới trùng, chỉ đăng xuất khi refresh bị từ chối (400/401), giữ phiên khi lỗi mạng. Cần: **unit test**, thích ứng refresh rotation + phát hiện tái sử dụng (BR-AUTH-05). | `core:network` |
| `core/network/AuthInterceptor`, `core/storage/TokenStore` (DataStore) | Phù hợp công nghệ bắt buộc. Cần mã hóa token at-rest (ví dụ Keystore) ⚠ cân nhắc. | `core:network`, `core:datastore` |
| `core/common` (`Resource`, `UiState`, `BigDecimalSerializer`, `Formatters`) | Tiền dạng `BigDecimal` khớp `DECIMAL`; đáng giữ. | `core:common` |
| `domain/model` `OrderStatus`, `DeliveryStatus` | **Khớp 100% enum của schema mới** (9 trạng thái đơn, 8 trạng thái giao hàng) và có `UNKNOWN` dự phòng – thực hành tốt. | `core:model` |
| `core/ui` theme/components | Dùng được làm điểm xuất phát; cần chuẩn hóa thành Design System dùng chung cho 4 app. | `core:designsystem` |
| `PlaceOrderRequest(addressId, paymentMethod, note)` | **Không gửi số tiền** – đúng nguyên tắc “không tin giá từ Android” (BR-ORD-01). Cần thêm `couponCode` và header `Idempotency-Key`. | Tham chiếu hợp đồng API |

### 3.2 Phải xây mới hoặc làm lại

| Vấn đề | Chi tiết | Hướng xử lý |
|---|---|---|
| Một module duy nhất | Đặc tả yêu cầu 4 ứng dụng + module dùng chung | Gradle multi-module ([project-structure.md](project-structure.md)) |
| **Không có Room** | Đặc tả bắt buộc Room (cache offline) | Thêm `core:database` |
| **Không có TCP Socket** | Theo dõi đơn đang **polling 5 giây** (`TrackingViewModel`); chữ “WebSocket” chỉ nằm trong **comment**, không có code WebSocket | `core:socket` (SocketManager, framing, heartbeat, reconnect) ở Phase 5 |
| Hợp đồng API khác thiết kế mới | API cũ: trả **danh sách trần, không phân trang**; không `/api/v1` trong đường dẫn; một endpoint `shipper/deliveries/{orderId}/status` chung; `orders/{id}/tracking`. Thiết kế mới: phân trang + lọc + sắp xếp, `/api/v1`, endpoint theo hành động, `Idempotency-Key`. | Sinh lại DTO từ OpenAPI của Backend (Phase 2) |
| Phụ thuộc vị trí | Google Maps Compose + `MAPS_API_KEY` + `LocationForegroundService`. **Quyết định 14/12/2026: dùng OpenStreetMap** (không Google Maps); theo dõi vị trí shipper **ngoài phạm vi v1** (xem [FR §8](../requirements/functional-requirements.md)). | Thay bằng thành phần hiển thị OSM ở Phase 4; bảng DB vị trí có sẵn dạng tùy chọn |
| Phiên bản thư viện | AGP 8.7.3, Kotlin 2.0.21, Compose BOM 2024.12.01 – đã cũ so với thời điểm hiện tại. Không thể xác minh bản mới nhất ở đây (Maven không truy cập được). | Cập nhật khi tạo project ở Phase 3, kiểm tra trên máy có mạng |
| Không có test | – | Đưa test vào quy trình từ Phase 3 |

### 3.3 Skeleton Flutter (`fealen_delivery/`)

Không thuộc công nghệ đã chốt cho Android và không phục vụ Backend Dart. **Khuyến nghị:** giữ nguyên cho tới khi bạn quyết định; nếu không cần, lưu trữ vào `legacy/` (việc này cần bạn đồng ý, tôi không tự làm).

## 4. Đánh giá schema gốc `fealen_schema_mysql.sql`

Đã nạp vào MySQL 8.0.46: **nạp được** (23 bảng). So với yêu cầu của bạn:

### 4.1 Thiếu bảng bắt buộc (7/27)

`restaurant_documents`, `delivery_status_history`, `payment_methods`, `coupons`, `coupon_usages`, `notifications`, `activity_logs`.

### 4.2 Lỗ hổng toàn vẹn dữ liệu – **đã chứng minh bằng INSERT thật**

Schema gốc chấp nhận **cả 6** dữ liệu sai sau (kiểm chứng trong phiên làm việc; schema mới đã chặn tất cả và có test tương ứng):

| # | Dữ liệu sai được schema gốc chấp nhận | Hậu quả nghiệp vụ | Cách sửa ở schema mới |
|---|---|---|---|
| 1 | 2 địa chỉ “mặc định” cho 1 user | Chọn sai địa chỉ giao | Cột sinh tự động + `UNIQUE` (`uk_user_addresses_default`) |
| 2 | `total_amount ≠ subtotal + phí − giảm` | Sai tiền | `CHECK chk_orders_total` + bất biến tiền bằng trigger |
| 3 | `line_total ≠ unit_price × quantity` | Sai tiền | `CHECK chk_order_items_values` |
| 4 | 2 `payments` cho 1 đơn | Thu tiền trùng | `UNIQUE uk_payments_order` + trigger khớp số tiền |
| 5 | 2 đánh giá “cấp đơn” trùng nhau (`food_id` NULL không tham gia UNIQUE) | Điểm bị bơm | Tách `reviews` (1/đơn) và `review_items` |
| 6 | Đơn `DELIVERED` không có bản ghi giao hàng/shipper | Dữ liệu mâu thuẫn | Trigger `trg_orders_bu_guard` |

### 4.3 Khác

Không có `deleted_at` (xóa mềm) · khóa ngoại shipper không đặt tên và không có hành động rõ ràng · không có refresh-token rotation/family · không có bảng token quên mật khẩu · không có cơ chế idempotency (tạo đơn, callback thanh toán) · không có outbox cho realtime · không có phân công/từ chối của shipper · không có thu nhập shipper · máy trạng thái đơn chỉ là `ENUM` (không chặn nhảy trạng thái) · không có chốt chặn “xóa cứng đơn”.

**Kết quả Phase 1:** 23 → **38 bảng**, 5 view, 16 trigger, 64 khóa ngoại, 31 CHECK (sau migration 009 theo quyết định ngày 11/12/2026: **39 bảng**, 23 trigger, 73 khóa ngoại, 40 CHECK); chi tiết ở [database-design.md](../database/database-design.md).

## 5. Phần nào tái sử dụng – phần nào xây mới (tóm tắt)

| Hạng mục | Quyết định |
|---|---|
| Schema DB | **Kế thừa ý tưởng, thiết kế lại** (giữ cấu trúc nhóm bảng/tên cột phù hợp; sửa lỗ hổng; bổ sung bảng thiếu) |
| Android – nền tảng (network/token/common/domain enum/theme) | **Tái sử dụng có chọn lọc**, đưa vào module dùng chung ở Phase 3 |
| Android – màn hình, navigation, DTO, polling | **Xây mới** theo kiến trúc đa module và API mới |
| Backend | **Xây mới hoàn toàn** (chưa có) |
| TCP Socket | **Xây mới hoàn toàn** (chưa có) |
| Flutter skeleton | **Không dùng** |

## 6. Giới hạn của việc kiểm chứng ở Phase 1 (nói thẳng)

- `docker-compose.yml` **chưa chạy thử** vì môi trường không có Docker. Tôi đã kiểm chứng **cùng các tham số máy chủ MySQL** (UTC, utf8mb4, collation) bằng cách khởi chạy `mysqld` trực tiếp với các cờ đó và chạy toàn bộ migration + test. Bạn nên chạy `docker compose up -d` ở máy của mình và báo lại nếu có lỗi.
- Bộ test chạy trên **MySQL 8.0.46 (bản Ubuntu)**. Image `mysql:8.0` trên Docker Hub có thể khác phiên bản vá nhỏ; không kỳ vọng khác biệt nhưng chưa kiểm chứng.
- Không có số liệu hiệu năng thực tế (dữ liệu demo chỉ vài dòng).

## 7. Rà soát Firebase/WebSocket (14/12/2026)

Chủ dự án yêu cầu **cấm tuyệt đối mọi dịch vụ và SDK Firebase** (và không WebSocket/Socket.IO) và rà soát toàn bộ tài liệu/source. Kết quả:

| Nơi quét | Kết quả | Xử lý |
|---|---|---|
| `FealenDelivery/` (Android cũ): Gradle, mã Kotlin, `google-services.json` | **Không có dependency, plugin hay file cấu hình Firebase** | Không cần gỡ |
| `FealenDelivery/README.md` | 1 dòng **đề xuất** thông báo đẩy bằng dịch vụ Firebase (chưa có mã) | Đã thay bằng “thông báo realtime qua TCP Socket thuần khi app đang mở (KHÔNG dùng Firebase/FCM)” |
| `FealenDelivery/.../feature/tracking/TrackingViewModel.kt` | 1 dòng **comment** gợi ý chuyển sang WebSocket/SSE (mã chạy thật là polling 5 giây) | Đã thay bằng “dùng TCP Socket thuần (KHÔNG dùng WebSocket/Firebase)”; chỉ đổi chữ trong comment, không đổi logic |
| `fealen_delivery/` (Flutter) | Không có (đã kiểm trước khi môi trường bị đặt lại; bản sao trong sandbox sau đó không còn) | – |
| Repo mới `fealen/` | Các đề xuất/câu hỏi về Firebase trong tài liệu | Đã viết lại thành **ràng buộc cấm**; `database/scripts/check_no_firebase.py` kiểm tự động (chạy trong `verify_all.sh`) |

**Hai dòng chữ trên là toàn bộ thay đổi đối với source cũ**; bản zip gốc giữ nguyên để đối chiếu. Quyết định B7: source cũ **giữ lại để tham khảo và lưu trữ, không xóa, không dùng làm nền tảng chính**; xây Monorepo Fealen mới.
