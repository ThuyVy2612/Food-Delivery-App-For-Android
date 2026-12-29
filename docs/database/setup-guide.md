# Hướng dẫn cài đặt, chạy, backup & restore database

Áp dụng cho MySQL **8.0+**. Mọi lệnh chạy từ **thư mục gốc repo** (`fealen/`).

> **Trạng thái kiểm chứng:** các script `database/scripts/*.sh`, `schema.sql`, seed, test và quy trình backup/restore đã được **chạy thật trên MySQL 8.0.46** (cả bằng `root` lẫn bằng tài khoản ứng dụng hạn chế quyền). Các lệnh dùng **Docker** dưới đây là bản tương đương của quy trình đã kiểm thử, nhưng `docker-compose.yml` **chưa được chạy thử bằng Docker** (môi trường phân tích không có Docker). Nếu gặp lỗi, hãy báo lại để chỉnh.

## 1. Yêu cầu

| Công cụ | Dùng để | Ghi chú |
|---|---|---|
| Docker Desktop (khuyến nghị) **hoặc** MySQL 8.0+ cài sẵn | Chạy MySQL | MySQL 5.7/MariaDB **không** tương thích (dùng collation `utf8mb4_0900_ai_ci`, CHECK, cột generated) |
| `mysql` client | Chạy script `.sh` từ máy host | Docker Desktop không kèm sẵn; cài MySQL Client hoặc dùng các lệnh `docker compose exec` ở mục 3 |
| Bash | Chạy `database/scripts/*.sh` | Windows: dùng **Git Bash** hoặc **WSL** |
| Python 3.10+ và `pip install mysql-connector-python` | Chạy test, sinh tài liệu | Tùy chọn (không cần để chạy DB) |

## 2. Cấu hình

```bash
cp .env.example .env
# Sửa trong .env: MYSQL_ROOT_PASSWORD, DB_PASSWORD (đừng dùng giá trị mẫu)
```

`.env` đã nằm trong `.gitignore`. Các script tự đọc `DB_*`, `APP_ENV` từ `.env` (biến môi trường có độ ưu tiên cao hơn).

## 3. Cách A – Docker (khuyến nghị)

```bash
docker compose up -d
docker compose ps            # chờ STATUS = healthy (khoảng 30–60 giây lần đầu)
docker compose logs mysql | tail
```

Lần khởi tạo đầu tiên (volume còn trống), container tự chạy `schema.sql` và `seeds/001_reference.sql` ⇒ có sẵn **49 bảng, 6 view, 43 trigger** và dữ liệu tham chiếu (vai trò, phương thức thanh toán, ma trận trạng thái, tham số hệ thống gồm OTP/file, 8 danh mục).

**Nạp dữ liệu demo (chỉ dev):**

```bash
# Bash / Git Bash / WSL
database/scripts/seed.sh demo
```

Nếu không có `mysql` client trên máy host (an toàn với mọi hệ điều hành/PowerShell, tránh lỗi mã hóa tiếng Việt khi chuyển hướng):

```bash
docker compose cp database/seeds/002_demo.sql mysql:/tmp/002_demo.sql
docker compose exec mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4 fealen_delivery < /tmp/002_demo.sql'
```

**Kiểm tra nhanh:**

```bash
docker compose exec mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SELECT @@global.time_zone, @@character_set_server, @@collation_server"'
# Kỳ vọng: +00:00 | utf8mb4 | utf8mb4_0900_ai_ci
```

**Dừng / xóa:** `docker compose down` (giữ dữ liệu) · `docker compose down -v` (**xóa sạch dữ liệu**).

Kết nối từ máy host: `127.0.0.1:3306` (đổi bằng `DB_PORT`); Android Emulator trỏ tới Backend (không trỏ thẳng DB).

## 4. Cách B – MySQL cài sẵn (không Docker)

1. Cấu hình máy chủ (`my.cnf`, mục `[mysqld]`) **bắt buộc**: `default-time-zone='+00:00'`, `character-set-server=utf8mb4`, `collation-server=utf8mb4_0900_ai_ci`. Khởi động lại MySQL.
2. Tạo user ứng dụng (đăng nhập bằng quyền root):

```sql
CREATE USER 'fealen_app'@'%' IDENTIFIED BY 'mat_khau_cua_ban';
-- sẽ cấp quyền sau khi có database; hoặc dùng migrate.sh bằng root để tạo DB rồi GRANT:
```

3. Dựng database — chọn **một** trong hai:

