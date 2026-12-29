# Ma trận chuyển trạng thái ĐƠN HÀNG

> **Tài liệu TỰ SINH** từ bảng `order_status_transitions` bởi `database/scripts/generate_docs.py` – không sửa tay.

Đây là **nguồn sự thật duy nhất** cho: (1) Backend kiểm tra *ai* được chuyển trạng thái nào; (2) trigger DB chặn mọi chuyển trạng thái không có trong bảng (kể cả khi lỗi code Backend hoặc sửa DB trực tiếp).

Trigger `trg_orders_bu_guard` còn kiểm các điều kiện đi kèm: thanh toán online phải PAID trước khi nhà hàng xác nhận; lấy món/giao/giao xong cần chuyến giao tương ứng; kết thúc đơn (hủy/hết hạn) hoặc giao lại chỉ khi mọi chuyến giao đã đóng. Backend còn kiểm *quyền sở hữu* (khách của đơn / nhà hàng của đơn / shipper được phân công).

## Sơ đồ trạng thái

```mermaid
stateDiagram-v2
    [*] --> PENDING_CONFIRMATION : Khách đặt đơn
    PENDING_CONFIRMATION --> CONFIRMED : RESTAURANT, ADMIN
    PENDING_CONFIRMATION --> CANCELLED : CUSTOMER, RESTAURANT, ADMIN
    PENDING_CONFIRMATION --> EXPIRED : SYSTEM
    CONFIRMED --> PREPARING : RESTAURANT, ADMIN
    CONFIRMED --> CANCELLED : RESTAURANT, ADMIN
    PREPARING --> READY_FOR_PICKUP : RESTAURANT, ADMIN
    PREPARING --> CANCELLED : ADMIN
    READY_FOR_PICKUP --> PICKED_UP : SHIPPER
    READY_FOR_PICKUP --> CANCELLED : ADMIN
    PICKED_UP --> DELIVERING : SHIPPER
    PICKED_UP --> DELIVERY_FAILED : SHIPPER, ADMIN
    DELIVERING --> DELIVERED : SHIPPER
    DELIVERING --> DELIVERY_FAILED : SHIPPER, ADMIN
    DELIVERY_FAILED --> READY_FOR_PICKUP : ADMIN
    DELIVERY_FAILED --> CANCELLED : ADMIN
    DELIVERED --> [*]
    CANCELLED --> [*]
    EXPIRED --> [*]
```

## Ma trận quyền

| Từ trạng thái | Sang trạng thái | CUSTOMER | RESTAURANT | SHIPPER | ADMIN | SYSTEM |
|---|---|:-:|:-:|:-:|:-:|:-:|
| `PENDING_CONFIRMATION` (Chờ nhà hàng xác nhận) | `CONFIRMED` (Đã xác nhận) |  | ✓ |  | ✓ |  |
| `PENDING_CONFIRMATION` (Chờ nhà hàng xác nhận) | `CANCELLED` (Đã hủy) | ✓ | ✓ |  | ✓ |  |
| `PENDING_CONFIRMATION` (Chờ nhà hàng xác nhận) | `EXPIRED` (Hết hạn xác nhận) |  |  |  |  | ✓ |
| `CONFIRMED` (Đã xác nhận) | `PREPARING` (Đang chuẩn bị) |  | ✓ |  | ✓ |  |
| `CONFIRMED` (Đã xác nhận) | `CANCELLED` (Đã hủy) |  | ✓ |  | ✓ |  |
| `PREPARING` (Đang chuẩn bị) | `READY_FOR_PICKUP` (Sẵn sàng giao) |  | ✓ |  | ✓ |  |
| `PREPARING` (Đang chuẩn bị) | `CANCELLED` (Đã hủy) |  |  |  | ✓ |  |
| `READY_FOR_PICKUP` (Sẵn sàng giao) | `PICKED_UP` (Shipper đã lấy món) |  |  | ✓ |  |  |
| `READY_FOR_PICKUP` (Sẵn sàng giao) | `CANCELLED` (Đã hủy) |  |  |  | ✓ |  |
| `PICKED_UP` (Shipper đã lấy món) | `DELIVERING` (Đang giao) |  |  | ✓ |  |  |
| `PICKED_UP` (Shipper đã lấy món) | `DELIVERY_FAILED` (Giao thất bại (chờ Admin xử lý)) |  |  | ✓ | ✓ |  |
| `DELIVERING` (Đang giao) | `DELIVERED` (Đã giao) |  |  | ✓ |  |  |
| `DELIVERING` (Đang giao) | `DELIVERY_FAILED` (Giao thất bại (chờ Admin xử lý)) |  |  | ✓ | ✓ |  |
| `DELIVERY_FAILED` (Giao thất bại (chờ Admin xử lý)) | `READY_FOR_PICKUP` (Sẵn sàng giao) |  |  |  | ✓ |  |
| `DELIVERY_FAILED` (Giao thất bại (chờ Admin xử lý)) | `CANCELLED` (Đã hủy) |  |  |  | ✓ |  |

**Trạng thái cuối (không có đường đi ra):** `DELIVERED` (Đã giao), `CANCELLED` (Đã hủy), `EXPIRED` (Hết hạn xác nhận).
