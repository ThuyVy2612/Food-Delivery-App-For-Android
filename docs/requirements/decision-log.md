# Nhật ký quyết định & đối chiếu – Fealen Delivery

Cập nhật: 14/12/2026 · Nguồn: chủ dự án xác nhận quyết định nghiệp vụ và công nghệ (đợt 1: 11/12/2026; đợt 2: 14/12/2026).

Tài liệu này ghi: (1) các quyết định đã chốt, (2) kết quả đối chiếu với Database, ERD, nghiệp vụ và kiến trúc, (3) những gì đã thay đổi, (4) kết quả rà soát Firebase, (5) trạng thái các câu hỏi, (6) **các giả định còn lại cần xác nhận**.

**Cam kết đã giữ:** không bỏ qua quyết định nào đã chốt; không đổi kiến trúc đã chốt (TCP Socket thuần, REST + MySQL là nguồn chính); **không xóa source cũ**; không triển khai thanh toán thật khi chưa có tài khoản sandbox; không chuyển TCP sang WebSocket; migration chỉ thêm hoặc thay ràng buộc và không xóa dữ liệu nghiệp vụ.

## 1. Quyết định đã chốt

### Đợt 1 (11/12/2026)

| ID | Quyết định | Phạm vi |
|---|---|---|
| D-01 | Mỗi shipper chỉ giao **1 đơn hoạt động**; hoàn thành/hủy hợp lệ mới nhận đơn tiếp; **DB phải mở rộng được giao nhiều đơn** | Giao hàng, DB |
| D-02 | **OTP qua Email**, Backend Dart tạo/gửi/xác thực/xử lý hết hạn; lưu an toàn, có hạn, giới hạn thử và gửi lại; email cấu hình qua env | Auth |
| D-03 | Ảnh/hồ sơ ở Cloudinary hoặc Object Storage; **MySQL chỉ lưu URL + metadata** | File |
| D-04 | Không dùng dịch vụ đẩy thông báo của bên thứ ba cho app nền/đóng; TCP khi app mở (nay được thay bằng D-13 chặt hơn) | Thông báo |
| D-05 | Admin là ứng dụng Android riêng (Flutter), chung Backend, RBAC riêng | Admin |

### Đợt 2 (14/12/2026)

