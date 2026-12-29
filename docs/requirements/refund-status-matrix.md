# Ma trận chuyển trạng thái HOÀN TIỀN

> **Tài liệu TỰ SINH** từ bảng `refund_status_transitions` bởi `database/scripts/generate_docs.py` – không sửa tay.

Đây là **nguồn sự thật duy nhất** cho: (1) Backend kiểm tra *ai* được chuyển trạng thái nào; (2) trigger DB chặn mọi chuyển trạng thái không có trong bảng (kể cả khi lỗi code Backend hoặc sửa DB trực tiếp).

Chỉ thanh toán **online đã thu** mới có hoàn tiền; COD chưa thu tiền thì không cần. Yêu cầu do hệ thống tạo (đơn hết hạn/hủy) được tự duyệt khi `refund.auto_approve_system = true`; các yêu cầu khác cần ADMIN_FINANCE (hoặc SUPER_ADMIN) duyệt. Cách xử lý: gọi API hoàn tiền của cổng hoặc chuyển khoản thủ công và ghi mã giao dịch.

## Sơ đồ trạng thái

```mermaid
stateDiagram-v2
    [*] --> REQUESTED : Hệ thống hoặc Admin tạo yêu cầu
    REQUESTED --> APPROVED : ADMIN, SYSTEM
    REQUESTED --> REJECTED : ADMIN
    REQUESTED --> CANCELLED : ADMIN, SYSTEM
    APPROVED --> PROCESSING : ADMIN, SYSTEM
    APPROVED --> CANCELLED : ADMIN
    PROCESSING --> COMPLETED : ADMIN, SYSTEM
    PROCESSING --> FAILED : ADMIN, SYSTEM
    FAILED --> PROCESSING : ADMIN, SYSTEM
    FAILED --> CANCELLED : ADMIN
    REJECTED --> [*]
    COMPLETED --> [*]
    CANCELLED --> [*]
```

## Ma trận quyền

| Từ trạng thái | Sang trạng thái | CUSTOMER | RESTAURANT | SHIPPER | ADMIN | SYSTEM |
|---|---|:-:|:-:|:-:|:-:|:-:|
| `REQUESTED` (Đã yêu cầu) | `APPROVED` (Đã duyệt) |  |  |  | ✓ | ✓ |
| `REQUESTED` (Đã yêu cầu) | `REJECTED` (Từ chối) |  |  |  | ✓ |  |
| `REQUESTED` (Đã yêu cầu) | `CANCELLED` (Đã hủy) |  |  |  | ✓ | ✓ |
| `APPROVED` (Đã duyệt) | `PROCESSING` (Đang xử lý hoàn tiền) |  |  |  | ✓ | ✓ |
| `APPROVED` (Đã duyệt) | `CANCELLED` (Đã hủy) |  |  |  | ✓ |  |
| `PROCESSING` (Đang xử lý hoàn tiền) | `COMPLETED` (Hoàn tất) |  |  |  | ✓ | ✓ |
| `PROCESSING` (Đang xử lý hoàn tiền) | `FAILED` (Thất bại (có thể thử lại)) |  |  |  | ✓ | ✓ |
| `FAILED` (Thất bại (có thể thử lại)) | `PROCESSING` (Đang xử lý hoàn tiền) |  |  |  | ✓ | ✓ |
| `FAILED` (Thất bại (có thể thử lại)) | `CANCELLED` (Đã hủy) |  |  |  | ✓ |  |

**Trạng thái cuối (không có đường đi ra):** `REJECTED` (Từ chối), `COMPLETED` (Hoàn tất), `CANCELLED` (Đã hủy).