```bash
# (a) Một lệnh từ file đã ghép sẵn:
mysql -u root -p --default-character-set=utf8mb4 < database/schema.sql
mysql -u root -p --default-character-set=utf8mb4 fealen_delivery < database/seeds/001_reference.sql

# (b) Từng migration có theo dõi phiên bản (khuyến nghị cho dev, dùng được về sau để nâng cấp):
DB_USER=root DB_PASSWORD=... database/scripts/migrate.sh
DB_USER=root DB_PASSWORD=... database/scripts/seed.sh reference
```

4. Cấp quyền cho user ứng dụng:

```sql
GRANT ALL ON fealen_delivery.* TO 'fealen_app'@'%';
-- MySQL 8 bật binary log mặc định: để user KHÔNG phải SUPER tạo được trigger (migrate/restore),
-- đặt trong [mysqld]: log_bin_trust_function_creators=1   (dev/test)
-- Production: chạy migration bằng tài khoản riêng đủ quyền thay vì bật cờ này.
```

`schema.sql` có ghi sẵn bảng `schema_migrations` nên sau khi cài bằng (a) vẫn chạy tiếp `migrate.sh` được (sẽ báo “đã áp dụng” cho cả 14 migration).

## 5. Nạp dữ liệu

| Lệnh | Tác dụng | Môi trường |
|---|---|---|
| `database/scripts/seed.sh reference` | Vai trò, phương thức thanh toán, ma trận trạng thái đơn, tham số hệ thống (gồm `otp.*`, `media.*`), danh mục hệ thống. **Chạy lại an toàn** (idempotent); chạy lại sau khi nâng cấp để nhận tham số mới | Mọi môi trường |
| `database/scripts/seed.sh demo` | 10 tài khoản (gồm Admin vận hành và Admin tài chính), 3 nhà hàng, 10 món, 5 đơn ở nhiều trạng thái, mã giảm giá, đánh giá, 3 bản ghi `media_assets` minh họa (provider `EXTERNAL`)… Chạy lần 2 sẽ lỗi trùng khóa (cần DB sạch) | **Chỉ dev/test**; bị chặn khi `APP_ENV=production` |
| `database/scripts/seed.sh all` | Cả hai | Dev/test |
| `database/scripts/reset_db.sh --yes` | **XÓA DB** → migrate → seed all | Dev/test; bị chặn khi `APP_ENV=production` |

### Tài khoản demo (mật khẩu chung: `Fealen@123`)

| SĐT (đăng nhập) | Vai trò | Ghi chú |
|---|---|---|
| `0900000001` | **SUPER_ADMIN** | admin@fealen.local |
| `0900000009` | ADMIN_OPERATIONS | ops@fealen.local (phân công shipper, xử lý đơn) |
| `0900000010` | ADMIN_FINANCE | finance@fealen.local (hoàn tiền, báo cáo tài chính) |
| `0900000002` | Khách hàng – Nguyễn Văn An | 2 địa chỉ, có đơn đã giao + đánh giá, đơn MoMo chờ thanh toán |
| `0900000003` | Khách hàng – Trần Thị Bình | có giỏ hàng, đơn đang giao/đang chuẩn bị/đã hủy |
| `0900000004` | Chủ **Phở Hà Nội 24** | nhà hàng ACTIVE |
| `0900000005` | Chủ **Cơm Tấm Sài Gòn** | nhà hàng ACTIVE |
| `0900000006` | Shipper Đỗ Văn Cường | đã duyệt, đang giao đơn `FL-DEMO-000002` |
| `0900000007` | Shipper Hoàng Minh Dũng | **chờ duyệt** (để thử luồng Admin duyệt) |
| `0900000008` | Chủ quán **Bún Bò Huế Cô Ba** | nhà hàng **chờ duyệt** (để thử luồng Admin duyệt) |

Mật khẩu trong DB là hash bcrypt (`$2a$12$…`); **không dùng tài khoản/mật khẩu demo ở production**. Backend (Phase 2) cần xác minh đọc được định dạng hash này.

### Tạo SUPER_ADMIN đầu tiên (production)

Seed tham chiếu **không chứa tài khoản nào**, và **không có đăng ký Admin công khai**. SUPER_ADMIN đầu tiên được tạo bằng **CLI hoặc seed bảo mật nằm ngoài repo** (Backend Phase 2 sẽ cung cấp lệnh; mật khẩu nhập lúc chạy hoặc đọc từ biến môi trường và băm bằng cùng thuật toán của Backend). Tuyệt đối không commit mật khẩu hay hash của tài khoản thật. Sau đó SUPER_ADMIN tạo các Admin khác (DB chỉ cho phép SUPER_ADMIN gán vai trò Admin).