| ID | Quyết định | Phạm vi |
|---|---|---|
| D-06 | **Cổng thanh toán:** MoMo (ví), PayOS (ngân hàng qua QR), COD. **Chưa có** tài khoản sandbox ⇒ hướng dẫn đăng ký + thiết kế Payment Service để tích hợp sau; **không giả lập, không tuyên bố đã hoạt động** | Thanh toán |
| D-07 | **Admin phân công shipper thủ công** (nhà hàng xác nhận → chờ phân công → Admin chọn → shipper xác nhận; từ chối/quá hạn → Admin phân công lại); thiết kế mở rộng tự động | Giao hàng |
| D-08 | **Phí giao 15.000đ cố định; shipper 100% phí giao; nền tảng 10% hoa hồng trên tiền món; nhà hàng 90%.** Cấu hình MVP, có bảng cấu hình, Backend tự tính, không hardcode ở Android, **snapshot tại thời điểm đặt**, đổi công thức được | Phí |
| D-09 | **Hủy/giao thất bại:** nhà hàng hủy **trước khi chuẩn bị** (có lý do); sau đó cần Admin. Shipper ghi lý do giao thất bại; Admin quyết định giao lại hoặc hủy. **COD chưa thu ⇒ không hoàn tiền**; online có **quy trình yêu cầu và theo dõi hoàn tiền**. Giao thất bại: shipper **trả lại đơn, chủ nhà hàng xác nhận** | Đơn, thanh toán |
| D-10 | **OpenStreetMap** + **Haversine**; OSRM sau này; không hardcode tọa độ; lớp **Map Service** thay được nhà cung cấp | Bản đồ |
| D-11 | **Android minSdk 26** | Android |
| D-12 | **Giữ lại source cũ** để tham khảo/lưu trữ, không xóa, không dùng làm nền tảng chính; xây **Monorepo Fealen mới** | Repo |
| D-13 | **CẤM FIREBASE dưới mọi hình thức** (Realtime DB, Firestore, FCM, Authentication, Storage, Analytics, mọi SDK); không WebSocket/Socket.IO; TCP thuần; Retrofit; Cloudinary/Object Storage độc lập Firebase. App mở: TCP; nền/đóng: **không mặc định có thông báo tức thời**; **Notification Service độc lập** mở rộng bằng push không phụ thuộc Firebase; mở lại app đồng bộ REST. **Rà soát và loại bỏ mọi đề xuất/dependency Firebase** | Kiến trúc |
| D-14 | **Email bắt buộc khi đăng ký; xác minh email trước khi đặt hàng;** OTP email cho xác minh email, quên mật khẩu, các xác thực cần thiết (có hạn, giới hạn thử/gửi lại) | Auth |
| D-15 | **Chỉ đặt hàng tại nhà hàng đang mở cửa và đang nhận đơn;** nhà hàng có **5 phút** (cấu hình được) để xác nhận; hết hạn Backend tự xử lý, hoàn tiền nếu đã thanh toán online, thông báo khách và nhà hàng | Đơn |
| D-16 | **Cloudinary;** Android tải trực tiếp bằng chữ ký Backend cấp (có thời hạn); Backend xác minh, kiểm quyền sở hữu và loại tài nguyên, lưu URL + metadata; không lưu API Secret trong Android; **giữ các cột URL hiện có** nếu chưa có kế hoạch migration rõ ràng | File |
| D-17 | **Giao thất bại không tự hoàn tất:** shipper ghi lý do, Backend lưu lịch sử, Admin quyết định giao lại/kết thúc, **chỉ khi chuyến đóng hợp lệ shipper mới nhận đơn mới;** hỗ trợ nhiều lần giao lại trong tương lai | Giao hàng |
| D-18 | **RBAC Admin:** SUPER_ADMIN (toàn quyền), ADMIN_OPERATIONS (đơn, nhà hàng, shipper, giao hàng), ADMIN_FINANCE (thanh toán, hoàn tiền, báo cáo tài chính); SUPER_ADMIN đầu tiên tạo bằng CLI/seed bảo mật; **không đăng ký Admin công khai** | RBAC |
| T-xx | Công nghệ: Flutter (Dart, đổi từ Kotlin ngày 29/12/2026 theo yêu cầu của giảng viên) · Dart + Dart Frog · MySQL 8 · REST (`retrofit` Dart) · TCP thuần · `drift` (thay Room) · MVVM + Clean · JWT + Refresh Token | Toàn hệ thống |

## 2. Đối chiếu với Database, ERD, nghiệp vụ

