#!/usr/bin/env python3
"""
Kiểm tra NHẤT QUÁN giữa SQL ↔ ERD ↔ từ điển dữ liệu ↔ tài liệu thiết kế ↔ quy tắc nghiệp vụ ↔ seed.
Không cần kết nối DB. Chạy:  python3 database/scripts/check_consistency.py   (thoát mã 1 nếu có lỗi)
"""
import re, hashlib, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
rd = lambda p: (ROOT / p).read_text(encoding="utf-8")
FAILS = 0
def check(name, ok, detail=""):
    global FAILS
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok else f"\n         {detail}"))
    FAILS += (not ok)

schema = rd("database/schema.sql")
mig_files = sorted((ROOT / "database/migrations").glob("*.sql"))
mig_sql = "\n".join(f.read_text(encoding="utf-8") for f in mig_files)

# ---------- phân tích SQL ----------
tables = re.findall(r"CREATE TABLE (\w+) \(", mig_sql)
views = re.findall(r"CREATE VIEW (\w+) AS", mig_sql)
blocks = {m.group(1): m.group(2) for m in re.finditer(r"CREATE TABLE (\w+) \((.*?)\n\) ENGINE", mig_sql, re.S)}
fks = []
for t, body in blocks.items():
    for m in re.finditer(r"CONSTRAINT (\w+) FOREIGN KEY \((\w+)\) REFERENCES (\w+)\((\w+)\)(?: ON DELETE (\w+(?: \w+)?))?", body):
        fks.append((t, m.group(1), m.group(2), m.group(3), m.group(5)))
alter_pos = [(m.start(), m.group(1)) for m in re.finditer(r"ALTER TABLE (\w+)", mig_sql)]
for f in re.finditer(r"ADD CONSTRAINT (\w+) FOREIGN KEY \((\w+)\) REFERENCES (\w+)\((\w+)\)(?: ON DELETE (\w+(?: \w+)?))?", mig_sql):
    tbl = [t for pos, t in alter_pos if pos < f.start()][-1]
    fks.append((tbl, f.group(1), f.group(2), f.group(3), f.group(5)))
triggers = re.findall(r"CREATE TRIGGER (\w+) ", mig_sql)
codes = set(re.findall(r"MESSAGE_TEXT = '([A-Z_]+)'", mig_sql))

print("== 1. Bảng bắt buộc theo đặc tả ==")
REQUIRED = """users roles user_roles user_addresses restaurants restaurant_members restaurant_documents categories foods food_images
favorites carts cart_items orders order_items order_status_history deliveries delivery_status_history payments
payment_transactions payment_methods reviews coupons coupon_usages notifications refresh_tokens activity_logs""".split()
check(f"27 bảng bắt buộc đều có trong schema (thiếu: {sorted(set(REQUIRED)-set(tables)) or 'không'})", not set(REQUIRED) - set(tables), set(REQUIRED) - set(tables))
check(f"Số bảng = {len(tables)}, view = {len(views)}, FK = {len(fks)}, trigger = {len(triggers)}", True)
check("Mọi FK có ON DELETE tường minh", all(f[4] for f in fks), [f for f in fks if not f[4]])

print("\n== 2. schema.sql / seed.sql tự sinh còn mới ==")
check("database/schema.sql chứa đủ mọi bảng và view", all(f"CREATE TABLE {t} (" in schema for t in tables) and all(f"CREATE VIEW {v} AS" in schema for v in views))
check("docs/database/schema.sql giống hệt database/schema.sql", rd("docs/database/schema.sql") == schema)
sums = dict(re.findall(r"\('(\d+)','[^']+','([0-9a-f]{64})'\)", schema))
bad = [f.name for f in mig_files if sums.get(f.name.split('_')[0]) != hashlib.sha256(f.read_bytes()).hexdigest()]
check("Checksum migration trong schema.sql khớp file hiện tại (chưa quên build_schema.sh)", not bad, bad)
seed_doc = rd("docs/database/seed.sql")
check("docs/database/seed.sql chứa đủ nội dung các file seed", all(p.read_text(encoding="utf-8") in seed_doc for p in sorted((ROOT / "database/seeds").glob("*.sql"))))

