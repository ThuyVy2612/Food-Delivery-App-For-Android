# Ma trận chuyển trạng thái GIAO HÀNG (mỗi lần giao)

> **Tài liệu TỰ SINH** từ bảng `delivery_status_transitions` bởi `database/scripts/generate_docs.py` – không sửa tay.

Đây là **nguồn sự thật duy nhất** cho: (1) Backend kiểm tra *ai* được chuyển trạng thái nào; (2) trigger DB chặn mọi chuyển trạng thái không có trong bảng (kể cả khi lỗi code Backend hoặc sửa DB trực tiếp).

Phân công v1 do **Admin** thực hiện, shipper phải xác nhận; shipper từ chối hoặc quá hạn thì chuyến quay về `WAITING_FOR_ASSIGNMENT` để Admin phân công lại. `FAILED` **không phải trạng thái cuối**: shipper vẫn giữ ô (slot) cho tới khi nhà hàng/Admin xác nhận đã nhận lại món (`RETURNED`). Chỉ khi chuyến đóng (`DELIVERED`, `RETURNED`, `CANCELLED`) shipper mới nhận đơn mới.

## Sơ đồ trạng thái

```mermaid
stateDiagram-v2
    [*] --> WAITING_FOR_ASSIGNMENT : Nhà hàng xác nhận đơn, tạo lần giao
    WAITING_FOR_ASSIGNMENT --> ASSIGNED : ADMIN, SYSTEM
    WAITING_FOR_ASSIGNMENT --> CANCELLED : ADMIN, SYSTEM
    ASSIGNED --> WAITING_FOR_ASSIGNMENT : SHIPPER, ADMIN, SYSTEM
    ASSIGNED --> ACCEPTED : SHIPPER
    ASSIGNED --> CANCELLED : ADMIN, SYSTEM
    ACCEPTED --> WAITING_FOR_ASSIGNMENT : ADMIN
    ACCEPTED --> PICKED_UP : SHIPPER
    ACCEPTED --> CANCELLED : ADMIN, SYSTEM
    PICKED_UP --> DELIVERING : SHIPPER
    PICKED_UP --> FAILED : SHIPPER, ADMIN
    DELIVERING --> DELIVERED : SHIPPER
    DELIVERING --> FAILED : SHIPPER, ADMIN
    FAILED --> RETURNED : RESTAURANT, ADMIN
    DELIVERED --> [*]
    RETURNED --> [*]
    CANCELLED --> [*]
```

## Ma trận quyền

| Từ trạng thái | Sang trạng thái | CUSTOMER | RESTAURANT | SHIPPER | ADMIN | SYSTEM |
|---|---|:-:|:-:|:-:|:-:|:-:|
| `WAITING_FOR_ASSIGNMENT` (Chờ Admin phân công) | `ASSIGNED` (Đã phân công, chờ shipper xác nhận) |  |  |  | ✓ | ✓ |
| `WAITING_FOR_ASSIGNMENT` (Chờ Admin phân công) | `CANCELLED` (Đã hủy (đóng chuyến)) |  |  |  | ✓ | ✓ |
| `ASSIGNED` (Đã phân công, chờ shipper xác nhận) | `WAITING_FOR_ASSIGNMENT` (Chờ Admin phân công) |  |  | ✓ | ✓ | ✓ |
| `ASSIGNED` (Đã phân công, chờ shipper xác nhận) | `ACCEPTED` (Shipper đã xác nhận) |  |  | ✓ |  |  |
| `ASSIGNED` (Đã phân công, chờ shipper xác nhận) | `CANCELLED` (Đã hủy (đóng chuyến)) |  |  |  | ✓ | ✓ |
| `ACCEPTED` (Shipper đã xác nhận) | `WAITING_FOR_ASSIGNMENT` (Chờ Admin phân công) |  |  |  | ✓ |  |
| `ACCEPTED` (Shipper đã xác nhận) | `PICKED_UP` (Đã lấy món) |  |  | ✓ |  |  |
| `ACCEPTED` (Shipper đã xác nhận) | `CANCELLED` (Đã hủy (đóng chuyến)) |  |  |  | ✓ | ✓ |
| `PICKED_UP` (Đã lấy món) | `DELIVERING` (Đang giao) |  |  | ✓ |  |  |
| `PICKED_UP` (Đã lấy món) | `FAILED` (Giao thất bại, đang trả món) |  |  | ✓ | ✓ |  |
| `DELIVERING` (Đang giao) | `DELIVERED` (Đã giao (đóng chuyến)) |  |  | ✓ |  |  |
| `DELIVERING` (Đang giao) | `FAILED` (Giao thất bại, đang trả món) |  |  | ✓ | ✓ |  |
| `FAILED` (Giao thất bại, đang trả món) | `RETURNED` (Nhà hàng đã nhận lại món (đóng chuyến)) |  | ✓ |  | ✓ |  |

**Trạng thái cuối (không có đường đi ra):** `DELIVERED` (Đã giao (đóng chuyến)), `RETURNED` (Nhà hàng đã nhận lại món (đóng chuyến)), `CANCELLED` (Đã hủy (đóng chuyến)).