| Quyết định | Phát hiện khi đối chiếu | Xử lý | Kiểm chứng |
|---|---|---|---|
| D-06 | Có `BANK_GATEWAY` chung chung; MoMo đang `is_active=TRUE`; không chặn bật cổng chưa có credentials; thiếu chỗ lưu link/QR | Đổi `PAYOS`; **tắt mọi phương thức online**; thêm `credentials_verified_at` + `environment` và **CHECK chặn bật khi chưa xác minh**; thêm `payment_url/deeplink/qr_payload/expires_at`; tài liệu [payment-service.md](../architecture/payment-service.md) và [hướng dẫn sandbox](../guides/payment-sandbox-registration.md) | Test “không bật được khi chưa xác minh”, “không có phương thức online nào đang bật” |
| D-07 | Thiết kế cũ là hệ thống tự mời shipper lần lượt | Phân công thủ công: `WAITING_FOR_ASSIGNMENT`, `assigned_by_user_id`, `strategy`; ma trận cho phép `SYSTEM` để mở rộng; quyền `DELIVERY_ASSIGN` | Ma trận + test chuyển trạng thái, flow Admin |
| D-08 | Phí/thu nhập nằm ở `system_settings` (80% shipper, phí theo km), không có hoa hồng, không snapshot | `fee_configs` có phiên bản (bản ACTIVE bất biến); 9 cột snapshot ở `orders` + CHECK khớp tỷ lệ; view doanh thu nền tảng; **xóa 4 khóa phí khỏi `system_settings`** | Test phí/hoa hồng, snapshot bất biến, đổi cấu hình không đổi đơn cũ |
| D-09 | `DELIVERY_FAILED`/`FAILED` là trạng thái cuối; không có xác nhận nhận lại món; không có thực thể hoàn tiền; không có máy trạng thái thanh toán | `FAILED` giữ ô → `RETURNED` (nhà hàng/Admin xác nhận); `DELIVERY_FAILED` không còn cuối; **`payment_refunds`** + máy trạng thái + lịch sử + bộ đếm hạn mức; máy trạng thái thanh toán | Test quy trình giao thất bại, hoàn tiền, đa luồng C11 |
| D-10 | Thiết kế dùng Haversine nhưng chưa nêu OSM/MapService; app cũ dùng Google Maps | Thêm `distance_km/source` snapshot; BR-MAP; MapService; cập nhật Phase 0 | – |
| D-11 | NFR ghi API 26 là giả định | Chốt NFR-09 | – |
| D-12 | Tài liệu đề xuất lưu trữ/xóa source cũ | Giữ nguyên; chỉ sửa **2 dòng chữ** (1 trong README, 1 comment trong mã) để loại bỏ đề xuất trái ràng buộc cấm (mục 4) | `diff` với zip gốc |
| D-13 | 25 dòng nhắc Firebase trong tài liệu (nhiều chỗ ở dạng câu hỏi/đề xuất) | Viết lại thành ràng buộc cấm; tạo `check_no_firebase.py` chạy trong `verify_all.sh` | Script đạt (mục 4) |
| D-14 | `email` cho phép NULL; không chặn đặt hàng khi chưa xác minh | `users.email NOT NULL`; trigger `ORDER_REQUIRES_VERIFIED_EMAIL`; thêm mục đích OTP `EMAIL_CHANGE`, `SENSITIVE_ACTION` | Test email bắt buộc, cổng đặt hàng |
| D-15 | Không có “đang nhận đơn”; hết hạn dùng CANCELLED/SYSTEM; hạn 10 phút | `restaurants.is_accepting_orders` + trigger cổng đặt hàng; `EXPIRED`; `confirm_deadline_at`; mặc định 5 phút | Test cổng, EXPIRED, ma trận |
| D-16 | `media_assets` chưa ghi loại tài nguyên/xác minh | Migration 014: `verified_at`, `provider_resource_type`, `provider_delivery_type`, `upload_expires_at`…; CHECK Cloudinary phải xác minh mới READY, hồ sơ riêng tư không dùng kiểu công khai; **không xóa cột URL**, kế hoạch gỡ ở database-design §14 | Test media |
| D-17 | Giao lại không thể (mỗi đơn đúng 1 delivery) | `attempt_no`, tối đa 1 lần mở/đơn, giới hạn số lần (cấu hình, mặc định 2); nâng giới hạn không đổi schema | Test giao lại, giới hạn, nâng giới hạn |
| D-18 | Chỉ có role `ADMIN` chung | 3 vai trò + `permissions`/`role_permissions` (27 quyền); trigger chỉ Super Admin gán; bảo vệ Super Admin cuối bằng bộ đếm (MySQL cấm trigger khóa-đọc chính bảng đang sửa); [ma trận RBAC](admin-rbac-matrix.md) | Test RBAC, đa luồng C12 |

**ERD / từ điển dữ liệu / ma trận:** sinh lại từ DB thật (49 bảng, 90 FK); 4 ma trận trạng thái + ma trận RBAC tự sinh.