print("\n== 3. ERD ↔ SQL ==")
erd = rd("docs/database/erd.md")
overview = re.search(r"```mermaid\n(erDiagram.*?)```", erd, re.S).group(1)
ents = set(re.findall(r"^\s{4}(\w+) \{$", overview, re.M))
check("Sơ đồ tổng quan có đủ thực thể = số bảng (ngoại trừ schema_migrations)", ents == set(tables), (ents ^ set(tables)))
domain_rel = set(re.findall(r"^\s{4}(\w+) [|o]{2}--[|o][|{] (\w+) : \"(\w+)\"", erd, re.M))
sql_rel = {(f[3], f[0], f[2]) for f in fks}
check(f"Mọi FK trong SQL ({len(sql_rel)}) đều có đường nối trong ERD", sql_rel <= domain_rel, sorted(sql_rel - domain_rel)[:5])
check("ERD không có đường nối thừa so với SQL", domain_rel <= sql_rel, sorted(domain_rel - sql_rel)[:5])

print("\n== 4. Từ điển dữ liệu & thiết kế ==")
dd = rd("docs/database/data-dictionary.md"); design = rd("docs/database/database-design.md")
check("Từ điển có mục cho mọi bảng", all(f"### {t}\n" in dd for t in tables), [t for t in tables if f"### {t}\n" not in dd])
miss = [t for t in tables if f"`{t}`" not in design and not re.search(rf"`[^`]*\b{t}\b[^`]*`", design)]
check("database-design.md nhắc đến mọi bảng", not miss, miss)
check("Mọi view được nhắc trong thiết kế hoặc nghiệp vụ", all(v in design + rd("docs/requirements/business-rules.md") for v in views), views)

print("\n== 5. Mã lỗi trigger ==")
sec5 = design.split("## 5. ")[1].split("## 6. ")[0]
doc_codes = set(re.findall(r"^\| `([A-Z][A-Z_]{6,})` \|", sec5, re.M))
check(f"{len(codes)} mã lỗi trong SQL = mã lỗi trong bảng ở database-design.md", codes == doc_codes, (codes ^ doc_codes))
br = rd("docs/requirements/business-rules.md")
seed0 = rd("database/seeds/001_reference.sql")
perm_codes0 = set(re.findall(r"\('([A-Z_]+)','[a-z]+','", seed0.split("INSERT INTO permissions")[1].split("ON DUPLICATE")[0]))
event_codes0 = set(re.findall(r"`([A-Z][A-Z_]{4,})`", rd("docs/architecture/system-overview.md").split("### 5.3")[1].split("### 5.4")[0]))
env_names = set(re.findall(r"^([A-Z][A-Z0-9_]+)=", rd(".env.example"), re.M))
unknown = {c for c in re.findall(r"`([A-Z][A-Z_]{8,})`", br)} - env_names - perm_codes0 - event_codes0 - {"AUTO_NEAREST"} - codes - set(re.findall(r"'([A-Z_]+)'", mig_sql)) - {"MESSAGE_TEXT"}  # MESSAGE_TEXT là thuật ngữ MySQL, không phải mã lỗi
check("Mã lỗi viết hoa trong business-rules.md đều có thật", not unknown, unknown)
idents = set(re.findall(r"`((?:uk|chk|idx|fk)_\w+)`", br + design))
missing = [i for i in idents if i not in mig_sql]
check(f"{len(idents)} tên ràng buộc/index được trích dẫn trong tài liệu đều có thật trong SQL", not missing, missing)

print("\n== 6. Bốn máy trạng thái (đơn, giao hàng, thanh toán, hoàn tiền) ==")
dd_text = rd("docs/database/data-dictionary.md")
def coltype(table, col):
    secm = re.search(rf"^### {table}\n(.*?)(?=^### |\Z)", dd_text, re.S | re.M)
    m = re.search(rf"\| \d+ \| `{col}` \| `(enum\([^`]*\))`", secm.group(1)) if secm else None
    return tuple(re.findall(r"'([A-Z_]+)'", m.group(1))) if m else None
seed_ref = rd("database/seeds/001_reference.sql")
ROLES5 = ["CUSTOMER", "RESTAURANT", "SHIPPER", "ADMIN", "SYSTEM"]
MACH = [("orders", "order_status_transitions", "order_status_history", "order-status-matrix.md"),
        ("deliveries", "delivery_status_transitions", "delivery_status_history", "delivery-status-matrix.md"),
        ("payments", "payment_status_transitions", "payment_status_history", "payment-status-matrix.md"),
        ("payment_refunds", "refund_status_transitions", "payment_refund_history", "refund-status-matrix.md")]
