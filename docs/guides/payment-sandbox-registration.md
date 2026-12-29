# Hướng dẫn đăng ký tài khoản thử nghiệm (sandbox) MoMo và PayOS

Ngày: 14/12/2026 · Mục đích: giúp bạn có credentials để tích hợp ở Phase 6.

> **Lưu ý quan trọng:** môi trường tôi làm việc **không truy cập được internet bên ngoài**, nên tôi **không thể xác minh** các trang đăng ký, tên menu, quy trình duyệt hay tên trường hiện hành. Dưới đây là **danh sách việc cần làm dựa trên hiểu biết chung** về các cổng thanh toán tại Việt Nam. Hãy **đối chiếu với tài liệu chính thức** của từng nhà cung cấp. Nếu khác, **tài liệu chính thức luôn đúng**, và hãy báo lại để tôi cập nhật.

## 1. Việc chung cho cả hai cổng

| # | Việc | Ghi chú |
|---|---|---|
| 1 | Chuẩn bị thông tin pháp lý/doanh nghiệp (cá nhân hoặc công ty) theo yêu cầu của từng cổng | Môi trường **sandbox/thử nghiệm** thường yêu cầu ít hơn **production**; xác nhận điều này trong tài liệu chính thức |
| 2 | Chuẩn bị **một URL HTTPS công khai** để cổng gọi webhook/IPN | Khi phát triển trên máy cá nhân cần một đường hầm (tunnel) tới Backend; URL thay đổi theo phiên nên phải cập nhật cấu hình cổng |
| 3 | Quyết định URL quay lại sau thanh toán (return) và URL hủy (cancel) | Dùng trang web đơn giản hoặc deeplink về app |
| 4 | Lưu credentials vào `.env` của **server** (không bao giờ vào Android, repo, ảnh chụp màn hình, chat) | Xem mục 4 |

## 2. MoMo (ví điện tử)

Việc cần làm:

1. Tìm **cổng dành cho nhà phát triển/đối tác tích hợp của MoMo** (tên có thể là “MoMo Developers”/“MoMo for Business” – ⚠ cần xác minh) và đọc tài liệu tích hợp thanh toán trực tuyến.
2. Xác định MoMo cung cấp **môi trường thử nghiệm** như thế nào: tài khoản tự đăng ký, hay bộ thông tin thử nghiệm công khai, hay cần liên hệ đối tác (⚠ cần xác minh).
3. Thu thập các thông tin cấu hình thường được yêu cầu (⚠ tên có thể khác): mã đối tác (partner code), access key, secret key, địa chỉ API thử nghiệm, URL IPN (webhook), URL redirect.
4. Ghi lại: thuật toán **ký yêu cầu** và **kiểm chữ ký webhook**, định dạng `orderId`/`requestId`, hạn thanh toán tối đa, danh sách mã kết quả, và **có API hoàn tiền hay không**.
5. Chuẩn bị **ứng dụng ví thử nghiệm** (nếu MoMo cung cấp) hoặc cách thanh toán thử.

## 3. PayOS (thanh toán ngân hàng qua mã QR)

Việc cần làm:

1. Tìm trang đăng ký của **PayOS** và tạo tài khoản (⚠ xác minh địa chỉ và quy trình).
2. Tìm hiểu cách tạo **kênh thanh toán** và liên kết **tài khoản ngân hàng nhận tiền**; xác nhận có **môi trường thử nghiệm riêng** hay thử bằng giao dịch nhỏ thật (⚠ **quan trọng, tôi chưa biết**; nếu không có sandbox riêng thì cần cân nhắc rủi ro và chi phí thử nghiệm).
3. Thu thập thông tin cấu hình thường được yêu cầu (⚠ tên có thể khác): Client ID, API Key, Checksum Key, URL webhook, URL return và cancel.
4. Ghi lại: cách **ký yêu cầu và kiểm chữ ký webhook**, định dạng **mã đơn (có thể phải là số)**, hạn của link/QR, và **cách hoàn tiền** (API hay thủ công).

## 4. Đưa credentials vào hệ thống

1. Điền vào `.env` (ví dụ ở `.env.example`): các biến `MOMO_*` và/hoặc `PAYOS_*`; giữ `*_ENABLED=false` cho tới bước 3.
2. Backend (Phase 6) cung cấp lệnh kiểm tra kết nối: gọi thử cổng thật bằng credentials. **Chỉ khi thành công** hệ thống mới ghi `environment` và `credentials_verified_at` vào `payment_methods`.
3. Admin (SUPER_ADMIN, quyền `PAYMENT_METHOD_MANAGE`) bật phương thức. **DB từ chối** nếu chưa có bước 2.
4. Đặt `*_ENABLED=true`, khởi động lại Backend.

## 5. Checklist “đã sẵn sàng bắt đầu Phase 6 cho một cổng”

- [ ] Có credentials thử nghiệm đã xác nhận hoạt động (gọi thử được)
- [ ] Có URL HTTPS công khai cho webhook (hoặc đường hầm dev)
- [ ] Đã đọc và ghi lại thuật toán chữ ký, định dạng mã đơn, cách hoàn tiền (mục 2.4/3.4)
- [ ] Đã quyết định chế độ hoàn tiền: `GATEWAY_API` hay `MANUAL_TRANSFER`
- [ ] Đã chốt kịch bản thử: thanh toán thành công, thất bại, hết hạn, hủy, thanh toán muộn, webhook trùng

## 6. Điều tôi sẽ KHÔNG làm

Không viết code “giả vờ thanh toán thành công”, không đưa credentials mẫu vào bản chạy, không đánh dấu cổng đã hoạt động, không kết luận “đã kiểm thử” khi chưa chạy với credentials thật.
