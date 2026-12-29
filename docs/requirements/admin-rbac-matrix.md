# Ma trận phân quyền Admin (RBAC)

> **Tài liệu TỰ SINH** từ bảng `permissions` và `role_permissions` (seed `001_reference.sql`) bởi `database/scripts/generate_docs.py` – không sửa tay.

Ba vai trò Admin dùng chung **ứng dụng Android Admin** (phiên `client_app=ADMIN`) nhưng thấy/làm được khác nhau. Backend kiểm quyền theo bảng này ở mọi endpoint `/api/v1/admin/*`. Không có đăng ký Admin công khai; SUPER_ADMIN đầu tiên tạo bằng CLI/seed bảo mật; luôn còn ít nhất một SUPER_ADMIN đang hoạt động (trigger DB); chỉ SUPER_ADMIN gán được vai trò Admin.

| Phân hệ | Quyền | Mô tả | SUPER_ADMIN | ADMIN_OPERATIONS | ADMIN_FINANCE |
|---|---|---|:-:|:-:|:-:|
| catalog | `CATALOG_MANAGE` | Quản lý danh mục hệ thống, kiểm duyệt món ăn | ✓ | ✓ |  |
| dashboard | `DASHBOARD_VIEW` | Xem dashboard tổng quan | ✓ | ✓ | ✓ |
| deliveries | `DELIVERY_ASSIGN` | Phân công/phân công lại shipper, xác nhận đóng chuyến | ✓ | ✓ |  |
| deliveries | `DELIVERY_VIEW` | Xem giao hàng, lịch sử phân công | ✓ | ✓ |  |
| finance | `FEE_CONFIG_MANAGE` | Tạo/kích hoạt phiên bản cấu hình phí và hoa hồng | ✓ |  |  |
| finance | `FEE_CONFIG_VIEW` | Xem cấu hình phí và hoa hồng | ✓ |  | ✓ |
| finance | `FINANCE_REPORT_VIEW` | Xem báo cáo tài chính, doanh thu, hoa hồng | ✓ |  | ✓ |
| orders | `ORDER_MANAGE` | Hủy đơn theo ma trận, xử lý đơn giao thất bại (giao lại/kết thúc) | ✓ | ✓ |  |
| orders | `ORDER_VIEW` | Xem đơn hàng và lịch sử | ✓ | ✓ | ✓ |
| payments | `PAYMENT_METHOD_MANAGE` | Bật/tắt phương thức thanh toán, cấu hình môi trường cổng | ✓ |  |  |
| payments | `PAYMENT_VIEW` | Xem thanh toán và giao dịch | ✓ |  | ✓ |
| payments | `REFUND_APPROVE` | Duyệt/từ chối yêu cầu hoàn tiền | ✓ |  | ✓ |
| payments | `REFUND_PROCESS` | Xử lý hoàn tiền (gọi cổng hoặc ghi chuyển khoản thủ công) | ✓ |  | ✓ |
| payments | `REFUND_REQUEST` | Tạo yêu cầu hoàn tiền | ✓ | ✓ | ✓ |
| payments | `REFUND_VIEW` | Xem yêu cầu hoàn tiền | ✓ |  | ✓ |
| promotions | `COUPON_MANAGE` | Quản lý khuyến mãi | ✓ | ✓ |  |
| rbac | `ADMIN_ACCOUNT_MANAGE` | Tạo/khóa tài khoản Admin | ✓ |  |  |
| rbac | `ROLE_ASSIGN` | Gán/thu hồi vai trò Admin cho tài khoản | ✓ |  |  |
| restaurants | `RESTAURANT_MANAGE` | Duyệt/từ chối/đình chỉ nhà hàng | ✓ | ✓ |  |
| restaurants | `RESTAURANT_VIEW` | Xem nhà hàng và hồ sơ | ✓ | ✓ |  |
| reviews | `REVIEW_MODERATE` | Ẩn/hiện đánh giá | ✓ | ✓ |  |
| shippers | `SHIPPER_MANAGE` | Duyệt/từ chối/đình chỉ shipper, đặt giới hạn số chuyến đồng thời | ✓ | ✓ |  |
| shippers | `SHIPPER_VIEW` | Xem shipper và hồ sơ | ✓ | ✓ |  |
| system | `AUDIT_VIEW` | Xem nhật ký hoạt động | ✓ |  |  |
| system | `SETTINGS_MANAGE` | Chỉnh tham số hệ thống (system_settings) | ✓ |  |  |
| users | `USER_MANAGE` | Khóa/mở khóa tài khoản khách hàng | ✓ | ✓ |  |
| users | `USER_VIEW` | Xem danh sách/chi tiết tài khoản và khách hàng | ✓ | ✓ |  |

Tổng số quyền theo vai trò: **SUPER_ADMIN**: 27/27 · **ADMIN_OPERATIONS**: 15/27 · **ADMIN_FINANCE**: 9/27.