for ent, trt, hist, mdfile in MACH:
    en = coltype(ent, "status")
    others = {f"{trt}.from_status": coltype(trt, "from_status"), f"{trt}.to_status": coltype(trt, "to_status"),
              f"{hist}.old_status": coltype(hist, "old_status"), f"{hist}.new_status": coltype(hist, "new_status")}
    check(f"{ent}: enum trạng thái ({len(en or ())} giá trị) giống nhau ở bảng chính, bảng chuyển trạng thái và lịch sử",
          bool(en) and all(v == en for v in others.values()), {k: v for k, v in others.items() if v != en})
    sql_tr = set(re.findall(r"\('([A-Z_]+)','([A-Z_]+)','([A-Z]+)'\)", seed_ref.split(f"INSERT IGNORE INTO {trt}")[1].split(";")[0]))
    mx = rd(f"docs/requirements/{mdfile}")
    mx_tr = set()
    for ln in mx.splitlines():
        cells = ln.split("|")
        if len(cells) >= 8 and re.match(r"\s*`[A-Z_]+`", cells[1]) and re.match(r"\s*`[A-Z_]+`", cells[2]):
            a_ = re.search(r"`([A-Z_]+)`", cells[1]).group(1); b_ = re.search(r"`([A-Z_]+)`", cells[2]).group(1)
            for r_, cell in zip(ROLES5, cells[3:8]):
                if "✓" in cell: mx_tr.add((a_, b_, r_))
    bad_state = {t for tr in sql_tr for t in tr[:2]} - set(en or ())
    check(f"{ent}: ma trận tài liệu ({len(mx_tr)} quyền) = seed ({len(sql_tr)}); mọi trạng thái trong seed thuộc enum", sql_tr == mx_tr and not bad_state, (sorted(sql_tr ^ mx_tr)[:4], bad_state))
    check(f"{ent}: mọi trạng thái được mô tả trong business-rules.md hoặc ma trận", all(st in br or st in mx for st in en or ()), [st for st in (en or ()) if st not in br and st not in mx])

print("\n== 6B. RBAC Admin ==")
perm_seed = set(re.findall(r"\('([A-Z_]+)','[a-z]+','", seed_ref.split("INSERT INTO permissions")[1].split("ON DUPLICATE")[0]))
rb = rd("docs/requirements/admin-rbac-matrix.md")
perm_doc = set(re.findall(r"^\| [a-z]+ \| `([A-Z_]+)` \|", rb, re.M))
check(f"Ma trận RBAC ({len(perm_doc)} quyền) = seed permissions ({len(perm_seed)})", perm_seed == perm_doc, perm_seed ^ perm_doc)
claims = set(re.findall(r"(\d+) quyền", br + rd("docs/architecture/system-overview.md") + rd("docs/requirements/decision-log.md") + rd("docs/database/database-design.md")))
check("Các tài liệu nói đúng số quyền RBAC", claims <= {str(len(perm_seed))}, claims)
check("Seed tham chiếu KHÔNG tạo tài khoản nào (không có INSERT INTO users)", "INSERT INTO users" not in seed_ref)
check("Có đủ 3 vai trò Admin trong seed", all(r in seed_ref for r in ("SUPER_ADMIN", "ADMIN_OPERATIONS", "ADMIN_FINANCE")))

print("\n== 6C. Số liệu quy mô trong tài liệu khớp schema ==")
codes_all = set()
for f in mig_files: codes_all.update(re.findall(r"MESSAGE_TEXT = '([A-Z_]+)'", f.read_text(encoding='utf-8')))
qm = re.search(r"\*\*Quy mô:\*\* (\d+) bảng · (\d+) view · (\d+) khóa ngoại · \d+ index/unique · \d+ CHECK · (\d+) trigger · (\d+) mã lỗi nghiệp vụ · (\d+) migration", design)
actual = (len(tables), len(views), len(fks), len(set(triggers)), len(codes_all), len(mig_files))
check(f"database-design.md ‘Quy mô’ = thực tế {actual}", bool(qm) and tuple(map(int, qm.groups())) == actual, (qm and qm.groups(), actual))
rm = re.search(r"\*\*(\d+) bảng, (\d+) view, (\d+) trigger, (\d+) khóa ngoại, \d+ CHECK\*\* nạp sạch từ (\d+) migration", rd("README.md"))
check("README.md nêu đúng số bảng/view/trigger/FK/migration", bool(rm) and tuple(map(int, rm.groups())) == (actual[0], actual[1], actual[3], actual[2], actual[5]), (rm and rm.groups(), actual))

