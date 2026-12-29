# Thiết kế Payment Service – COD, MoMo, PayOS

Phiên bản: 1.0 · Ngày: 14/12/2026 · Phạm vi: **thiết kế để tích hợp sau**. Quy tắc nghiệp vụ: [business-rules.md §6](../requirements/business-rules.md#6-thanh-toán).

> **Trạng thái trung thực:** hiện **chưa có tài khoản sandbox MoMo hay PayOS**, nên **chưa có tích hợp thanh toán online nào được viết hoặc kiểm thử**. Chỉ COD không cần cổng. Hai phương thức online **bị tắt** trong DB và DB không cho bật cho tới khi Backend gọi thử cổng thành công bằng credentials thật. Hệ thống **không giả lập** giao dịch thật và không được tuyên bố thanh toán online đã hoạt động. Các chi tiết riêng của từng cổng (thuật toán chữ ký, định dạng mã đơn, API hoàn tiền…) **chưa xác minh**, đánh dấu ⚠ và phải đối chiếu tài liệu chính thức khi có sandbox.

## 1. Nguyên tắc

1. **Backend là nơi duy nhất nói chuyện với cổng thanh toán.** Android chỉ nhận link/QR/deeplink để hiển thị.
2. **Credentials chỉ ở biến môi trường của server**; không ở Android, không ở DB, không ở log.
3. **Idempotency ở mọi điểm vào:** tạo giao dịch (`request_reference`), webhook (`payment_webhook_events` UNIQUE), hoàn tiền (`request_reference`).
4. **Không tin client:** số tiền, trạng thái thanh toán luôn lấy từ DB/cổng, không từ ứng dụng.
5. **Không giữ transaction DB mở khi gọi HTTP ra ngoài.**
6. **Trạng thái do ma trận dữ liệu điều khiển** ([thanh toán](../requirements/payment-status-matrix.md), [hoàn tiền](../requirements/refund-status-matrix.md)) và trigger DB làm chốt chặn cuối.
7. **Thiết kế trung lập nhà cung cấp** qua một interface; thêm cổng mới không đổi nghiệp vụ.

## 2. Thành phần

```mermaid
flowchart LR
    subgraph API["REST API (Dart Frog)"]
        PC["PaymentController<br/>tạo thanh toán, xem trạng thái"]
        WH["WebhookController<br/>/payments/webhooks/{provider}"]
        AD["Admin: hoàn tiền, bật cổng"]
    end
    subgraph SVC["PaymentService"]
        ORCH["Điều phối: idempotency, giao dịch DB, máy trạng thái"]
        RF["RefundService"]
        REC["ReconciliationJob"]
    end
    subgraph PRV["PaymentProvider (interface)"]
        COD["CodProvider"]
        MOMO["MomoProvider<br/>(chưa tích hợp)"]
        PAYOS["PayosProvider<br/>(chưa tích hợp)"]
    end
    DB[("MySQL")]
    PC --> ORCH
    WH --> ORCH
    AD --> RF
    ORCH --> PRV
    RF --> PRV
    REC --> PRV
    ORCH --> DB
    RF --> DB
    REC --> DB
```

### 2.1 Giao diện `PaymentProvider` (bản phác thảo thiết kế)

```dart
abstract interface class PaymentProvider {
  String get code;                 // 'COD' | 'MOMO' | 'PAYOS'
  bool get isOnline;

  /// Gọi thử cổng bằng credentials thật. Thành công thì mới được ghi credentials_verified_at + environment.
  Future<ConnectionCheck> verifyCredentials();

  /// Tạo giao dịch phía cổng. Trả về link/deeplink/QR + hạn. Không đổi trạng thái payment.
  Future<PaymentInit> createPayment(CreatePaymentRequest request);

  /// Kiểm chữ ký, tách dữ liệu. Chữ ký sai ném lỗi, không đụng DB.
  Future<WebhookEvent> verifyWebhook(RawWebhook raw);

  /// Truy vấn trạng thái (đối soát khi quá lâu chưa có webhook).
  Future<GatewayStatus> queryStatus(String requestReference);

  /// Chỉ gọi khi payment_methods.refund_mode = GATEWAY_API.
  Future<RefundResult> refund(RefundRequest request);
}
```

`CodProvider` không có cổng: `createPayment` chỉ tạo `payments(PENDING)`; `PAID` do shipper xác nhận thu tiền. `PaymentProviderRegistry` chỉ trả provider của phương thức **đang `is_active`**.

## 3. Bật một cổng thanh toán (cổng chặn kép)

| Bước | Ai | Kết quả |
|---|---|---|
| 1. Có credentials sandbox (xem [hướng dẫn](../guides/payment-sandbox-registration.md)) và đặt vào `.env` server | Chủ dự án | Chưa bật |
| 2. Backend khởi động: nếu `MOMO_ENABLED=true` mà thiếu credentials ⇒ **từ chối khởi động** | Backend | Không chạy với cấu hình dở |
| 3. `provider.verifyCredentials()` gọi thử cổng thật (sandbox) | Backend (lệnh quản trị) | Thành công ⇒ ghi `environment`, `credentials_verified_at` |
| 4. Bật `is_active` (quyền `PAYMENT_METHOD_MANAGE`, SUPER_ADMIN) | Admin | DB **từ chối** nếu chưa có bước 3 (`chk_payment_methods_online_verified`) |
| 5. Chạy bộ kiểm thử tích hợp sandbox (chỉ khi có credentials) | CI/dev | Mới được ghi nhận “đã kiểm thử” |

## 4. Luồng thanh toán online

```mermaid
sequenceDiagram
    autonumber
    participant C as Customer App
    participant A as REST API
    participant D as MySQL
    participant G as Cổng (MoMo hoặc PayOS)

    C->>A: POST /orders (phương thức online đang bật)
    A->>D: BEGIN, tạo đơn + payments PENDING, COMMIT
    A->>D: INSERT payment_transactions INITIATED (request_reference duy nhất), payments PROCESSING
    A->>G: tạo giao dịch (ngoài transaction DB)
    G-->>A: link thanh toán, deeplink hoặc dữ liệu QR, hạn
    A->>D: lưu payment_url, deeplink, qr_payload, expires_at
    A-->>C: thông tin để hiển thị QR hoặc mở ví
    C->>G: khách thanh toán
    G->>A: webhook có chữ ký
    A->>A: kiểm chữ ký (sai thì từ chối, ghi REJECTED_BAD_SIGNATURE)
    A->>D: INSERT payment_webhook_events (UNIQUE, trùng thì bỏ qua)
    A->>D: BEGIN, khóa orders và payments, đối chiếu số tiền + request_reference
    A->>D: transaction SUCCESS, payments PAID (paid_at), confirm_deadline_at, history, outbox, COMMIT
    A-->>G: 200 (cổng thường yêu cầu phản hồi nhanh)
    Note over A,D: Đơn chỉ hiện cho nhà hàng sau PAID
```

**Trường hợp đặc biệt:**

| Tình huống | Xử lý |
|---|---|
| Webhook đến trước khi app nhận phản hồi `createPayment` | Vẫn xử lý bình thường (dựa trên `request_reference`) |
| Webhook trùng | `1062` ở `payment_webhook_events` ⇒ trả 200, không xử lý lại |
| Số tiền/tham chiếu không khớp | Không `PAID`; ghi `FAILED` cho webhook, cảnh báo Admin tài chính |
| Quá `expires_at` mà chưa có webhook | Job: hỏi `queryStatus`; nếu cổng báo chưa thanh toán ⇒ `EXPIRED` và đơn `EXPIRED` |
| **Thanh toán đến muộn** (sau khi `EXPIRED`/`CANCELLED`) | Ghi nhận `PAID` (ma trận cho phép, chỉ SYSTEM) rồi **tự tạo yêu cầu hoàn tiền** `LATE_PAYMENT` |
| Khách đổi phương thức/thử lại | `FAILED → PROCESSING` tạo `payment_transactions` mới (không tạo `payments` mới) |

## 5. Hoàn tiền

Thực thể `payment_refunds` (xem [refund-status-matrix.md](../requirements/refund-status-matrix.md)):

1. **Yêu cầu:** hệ thống tự tạo (đơn hết hạn/hủy đã thanh toán online, thanh toán muộn) hoặc Admin (`REFUND_REQUEST`).
2. **Duyệt:** tự duyệt khi `refund.auto_approve_system=true` cho yêu cầu hệ thống; còn lại ADMIN_FINANCE/SUPER_ADMIN duyệt (OTP xác thực lại).
3. **Xử lý theo `payment_methods.refund_mode`:**
   - `GATEWAY_API`: gọi `provider.refund` (ngoài transaction), ghi `provider_refund_id`. **Chỉ bật khi đã xác minh cổng hỗ trợ.**
   - `MANUAL_TRANSFER` (**mặc định cho MoMo và PayOS**): kế toán chuyển khoản, ghi `manual_reference`; DB bắt buộc có mã này mới cho `COMPLETED`.
4. **Hoàn tất:** cùng transaction cập nhật `payments.refunded_amount` và trạng thái; khách nhận thông báo `REFUND_UPDATED`.
5. **Hạn mức:** bộ đếm `refund_reserved_amount` + trigger bảo đảm tổng hoàn ≤ số đã thu kể cả khi yêu cầu đồng thời (test C11).

COD chưa thu tiền: payment `CANCELLED`, **không có hoàn tiền**; DB từ chối tạo hoàn tiền cho COD.

## 6. Cấu hình (`.env`, chỉ server)

| Biến | Ý nghĩa |
|---|---|
| `MOMO_ENABLED`, `MOMO_PARTNER_CODE`, `MOMO_ACCESS_KEY`, `MOMO_SECRET_KEY`, `MOMO_API_BASE_URL`, `MOMO_RETURN_URL`, `MOMO_IPN_URL` | MoMo (tên biến theo mô hình thường gặp, ⚠ đối chiếu khi có tài khoản) |
| `PAYOS_ENABLED`, `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, `PAYOS_CHECKSUM_KEY`, `PAYOS_API_BASE_URL`, `PAYOS_RETURN_URL`, `PAYOS_CANCEL_URL`, `PAYOS_WEBHOOK_URL` | PayOS (⚠ như trên) |
| `PAYMENT_WEBHOOK_PUBLIC_BASE_URL` | URL HTTPS công khai để cổng gọi webhook (dev cần đường hầm) |

Mặc định `*_ENABLED=false`. Mọi giá trị trong `.env.example` là giả.

## 7. Bảo mật và ghi log

- Webhook: bắt buộc HTTPS, **kiểm chữ ký trước mọi xử lý**, so sánh thời gian hằng định, giới hạn kích thước, rate limit, không dùng JWT (xác thực bằng chữ ký).
- Không log credentials, chữ ký, nội dung thẻ; `raw_response`/`payload` lưu sau khi loại trường nhạy cảm.
- Không lưu số thẻ, CVV, mật khẩu ngân hàng.
- Ghi `activity_logs` cho: bật/tắt phương thức, duyệt/xử lý hoàn tiền, đổi cấu hình phí.

## 8. Kiểm thử

| Loại | Nội dung | Điều kiện |
|---|---|---|
| Đơn vị | Máy trạng thái, tính hạn mức, ánh xạ webhook → sự kiện, idempotency, từ chối chữ ký sai (dùng chữ ký tạo cục bộ bằng khóa thử, **không phải giao dịch thật**) | Chạy luôn |
| DB | Ma trận, hoàn tiền vượt hạn mức, khóa cổng chưa xác minh (**đã có: 275 kiểm tra + 14 đa luồng**) | Chạy luôn |
| Tích hợp cổng (sandbox) | Tạo giao dịch, thanh toán thử, webhook thật, hoàn tiền (nếu có API) | **Chỉ khi có credentials sandbox**; nếu không có thì test **bỏ qua có ghi rõ**, không báo đạt |
| Test double trong test tự động | Một `FakePaymentProvider` chỉ tồn tại trong thư mục test, không biên dịch vào bản chạy | Không bao giờ đăng ký trong runtime |

## 9. Điều chưa xác minh (⚠)

Thuật toán và định dạng chữ ký webhook của từng cổng · yêu cầu mã đơn dạng số của PayOS (nếu có ⇒ `request_reference` phải sinh số duy nhất toàn cục) · cổng nào có API hoàn tiền · thời hạn tối đa của giao dịch · tên và ý nghĩa mã lỗi · quy trình/phí đăng ký tài khoản thương mại. Tất cả cần đối chiếu **tài liệu chính thức** khi có tài khoản; thiết kế trung lập nhà cung cấp nên các điểm này chỉ ảnh hưởng lớp `MomoProvider`/`PayosProvider`.