### Lưu ý khi nâng cấp từ bản cũ

- `migrate.sh` tự chạy lại seed tham chiếu sau khi áp migration mới (đặt `NO_SEED=1` để bỏ qua). Máy trạng thái, quyền RBAC, cấu hình phí và tham số mới nằm ở seed.
- Migration 010 **dừng an toàn** nếu còn tài khoản không có email: hãy bổ sung email trước khi nâng cấp. Vai trò `ADMIN` cũ được đổi tên thành `SUPER_ADMIN`.
- Mọi phương thức thanh toán online bị tắt sau migration 013 (chưa có credentials đã xác minh).
- Luôn **backup trước khi migrate** (DDL của MySQL không rollback).

## 6. Kiểm thử database

```bash
pip install mysql-connector-python
database/scripts/reset_db.sh --yes                 # DB sạch + seed demo
python3 database/tests/test_schema.py              # 275 kiểm tra ràng buộc/trigger/bất biến
python3 database/tests/test_concurrency.py         # 14 kiểm tra đa luồng (tự tạo & xóa DB fealen_conc_test)
```

- `test_concurrency.py` cần quyền tạo/xóa database ⇒ chạy bằng `DB_USER=root`.
- `test_schema.py` chạy trong transaction và rollback: không làm bẩn dữ liệu, nhưng **giả định DB đang ở trạng thái seed demo nguyên bản**.
- Tất cả bước trên (kèm dựng lại tài liệu, kiểm tra nhất quán và **kiểm tra cấm Firebase**) chạy bằng một lệnh: `DB_USER=root database/scripts/verify_all.sh --yes` (**xóa và dựng lại DB**, chỉ dùng dev/test).
- Kiểm tra cú pháp Mermaid: `npm i mermaid@11 jsdom` rồi `node database/scripts/check_mermaid.mjs docs/database/erd.md docs/requirements/order-status-matrix.md` (cần chạy trong thư mục có `node_modules`).
- (Tùy chọn) `database/tests/perf_smoke.sql` nạp dữ liệu giả lập lớn để xem `EXPLAIN ANALYZE`; **không** chạy trên DB có dữ liệu thật.

## 7. Backup & restore

### 7.1 Bằng script (đã kiểm thử)

```bash
# Sao lưu -> database/backups/fealen_delivery_YYYYmmdd_HHMMSSZ.sql.gz  (giờ UTC)
database/scripts/backup.sh
database/scripts/backup.sh /duong/dan/khac          # chọn thư mục đích

# Khôi phục (GHI ĐÈ database hiện có; cần --yes)
database/scripts/restore.sh database/backups/<file>.sql.gz --yes
```

`backup.sh` dùng `mysqldump --single-transaction --routines --triggers --events --hex-blob --databases`, nên **nhất quán không cần khóa bảng** (InnoDB), có **trigger** và tự kiểm tra file `gzip` sau khi tạo. Đã kiểm thử: backup → `DROP DATABASE` → restore ⇒ số bản ghi, số bảng, số trigger **khớp 100%**, trigger vẫn chặn xóa đơn sau khi restore.

### 7.2 Bằng lệnh thủ công / Docker (tương đương, chưa chạy thử bằng Docker)

```bash
# Backup từ container
docker compose exec -T mysql sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --routines --triggers --events --no-tablespaces --hex-blob --databases fealen_delivery' | gzip -9 > backup.sql.gz
gzip -t backup.sql.gz && echo "file hợp lệ"

# Restore vào container
gunzip -c backup.sql.gz | docker compose exec -T mysql sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4'
```

> Trên Windows PowerShell, chuyển hướng/pipe nhị phân có thể làm hỏng file; dùng Git Bash/WSL hoặc `docker compose cp` để chép file vào container rồi chạy `gunzip`/`mysql` **bên trong** container.

### 7.3 Chính sách đề xuất (production)

| Hạng mục | Đề xuất |
|---|---|
| Tần suất | Backup đầy đủ hằng ngày + bật binary log để khôi phục đến thời điểm (point-in-time) |
| Lưu giữ | 7 bản hằng ngày, 4 bản hằng tuần, 12 bản hằng tháng; **lưu ở nơi khác** máy chủ DB |
| Mã hóa | Mã hóa file backup (chứa dữ liệu cá nhân và hash mật khẩu) |
| **Thử khôi phục định kỳ** | Backup chưa từng restore thử thì chưa đáng tin: tối thiểu mỗi quý restore vào DB tạm và chạy `test_schema.py` |
| Trước mỗi lần migrate | Luôn backup (DDL của MySQL không rollback) |

