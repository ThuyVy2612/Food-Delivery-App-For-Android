# Các lớp trừu tượng dịch vụ (điểm mở rộng) – Backend

Phiên bản: 1.0 · Ngày: 14/12/2026 · Trạng thái: **thiết kế** (Phase 2–6). Mỗi dịch vụ có một interface; v1 chỉ hiện thực phần cần thiết, nhà cung cấp/thuật toán khác thay được mà không đổi nghiệp vụ.

| Dịch vụ | Interface | Hiện thực v1 | Mở rộng đã chuẩn bị | Quy tắc |
|---|---|---|---|---|
| **PaymentService** | `PaymentProvider` | COD (MoMo, PayOS: chưa tích hợp) | Thêm cổng mới | [payment-service.md](payment-service.md) |
| **NotificationService** | `NotificationChannel` | `IN_APP`, `TCP`, `EMAIL` | Kênh push **không phụ thuộc Firebase** | BR-NTF-04 |
| **MapService** | `MapService` | Haversine | OSRM, geocoding | BR-MAP-01..05 |
| **DispatchService** | `DispatchStrategy` | `MANUAL_ADMIN` | `AUTO_NEAREST`… | BR-DLV-11 |
| **FeeCalculator** | `FeeCalculator` theo `formula_code` | `FLAT_FEE_PERCENT_COMMISSION` | Phí theo km, hoa hồng bậc thang | BR-PRC-05,06 |
| **MediaService** | `StorageProvider` | Cloudinary | Object Storage | BR-FILE-01..11 |
| **EmailSender** | `EmailSender` | SMTP/API cấu hình bằng env; `console` cho dev | Nhà cung cấp khác | BR-OTP-10 |

> **Ràng buộc:** không được hiện thực bất kỳ kênh/nhà cung cấp nào dựa trên **Firebase** (BR-NTF-01). `check_no_firebase.py` kiểm tự động.

## 1. NotificationService

```dart
abstract interface class NotificationChannel {
  String get code;                                  // 'IN_APP' | 'TCP' | 'EMAIL' | (tương lai) 'PUSH'
  Future<DeliveryResult> deliver(Notification n);   // không ném lỗi làm hỏng nghiệp vụ gọi nó
}

class NotificationService {
  /// 1) ghi notifications (hộp thư, nguồn chính qua REST)  2) chuyển qua các kênh áp dụng cho sự kiện
  Future<void> notify(NotificationEvent event);
}
```

- **Ghi hộp thư trước, gửi kênh sau**: mất kênh không làm mất thông báo; người dùng mở app sẽ đồng bộ qua REST.
- Kênh `TCP` chỉ có tác dụng khi người nhận đang kết nối; `EMAIL` chỉ cho OTP và cảnh báo quan trọng.
- Ánh xạ sự kiện → người nhận → kênh: bảng ở [business-rules.md §8A](../requirements/business-rules.md#8a-thông-báo-và-ràng-buộc-cấm-firebase).
- Kênh push tương lai (nhà cung cấp chưa chọn, **không phụ thuộc Firebase**) chỉ cần: bảng đăng ký thiết bị/token (migration mới) + một `NotificationChannel`. **Chưa hiện thực.**

## 2. MapService

```dart
abstract interface class MapService {
  Distance distance(GeoPoint from, GeoPoint to);       // v1: Haversine, trả cả 'source'
  Future<GeoPoint?> geocode(String address);           // v1: chưa dùng (tọa độ lấy từ địa chỉ đã lưu)
  Future<Route> route(GeoPoint from, GeoPoint to);     // tương lai: OSRM
}
```

- `distance_source` (`HAVERSINE` | `OSRM`) được snapshot vào đơn.
- Tọa độ chỉ lấy từ `restaurants`/`user_addresses`; thiếu thì từ chối đặt hàng với lỗi rõ ràng, **không dùng tọa độ mặc định hardcode**.
- Hiển thị bản đồ trên Android dùng dữ liệu OpenStreetMap (thư viện hiển thị chọn ở Phase 4; ⚠ cần kiểm tra bảo trì và chính sách tile).

## 3. DispatchStrategy

```dart
abstract interface class DispatchStrategy {
  String get code;                                      // 'MANUAL_ADMIN' ...
  Future<List<ShipperCandidate>> suggest(Delivery d);   // v1: Admin xem danh sách đủ điều kiện (đã duyệt, sẵn sàng, còn ô)
}
```

- v1: `dispatch.mode=MANUAL`; Admin chọn, Backend tạo lời phân công.
- Tự động sau này: bổ sung strategy (ví dụ gần nhất) + job chạy với tác nhân `SYSTEM`; ma trận giao hàng đã cho phép `SYSTEM` phân công, `delivery_assignment_attempts.strategy` đã lưu chiến lược. **Không cần đổi schema.**

## 4. FeeCalculator

```dart
abstract interface class FeeCalculator {
  String get formulaCode;                                   // 'FLAT_FEE_PERCENT_COMMISSION'
  FeeBreakdown calculate(FeeConfig config, OrderDraft draft, Distance? distance);
}
```

- Chọn bộ tính theo `fee_configs.formula_code` của cấu hình ACTIVE áp dụng; kết quả (`FeeBreakdown`) được snapshot vào đơn (9 cột). Thêm công thức = mã mới + cài đặt mới + bản cấu hình mới.
- Kết quả luôn được DB kiểm bằng CHECK (hoa hồng khớp tỷ lệ, tổng khớp).

## 5. MediaService / StorageProvider (Cloudinary)

```mermaid
sequenceDiagram
    autonumber
    participant App as Android
    participant API as Backend
    participant DB as MySQL
    participant CLD as Cloudinary

    App->>API: POST /media/uploads (purpose, mime, size)
    API->>API: kiểm quyền theo purpose, giới hạn dung lượng/MIME
    API->>DB: INSERT media_assets PENDING (storage_key do server sinh, upload_expires_at)
    API->>API: ký tham số tải lên bằng API Secret (có hạn)
    API-->>App: chữ ký, timestamp, public_id, cloud name (KHÔNG có API Secret)
    App->>CLD: tải ảnh trực tiếp
    CLD-->>App: kết quả (public_id, url, bytes, định dạng, kích thước)
    App->>API: POST /media/uploads/{id}/complete
    API->>CLD: xác minh tài nguyên (tồn tại, dung lượng, MIME, loại tài nguyên, kiểu phân phối)
    API->>DB: UPDATE media_assets READY, url, metadata, verified_at
    App->>API: gắn vào thực thể (vd PATCH /foods/{id} imageAssetId)
    API->>DB: kiểm sở hữu + purpose + READY, ghi *_asset_id và *_url (cùng transaction)
```

Hồ sơ pháp lý: cùng luồng nhưng `visibility=PRIVATE`, kiểu phân phối `authenticated/private`, **không có URL công khai**; xem bằng `GET /media/{id}/url` (kiểm quyền) trả URL ký sống `media.private_url_ttl_seconds`. Tên tham số ký và tên loại tài nguyên theo hiểu biết hiện tại, **đối chiếu tài liệu Cloudinary khi tích hợp**.

## 6. EmailSender

```dart
abstract interface class EmailSender {
  Future<SendResult> send(EmailMessage message);   // không bao giờ ghi OTP vào log
}
```

Cài đặt chọn bằng `EMAIL_PROVIDER` (`smtp`, hoặc `console` chỉ cho development/test). Kết quả ghi `verification_tokens.send_status/sent_at/send_error`.
