# Hướng dẫn thiết lập Cloudinary

Ngày: 14/12/2026 · Nhà cung cấp lưu ảnh và hồ sơ: **Cloudinary** (quyết định N4).

> Tôi không truy cập được Internet nên **không xác minh được giao diện/menu hiện hành**; hãy đối chiếu tài liệu chính thức của Cloudinary. Tên tham số và loại tài nguyên bên dưới theo hiểu biết hiện tại.

1. Tạo tài khoản Cloudinary, ghi lại **cloud name**, **API Key**, **API Secret**.
2. Quy ước thư mục: `fealen/{môi trường}/{mục đích}/{id chủ sở hữu}/{chuỗi ngẫu nhiên}` (do **Backend** sinh; Android không tự đặt tên).
3. Ảnh công khai (món ăn, nhà hàng, đại diện, danh mục): kiểu phân phối công khai (`upload`).
4. **Hồ sơ pháp lý: kiểu phân phối không công khai** (`authenticated` hoặc `private`), truy cập bằng URL ký ngắn hạn. DB từ chối hồ sơ Cloudinary dùng kiểu công khai.
5. Điền `.env` của server: `STORAGE_PROVIDER=cloudinary`, `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`. **API Secret chỉ ở server.**
6. Android chỉ nhận: chữ ký, timestamp, `public_id`, `api_key`, cloud name (không có Secret) rồi tải trực tiếp.
7. Giới hạn do Backend kiểm (`system_settings`): ảnh ≤ 5 MiB (jpeg/png/webp), hồ sơ ≤ 10 MiB (pdf/jpeg/png), chữ ký sống 300 giây.
8. Tùy chọn nên cân nhắc: giới hạn định dạng cho phép và dung lượng tối đa ở phía Cloudinary, xóa metadata ảnh (EXIF), hạn mức băng thông của gói đang dùng.

Luồng chi tiết: [service-abstractions.md §5](../architecture/service-abstractions.md#5-mediaservice--storageprovider-cloudinary). Quy tắc: [business-rules.md §9A](../requirements/business-rules.md#9a-file--ảnh-cloudinary).