## 3. Những gì đã thay đổi

| Hạng mục | Thay đổi |
|---|---|
| Database | Migration **010–014** (mới); `seeds/001_reference.sql` viết lại (RBAC, PayOS, 4 máy trạng thái, tham số, cấu hình phí MVP); `seeds/002_demo.sql` cập nhật + đơn #6 hết hạn kèm hoàn tiền; `migrate.sh` tự nạp lại seed tham chiếu sau migration |
| Test | `test_schema.py` 149 → **275**; `test_concurrency.py` 12 → **14** (thêm hoàn tiền đồng thời, hai Super Admin gỡ quyền nhau); đột biến cho chốt chặn mới đều bị phát hiện |
| Tài liệu sinh tự động | ERD, từ điển dữ liệu, `schema.sql`, `seed.sql`, 4 ma trận trạng thái, ma trận RBAC |
| Tài liệu viết tay | `business-rules` (viết lại các mục 4–6B, 8A, 9A, 10) · `functional-requirements` · `system-overview` (ADR-17..26, R-11..14, §14) · `database-design` (§13, §14, T12–T15) · `project-structure` · `phase0` (§7) · `setup-guide` · `README` · `.env.example` · **mới:** payment-service, service-abstractions, payment-sandbox-registration, cloudinary-setup |
| Script | `check_no_firebase.py` (mới, trong `verify_all.sh`); `check_consistency.py` mở rộng |
| Không đổi | Kiến trúc nền; migrations 001–009; công nghệ; **source cũ** (trừ 2 dòng chữ: README và 1 comment) |

> **Sự cố môi trường (cần biết):** giữa lượt làm việc này, môi trường phân tích bị **đặt lại** và mất toàn bộ công việc chưa lưu của lượt (migration 010–014, seed, test, tài liệu). Tôi đã **dựng lại từ gói Phase 1.1** và chạy lại toàn bộ kiểm chứng trên bản dựng lại; mọi kết quả ở mục 8 là của bản dựng lại. Hệ quả thực tế: thư mục Flutter `fealen_delivery/` (không nằm trong gói nào ở `outputs`) **không còn trong sandbox phân tích** (không phải do xóa trong dự án của bạn; hãy giữ bản của bạn), còn Android cũ được dựng lại từ `FealenDelivery-Android.zip` gốc.

## 4. Rà soát Firebase

| Nơi quét | Kết quả |
|---|---|
| Source Android cũ (Gradle, Kotlin, `google-services.json`) | **Không có dependency/plugin/cấu hình Firebase** |
| `FealenDelivery/README.md` | 1 dòng đề xuất thông báo đẩy bằng dịch vụ Firebase ⇒ **đã thay** bằng thông báo TCP khi app mở (KHÔNG dùng Firebase/FCM) |
| `FealenDelivery/.../TrackingViewModel.kt` | 1 dòng **comment** gợi ý “chuyển sang WebSocket/SSE” (trái ràng buộc cấm WebSocket; mã chạy thật là polling 5 giây) ⇒ **đã thay** bằng “dùng TCP Socket thuần (KHÔNG dùng WebSocket/Firebase)”. Chỉ đổi chữ trong comment, không đổi logic |
| Skeleton Flutter | Không có (đã kiểm trước khi môi trường bị đặt lại; bản sao trong sandbox sau đó không còn) |
| Repo mới (tài liệu, SQL, script, cấu hình) | Mọi nhắc tới Firebase chỉ còn ở dạng **ràng buộc cấm**; không có đề xuất, dependency hay cấu hình; kiểm bằng `check_no_firebase.py` (có test âm: dependency/import Firebase thật bị bắt) |
| Hai thay đổi chữ ở source cũ | Là **toàn bộ** thay đổi đối với source cũ; `diff` với zip gốc chỉ khác đúng 2 file này |

## 5. Trạng thái các câu hỏi