print("\n== 7. Bảo mật dữ liệu mẫu ==")
demo = rd("database/seeds/002_demo.sql")
hashes = set(re.findall(r"'(\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53})'", demo))
check("Mật khẩu demo chỉ là hash bcrypt (cost ≥ 12), không plaintext", len(hashes) == 1 and all(h.split('$')[2] >= '12' for h in hashes))
check("Không có file .env thật trong repo", not (ROOT / ".env").exists())
env = rd(".env.example")
real = re.findall(r"^(?:JWT_SECRET|OTP_HMAC_SECRET|MOMO_SECRET_KEY|MOMO_ACCESS_KEY|PAYOS_API_KEY|PAYOS_CHECKSUM_KEY|CLOUDINARY_API_SECRET|SMTP_PASSWORD|DB_PASSWORD|MYSQL_ROOT_PASSWORD)=(\S+)", env, re.M)
check("`.env.example` chỉ có giá trị giả", all(re.search(r"gia|doi_|thay|change|0000", v) for v in real), real)
check("MoMo và PayOS mặc định TẮT trong .env.example (chưa có credentials)", "MOMO_ENABLED=false" in env and "PAYOS_ENABLED=false" in env)
pm = re.findall(r"\((\d+),'(\w+)',[^\n]*?, (TRUE|FALSE), '(NONE|GATEWAY_API|MANUAL_TRANSFER)', (TRUE|FALSE), (\d+)\)", seed_ref.split("INSERT INTO payment_methods")[1].split("ON DUPLICATE")[0])
check(f"Seed: mọi phương thức thanh toán ONLINE đều is_active=FALSE ({len(pm)} phương thức), chỉ COD bật",
      len(pm) == 3 and all(not (on == "TRUE" and act == "TRUE") for _, _, on, _, act, _ in pm) and any(code == "COD" and act == "TRUE" for _, code, _, _, act, _ in pm), pm)
check("Seed: cấu hình phí MVP = 15.000đ cố định, shipper 100%, hoa hồng 10%", "15000,0,0,1.0000,0.1000" in seed_ref)
check(".gitignore chặn .env và backup", ".env" in rd(".gitignore") and "database/backups/*" in rd(".gitignore"))

print("\n== 8. Liên kết Markdown ==")
def slug(h):
    h = re.sub(r"`", "", h.strip().lower()); h = re.sub(r"[^\w\s-]", "", h); return re.sub(r"\s", "-", h)
bad_links = []
for md in ROOT.rglob("*.md"):
    if any(p in md.parts for p in ("node_modules",)): continue
    text = md.read_text(encoding="utf-8")
    text_nocode = re.sub(r"```.*?```", "", text, flags=re.S)
    for label, target in re.findall(r"\[([^\]]+)\]\(([^)\s]+)\)", text_nocode):
        if target.startswith(("http", "mailto:")): continue
        path, _, anchor = target.partition("#")
        dest = (md.parent / path).resolve() if path else md
        if not dest.exists(): bad_links.append(f"{md.relative_to(ROOT)} → {target} (thiếu file)"); continue
        if anchor and dest.suffix == ".md":
            heads = [slug(h) for h in re.findall(r"^#{1,6}\s+(.+)$", re.sub(r"```.*?```", "", dest.read_text(encoding='utf-8'), flags=re.S), re.M)]
            if anchor not in heads: bad_links.append(f"{md.relative_to(ROOT)} → {target} (thiếu mục)")
check("Mọi liên kết nội bộ (file + mục) đều hợp lệ", not bad_links, "\n         ".join(bad_links))

