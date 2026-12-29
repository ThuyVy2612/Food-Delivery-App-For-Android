# Ma trận chuyển trạng thái THANH TOÁN

> **Tài liệu TỰ SINH** từ bảng `payment_status_transitions` bởi `database/scripts/generate_docs.py` – không sửa tay.

Đây là **nguồn sự thật duy nhất** cho: (1) Backend kiểm tra *ai* được chuyển trạng thái nào; (2) trigger DB chặn mọi chuyển trạng thái không có trong bảng (kể cả khi lỗi code Backend hoặc sửa DB trực tiếp).

`EXPIRED/CANCELLED -> PAID` dành cho **thanh toán đến muộn** (cổng báo thành công sau khi đơn đã hết hạn/hủy): Backend ghi nhận và tạo ngay yêu cầu hoàn tiền. COD chuyển `PAID` khi shipper thu tiền; online chỉ do hệ thống sau callback hợp lệ.

## Sơ đồ trạng thái

```mermaid
stateDiagram-v2
    [*] --> PENDING : Tạo cùng đơn hàng
    PENDING --> PROCESSING : CUSTOMER, SYSTEM
    PENDING --> PAID : SHIPPER, ADMIN
    PENDING --> EXPIRED : SYSTEM
    PENDING --> CANCELLED : ADMIN, SYSTEM
    PROCESSING --> PAID : SYSTEM
    PROCESSING --> FAILED : SYSTEM
    PROCESSING --> EXPIRED : SYSTEM
    PROCESSING --> CANCELLED : ADMIN, SYSTEM
    PAID --> PARTIALLY_REFUNDED : ADMIN, SYSTEM
    PAID --> REFUNDED : ADMIN, SYSTEM
    FAILED --> PROCESSING : CUSTOMER, SYSTEM
    FAILED --> EXPIRED : SYSTEM
    FAILED --> CANCELLED : ADMIN, SYSTEM
    EXPIRED --> PAID : SYSTEM
    CANCELLED --> PAID : SYSTEM
    PARTIALLY_REFUNDED --> REFUNDED : ADMIN, SYSTEM
    REFUNDED --> [*]
```

## Ma trận quyền

| Từ trạng thái | Sang trạng thái | CUSTOMER | RESTAURANT | SHIPPER | ADMIN | SYSTEM |
|---|---|:-:|:-:|:-:|:-:|:-:|
| `PENDING` (Chờ thanh toán) | `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | ✓ |  |  |  | ✓ |
| `PENDING` (Chờ thanh toán) | `PAID` (Đã thanh toán) |  |  | ✓ | ✓ |  |
| `PENDING` (Chờ thanh toán) | `EXPIRED` (Hết hạn) |  |  |  |  | ✓ |
| `PENDING` (Chờ thanh toán) | `CANCELLED` (Đã hủy) |  |  |  | ✓ | ✓ |
| `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | `PAID` (Đã thanh toán) |  |  |  |  | ✓ |
| `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | `FAILED` (Thất bại) |  |  |  |  | ✓ |
| `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | `EXPIRED` (Hết hạn) |  |  |  |  | ✓ |
| `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | `CANCELLED` (Đã hủy) |  |  |  | ✓ | ✓ |
| `PAID` (Đã thanh toán) | `PARTIALLY_REFUNDED` (Đã hoàn một phần) |  |  |  | ✓ | ✓ |
| `PAID` (Đã thanh toán) | `REFUNDED` (Đã hoàn toàn bộ) |  |  |  | ✓ | ✓ |
| `FAILED` (Thất bại) | `PROCESSING` (Đang xử lý (đã tạo giao dịch ở cổng)) | ✓ |  |  |  | ✓ |
| `FAILED` (Thất bại) | `EXPIRED` (Hết hạn) |  |  |  |  | ✓ |
| `FAILED` (Thất bại) | `CANCELLED` (Đã hủy) |  |  |  | ✓ | ✓ |
| `EXPIRED` (Hết hạn) | `PAID` (Đã thanh toán) |  |  |  |  | ✓ |
| `CANCELLED` (Đã hủy) | `PAID` (Đã thanh toán) |  |  |  |  | ✓ |
| `PARTIALLY_REFUNDED` (Đã hoàn một phần) | `REFUNDED` (Đã hoàn toàn bộ) |  |  |  | ✓ | ✓ |

**Trạng thái cuối (không có đường đi ra):** `REFUNDED` (Đã hoàn toàn bộ).