**12/12 câu hỏi gốc và 6/6 câu N1–N6 đã được trả lời.** Nội dung nguyên văn từng câu và quyết định tương ứng: [system-overview.md §14](../architecture/system-overview.md#14-câu-hỏi-mở-cần-chủ-dự-án-quyết-định). Không còn câu hỏi chưa được trả lời.

## 6. Giả định còn lại cần xác nhận

Đây không phải câu hỏi chặn tiến độ: tôi đã chọn giá trị mặc định hợp lý, đánh dấu ⚠ trong tài liệu, và đổi được bằng cấu hình hoặc migration nhỏ. Xếp theo mức ảnh hưởng tài chính/nghiệp vụ.

| # | Giả định | Nơi áp dụng | Nếu sai |
|---|---|---|---|
| A1 | **Chi phí mã giảm giá do nền tảng chịu**; hoa hồng 10% và tiền nhà hàng 90% tính trên tiền món **trước** giảm giá | BR-PRC-07, BR-CPN-06 | Đổi công thức `FeeCalculator` (bản `formula_code` mới), không đổi schema |
| A2 | **Hoàn tiền MoMo/PayOS mặc định xử lý thủ công** (kế toán chuyển khoản, ghi mã giao dịch) vì chưa xác minh API hoàn tiền | BR-RFD-05, `refund_mode` | Bật `GATEWAY_API` sau khi xác minh cổng hỗ trợ |
| A3 | Yêu cầu hoàn do **hệ thống tạo được tự duyệt** (`refund.auto_approve_system=true`); yêu cầu khác cần ADMIN_FINANCE/SUPER_ADMIN duyệt | BR-RFD-04 | Đổi tham số |
| A4 | Phân bổ 27 quyền cho 3 vai trò (ví dụ khuyến mãi, danh mục, kiểm duyệt đánh giá thuộc OPERATIONS; đổi cấu hình phí, tham số hệ thống, bật cổng thanh toán, nhật ký chỉ SUPER_ADMIN; OPERATIONS có `REFUND_REQUEST` nhưng không duyệt/xử lý) | [admin-rbac-matrix.md](admin-rbac-matrix.md) | Sửa seed `role_permissions` |
| A5 | **“Chờ phân công” là trạng thái của lần giao**, không phải trạng thái đơn; nhà hàng vẫn chuẩn bị song song; khách thấy “Đang tìm shipper” do Backend ghép từ trạng thái giao hàng | BR-DLV-01 | Thêm trạng thái đơn (migration enum) |
| A6 | Đơn online **không thanh toán kịp hạn** cũng chuyển `EXPIRED` | BR-PAY-04 | Đổi sang `CANCELLED` + thêm chuyển trạng thái |
| A7 | **Chuyến thất bại không có thu nhập** cho shipper; chưa mô hình hóa đền bù | BR-PRC-09 | Thêm quy tắc/ cột đền bù |
| A8 | Đơn giao thất bại bị kết thúc: nếu đã thanh toán online thì **hoàn tiền** (mặc định toàn bộ, ADMIN_FINANCE quyết định số tiền); COD chưa thu thì không | BR-DLV-09, BR-RFD-02 | Đổi chính sách |
| A9 | Tối đa **2 lần giao** mỗi đơn (1 lần đầu + 1 giao lại); DB hỗ trợ tới 10 | `delivery.max_attempts_per_order` | Đổi tham số |
| A10 | Thời hạn shipper xác nhận lời phân công **60 giây** (giá trị cũ giữ nguyên; với phân công thủ công có thể cần dài hơn) | `assignment.offer_timeout_seconds` | Đổi tham số |
| A11 | **Admin được đóng chuyến thay nhà hàng** (xác nhận nhận lại món) khi nhà hàng không xác nhận được | BR-DLV-08 | Bỏ quyền ADMIN ở `FAILED→RETURNED` |
| A12 | Nhà hàng mới được duyệt **mặc định chưa nhận đơn** cho tới khi chủ nhà hàng bật; nhà hàng ACTIVE hiện có **được giữ nhận đơn** khi nâng cấp | BR-RST-05, migration 012 | Đổi mặc định |
| A13 | Duyệt/xử lý hoàn tiền yêu cầu **xác thực lại bằng OTP email** (`SENSITIVE_ACTION`) | BR-RFD-09 | Bỏ bước OTP |
| A14 | **Danh mục:** hệ thống (Admin) + riêng nhà hàng (từ Phase 1, chưa được xác nhận rõ) | ADR-08 | Bỏ `categories.restaurant_id` |
| A15 | **Chưa thiết kế quyết toán/chi trả** cho nhà hàng và shipper cũng như đối soát tiền mặt COD; v1 chỉ lưu snapshot số tiền | BR-PRC-10 | Thiết kế module settlement (Phase sau) |
| A16 | Chế độ “đang trực” bằng **foreground service** khả thi theo chính sách Android/Google Play (**chưa xác minh**) | BR-NTF-05, R-09 | Điều chỉnh trải nghiệm “trực” |
| A17 | Chi tiết các cổng và dịch vụ **chưa xác minh**: chữ ký webhook MoMo/PayOS, mã đơn số của PayOS, API hoàn tiền, tên loại tài nguyên Cloudinary, chính sách tile/geocoding OSM | R-11, R-12, R-13 | Đối chiếu tài liệu chính thức khi tích hợp |
| A18 | Haversine đủ cho giới hạn 15 km và snapshot; phí v1 cố định nên không phụ thuộc khoảng cách | BR-MAP-04 | Thêm OSRM/phí theo km |
| A19 | Giá trị mặc định đề xuất: OTP 6 số/5 phút/5 lần thử/60 giây/5 lần mỗi giờ; ảnh ≤ 5 MiB, hồ sơ ≤ 10 MiB; hạn thanh toán 15 phút; chữ ký tải lên 300 giây | `system_settings` | Đổi tham số |
| A20 | **SUPER_ADMIN đầu tiên** tạo bằng lệnh CLI của Backend (sẽ viết ở Phase 2); mật khẩu nhập lúc chạy, không lưu trong repo | BR-AUTH-13a | – |
| A21 | Khi nâng cấp, vai trò `ADMIN` cũ được **đổi tên thành SUPER_ADMIN** (giữ nguyên `id`) nên mọi Admin cũ thành Super Admin | migration 010 | Hạ quyền từng tài khoản sau nâng cấp |
| A22 | Giá trị OTP `PHONE_VERIFY` giữ dự phòng (không dùng ở v1) | `verification_tokens.purpose` | Gỡ enum bằng migration |

## 7. Ảnh hưởng tới Phase 2

Không giả định nào ở trên chặn **Phase 2 – Backend Foundation**. Việc **chặn thật** duy nhất: **Phase 6 cần tài khoản sandbox MoMo/PayOS** (chưa có), và Phase 2 cần **một máy có Dart SDK** để chạy spike. Chi tiết: [phase2-readiness.md](../architecture/phase2-readiness.md).

## 8. Kết quả kiểm chứng

Chạy trên bản dựng lại, MySQL 8.0.46 thật:

| Kiểm thử | Kết quả |
|---|---|
| 14 migration + 2 seed nạp sạch | ✅ 49 bảng, 6 view, 43 trigger, 90 FK |
| `test_schema.py` | ✅ 275/275 |
| `test_concurrency.py` | ✅ 14/14 |
| Đột biến các chốt chặn mới (máy trạng thái giao hàng/thanh toán, hạn mức hoàn tiền, cổng thanh toán, cổng đặt hàng, Super Admin, phí) | ✅ test phát hiện |
| `check_consistency.py`, `check_no_firebase.py`, Mermaid | xem báo cáo cuối phiên |
| Đường nâng cấp từ DB Phase 1.1 (migration 009) lên 014 với dữ liệu cũ | xem báo cáo cuối phiên |