print("\n== 9. Quy tắc nghiệp vụ & câu hỏi mở ==")
docs_md = {str(p.relative_to(ROOT)): p.read_text(encoding="utf-8") for p in (ROOT / "docs").rglob("*.md")}
defined = set(re.findall(r"^\| (BR-[A-Z]+-\d+[a-z]?) \|", br, re.M))
refs, bad_ranges = set(), []
for name, txt in docs_md.items():
    if name.endswith("business-rules.md"): continue
    for m in re.finditer(r"(BR-[A-Z]+)-(\d+)\.\.(\d+)", txt):
        for end in (m.group(2), m.group(3)):
            if f"{m.group(1)}-{end}" not in defined: bad_ranges.append(f"{name}: {m.group(0)}")
    for m in re.finditer(r"(BR-[A-Z]+-\d+[a-z]?)(?!\.\.)", re.sub(r"BR-[A-Z]+-\d+\.\.\d+", "", txt)):
        refs.add((name, m.group(1)))
missing_refs = sorted({f"{n}: {r}" for n, r in refs if r not in defined})
check(f"{len(defined)} mã BR-… được định nghĩa; mọi tham chiếu từ tài liệu khác (kể cả dạng khoảng) đều tồn tại", not missing_refs and not bad_ranges, missing_refs[:6] + bad_ranges[:3])
fr = docs_md["docs/requirements/functional-requirements.md"]
fr_defined = set(re.findall(r"^\| ((?:N?FR)-[A-Z]+-\d+) \|", fr, re.M))
fr_refs = {m for n, t in docs_md.items() if not n.endswith("functional-requirements.md") for m in re.findall(r"\b(FR-[A-Z]+-\d+)\b", t)}
check("Mọi mã FR-… được tham chiếu ở tài liệu khác đều có trong functional-requirements.md", fr_refs <= fr_defined, sorted(fr_refs - fr_defined))

so = docs_md["docs/architecture/system-overview.md"]
sec141 = so.split("### 14.1")[1].split("### 14.2")[0]
rows = re.findall(r"^\| (\d+) \| (.*?) \| (✅|🟡|❌)[^|]*\| ", sec141, re.M)
check("§14.1 có đủ 12 câu gốc và tất cả đã ✅ Đã trả lời", len(rows) == 12 and all(r[2] == "✅" for r in rows), [(r[0], r[2]) for r in rows])
sec142 = so.split("### 14.2")[1].split("### 14.3")[0]
nrows = re.findall(r"^\| (N\d) \| (.*?) \| ", sec142, re.M)
check("§14.2 có đủ 6 câu N1–N6, tất cả ✅", len(nrows) == 6 and sec142.count("✅ Đã trả lời") == 6, (len(nrows), sec142.count("✅ Đã trả lời")))
check("Dòng tóm tắt §14 khớp (12/12 và 6/6)", "✅ 12/12 câu gốc đã trả lời · ✅ 6/6 câu N1–N6 đã trả lời" in so)
q = {int(n): t for n, t, _ in rows}
orig_q = {1: "**Cổng thanh toán ngân hàng nào** (VNPay, PayOS, ZaloPay…)? Đã có tài khoản sandbox MoMo/cổng chưa?",
          5: "**Phí ship, thu nhập shipper, hoa hồng nền tảng**: công thức và con số?",
          12: "Source cũ (app Android đơn, skeleton Flutter): **giữ/lưu trữ/xóa**?"}
check("Câu hỏi gốc được giữ NGUYÊN VĂN (đối chiếu mẫu 3 câu với bản gốc Phase 1)", all(q.get(k) == v for k, v in orig_q.items()), {k: q.get(k) for k in orig_q})
dl = docs_md["docs/requirements/decision-log.md"]
sec6 = dl.split("## 6. Giả định còn lại cần xác nhận")[1].split("## 7.")[0]
assum = re.findall(r"^\| (A\d+) \|", sec6, re.M)
check(f"decision-log §6 liệt kê {len(assum)} giả định còn lại, đánh số liên tục từ A1", len(assum) >= 15 and assum == [f"A{i}" for i in range(1, len(assum) + 1)], assum)
check("decision-log khẳng định 12/12 + 6/6 câu đã trả lời", "**12/12 câu hỏi gốc và 6/6 câu N1–N6 đã được trả lời.**" in dl)

print(f"\n{'TẤT CẢ NHẤT QUÁN' if not FAILS else f'CÓ {FAILS} LỖI NHẤT QUÁN'}")
sys.exit(1 if FAILS else 0)