## 8. Thay đổi schema

```bash
# 1. Tạo file mới (KHÔNG sửa file cũ): database/migrations/009_ten_thay_doi.sql
# 2. Áp dụng
database/scripts/migrate.sh
# 3. Cập nhật tài liệu sinh tự động + schema.sql/seed.sql
database/scripts/build_schema.sh
python3 database/scripts/generate_docs.py
# 4. Chạy lại test
python3 database/tests/test_schema.py && python3 database/tests/test_concurrency.py
```

`migrate.sh` ghi SHA-256 từng migration; sửa file đã áp dụng ⇒ **dừng với lỗi**. Nếu một migration lỗi giữa chừng, MySQL không rollback DDL: script in hướng dẫn (dev: `reset_db.sh --yes`; production: restore từ backup trước khi migrate).

## 9. Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách xử lý |
|---|---|---|
| `ERROR 1419 … SUPER privilege and binary logging` khi migrate/restore bằng user ứng dụng | MySQL 8 bật binary log; user không có SUPER không tạo được trigger | Dùng `docker-compose.yml` (đã bật `--log-bin-trust-function-creators=1`) hoặc đặt cờ đó trong `my.cnf` (dev); production: dùng tài khoản migration có quyền |
| `Check constraint … is violated` / `Duplicate entry … for key 'uk_…'` | Ràng buộc nghiệp vụ hoạt động đúng | Xem tên ràng buộc trong [business-rules.md](../requirements/business-rules.md) |
| Chữ tiếng Việt thành `???` hoặc `Ã¡` | Kết nối/console không dùng `utf8mb4` | Thêm `--default-character-set=utf8mb4`; terminal Windows dùng UTF-8 (`chcp 65001`) |
| Thời gian lệch 7 giờ | Server không chạy UTC | Kiểm tra `SELECT @@global.time_zone` = `+00:00`; `test_schema.py` báo FAIL ở mục UTC nếu sai |
| Cổng 3306 bị chiếm | MySQL khác đang chạy | Đặt `DB_PORT=3307` trong `.env` |
| `docker compose up` báo thiếu biến | Chưa tạo `.env` | `cp .env.example .env` rồi sửa mật khẩu |
| Container đã có volume cũ, `schema.sql` không chạy lại | Init chỉ chạy khi volume trống | `docker compose down -v` (xóa dữ liệu) rồi `up -d`, hoặc dùng `migrate.sh` |
| `restore.sh` báo lỗi tại CREATE TRIGGER | Như lỗi 1419 | Như trên |
| `ERROR 1449: The user specified as a definer … does not exist` khi ghi dữ liệu | Trigger và view mang `DEFINER` là **tài khoản đã chạy migration**; tài khoản đó bị xóa/đổi tên | Tạo lại đúng tài khoản đó. **Không xóa tài khoản migration.** Nên dùng một tài khoản cố định riêng (vd. `fealen_migrator`) để chạy migration/restore. Đã kiểm chứng: xóa tài khoản DEFINER ⇒ mọi `UPDATE/INSERT` kích hoạt trigger đều lỗi 1449 |

## 10. Danh sách kiểm tra trước khi lên production

- [ ] `APP_ENV=production` (chặn seed demo/reset)
- [ ] Mật khẩu root/app mạnh, khác mẫu; user ứng dụng **không** có quyền `DROP`/`GRANT` trên server (xem mục kế tiếp)
- [ ] Dùng **hai tài khoản MySQL**: *migration* (cố định, KHÔNG xóa – là DEFINER của trigger/view; quyền DDL) và *runtime* của Backend (chỉ DML). Đã kiểm chứng: runtime chỉ cần `SELECT, INSERT, UPDATE, DELETE, EXECUTE`; bị chặn `DROP/ALTER/CREATE/TRUNCATE`
- [ ] Không nạp `002_demo.sql`; đổi/khóa mọi tài khoản demo
- [ ] `time_zone='+00:00'`, `utf8mb4` đã đặt và được kiểm tra
- [ ] Kết nối DB qua mạng riêng/TLS; cổng 3306 không mở ra Internet
- [ ] Backup tự động + đã restore thử thành công
- [ ] Có giám sát dung lượng và job dọn dữ liệu (xem [database-design.md §10](database-design.md#10-dữ-liệu--vòng-đời))
