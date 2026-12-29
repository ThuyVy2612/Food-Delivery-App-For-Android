#!/usr/bin/env python3
"""
Kiểm thử ĐỒNG THỜI (đa luồng, mỗi luồng 1 kết nối) cho các chốt chặn chống đua.
Tự tạo DB riêng 'fealen_conc_test' (migrate + seed all bằng scripts/), chạy xong tự xóa -> không đụng DB thật.
Cấu hình: DB_USER, DB_PASSWORD, DB_HOST/DB_PORT hoặc MYSQL_SOCKET (như các script khác).
"""
import os, subprocess, sys, threading, pathlib
import mysql.connector

ROOT = pathlib.Path(__file__).resolve().parents[1]
TEST_DB = "fealen_conc_test"
base = dict(user=os.getenv("DB_USER", "root"), password=os.getenv("DB_PASSWORD", ""), charset="utf8mb4", autocommit=False)
if os.getenv("MYSQL_SOCKET"): base["unix_socket"] = os.environ["MYSQL_SOCKET"]
else: base.update(host=os.getenv("DB_HOST", "127.0.0.1"), port=int(os.getenv("DB_PORT", "3306")))

def connect(db=None):
    c = mysql.connector.connect(**base, **({"database": db} if db else {}))
    return c

def setup():
    c = connect(); cur = c.cursor(); cur.execute(f"DROP DATABASE IF EXISTS {TEST_DB}"); c.commit(); c.close()
    env = dict(os.environ, DB_NAME=TEST_DB, DB_USER=base["user"])
    if base.get("password"): env["DB_PASSWORD"] = base["password"]
    for s in ("migrate.sh",):
        subprocess.run([str(ROOT / "scripts" / s)], env=env, check=True, capture_output=True)
    subprocess.run([str(ROOT / "scripts" / "seed.sh"), "all"], env=env, check=True, capture_output=True)

def teardown():
    c = connect(); c.cursor().execute(f"DROP DATABASE IF EXISTS {TEST_DB}"); c.close()

def race(n, worker):
    """Chạy n luồng cùng lúc (barrier). worker(i, conn) trả về 'OK' hoặc mã lỗi. Trả về danh sách kết quả."""
    results = [None] * n; barrier = threading.Barrier(n)
    def run(i):
        conn = connect(TEST_DB)
        try:
            barrier.wait(); results[i] = worker(i, conn)
        except mysql.connector.Error as e:
            results[i] = f"ERR{e.errno}"
            try: conn.rollback()
            except Exception: pass
        finally:
            conn.close()
    ts = [threading.Thread(target=run, args=(i,)) for i in range(n)]
    [t.start() for t in ts]; [t.join() for t in ts]
    return results

def admin(sql, *p):
    if len(p) == 1 and isinstance(p[0], (tuple, list)): p = tuple(p[0])
    c = connect(TEST_DB); cur = c.cursor(); cur.execute(sql, p); 
    rows = cur.fetchall() if cur.with_rows else []
    c.commit(); c.close(); return rows

RESULTS = []
def check(name, cond, detail=""):
    RESULTS.append(cond); print(f"  [{'PASS' if cond else 'FAIL'}] {name}" + ("" if cond else f"   -> {detail}"))

def main():
    setup()
    try:
        N = 20
        print("\n== Đua tranh đồng thời (mỗi test: N luồng cùng lúc) ==")

        # C1. Mã giảm giá còn 1 lượt, 20 người cùng dùng: UPDATE nguyên tử có điều kiện
        admin("UPDATE coupons SET usage_limit_total=1, used_count=0 WHERE id=1")
        def w1(i, c):
            cur = c.cursor()
            cur.execute("UPDATE coupons SET used_count=used_count+1 WHERE id=1 AND status='ACTIVE' AND (usage_limit_total IS NULL OR used_count<usage_limit_total)")
            ok = cur.rowcount == 1; c.commit(); return "OK" if ok else "SOLD_OUT"
        r = race(N, w1)
        check(f"C1 Mã còn 1 lượt, {N} luồng dùng: đúng 1 thành công", r.count("OK") == 1 and r.count("SOLD_OUT") == N - 1, r)
        check("C1 used_count cuối = 1 (không vượt giới hạn)", admin("SELECT used_count FROM coupons WHERE id=1")[0][0] == 1)

        # C2. Idempotency-Key: cùng khách + cùng key, 20 request cùng lúc
        def w2(i, c):
            cur = c.cursor()
            cur.execute("""INSERT INTO orders (order_code,customer_id,restaurant_id,restaurant_name_snapshot,recipient_name,recipient_phone,
                           delivery_address_snapshot,subtotal,delivery_fee,discount_amount,total_amount,platform_commission_rate,platform_commission,restaurant_payout,shipper_share_rate,shipper_payout,idempotency_key)
                           VALUES (%s,2,1,'x','A','0900000002','x',100000,15000,0,115000,0.1,10000,90000,1,15000,'KEY-RACE')""", (f"RACE-{i}",))
            c.commit(); return "OK"
        r = race(N, w2)
        check(f"C2 Idempotency-Key trùng, {N} request: đúng 1 đơn được tạo", r.count("OK") == 1 and r.count("ERR1062") == N - 1, r)
        check("C2 DB chỉ có 1 đơn với key đó", admin("SELECT COUNT(*) FROM orders WHERE customer_id=2 AND idempotency_key='KEY-RACE'")[0][0] == 1)

        # C3. Một shipper được gán đồng thời cho 2 giao hàng khác nhau (quy tắc 1 chuyến hoạt động)
        admin("INSERT INTO users(id,full_name,phone,password_hash,status,email) VALUES (50,'SP','0988888888','h','ACTIVE','sp50@t.vn')")
        admin("INSERT INTO shipper_profiles(user_id,verification_status) VALUES (50,'APPROVED')")
        for k in (101, 102):
            admin("""INSERT INTO orders (id,order_code,customer_id,restaurant_id,restaurant_name_snapshot,recipient_name,recipient_phone,
                     delivery_address_snapshot,subtotal,delivery_fee,discount_amount,total_amount,platform_commission_rate,platform_commission,restaurant_payout,shipper_share_rate,shipper_payout,status)
                     VALUES (%s,%s,2,1,'x','A','0900000002','x',100000,15000,0,115000,0.1,10000,90000,1,15000,'PREPARING')""", (k, f"CONC-{k}"))
            admin("INSERT INTO deliveries(id,order_id) VALUES (%s,%s)", (k, k))
        def w3(i, c):
            cur = c.cursor()
            cur.execute("UPDATE deliveries SET shipper_id=50,status='ASSIGNED',slot_no=1 WHERE id=%s AND status='WAITING_FOR_ASSIGNMENT'", (101 + i,))
            c.commit(); return "OK"
        r = race(2, w3)
        check("C3 (v1, giới hạn 1) Gán 1 shipper cho 2 chuyến cùng lúc: đúng 1 thành công", r.count("OK") == 1 and r.count("ERR1062") == 1, r)

        # C4. Hai lời mời đang chờ cho cùng 1 giao hàng
        admin("INSERT INTO users(id,full_name,phone,password_hash,status,email) VALUES (51,'SP2','0977777777','h','ACTIVE','sp51@t.vn'),(52,'SP3','0966666666','h','ACTIVE','sp52@t.vn')")
        admin("INSERT INTO shipper_profiles(user_id,verification_status) VALUES (51,'APPROVED'),(52,'APPROVED')")
        def w4(i, c):
            cur = c.cursor()
            cur.execute("INSERT INTO delivery_assignment_attempts(delivery_id,shipper_id,expires_at) VALUES (102,%s,UTC_TIMESTAMP(3)+INTERVAL 1 MINUTE)", (51 + i,))
            c.commit(); return "OK"
        r = race(2, w4)
        check("C4 Hai lời mời đồng thời cho 1 giao hàng: đúng 1 thành công", r.count("OK") == 1 and r.count("ERR1062") == 1, r)

        # C5. Callback thanh toán trùng event_id hợp lệ (cổng gửi lại nhiều lần song song)
        def w5(i, c):
            cur = c.cursor()
            cur.execute("INSERT INTO payment_webhook_events(provider,event_id,signature_valid) VALUES ('MOMO','EVT-RACE',TRUE)")
            c.commit(); return "OK"
        r = race(N, w5)
        check(f"C5 Callback trùng event_id, {N} request: đúng 1 lần được xử lý", r.count("OK") == 1 and r.count("ERR1062") == N - 1, r)

        # C6. Compare-and-set trạng thái: nhà hàng xác nhận ĐỒNG THỜI khách hủy
        admin("""INSERT INTO orders (id,order_code,customer_id,restaurant_id,restaurant_name_snapshot,recipient_name,recipient_phone,
                 delivery_address_snapshot,subtotal,delivery_fee,discount_amount,total_amount,platform_commission_rate,platform_commission,restaurant_payout,shipper_share_rate,shipper_payout,status)
                 VALUES (200,'CONC-200',2,1,'x','A','0900000002','x',100000,15000,0,115000,0.1,10000,90000,1,15000,'PENDING_CONFIRMATION')""")
        admin("INSERT INTO payments(order_id,method_id,amount) VALUES (200,1,115000)")   # COD -> được xác nhận ngay
        def w6(i, c):
            cur = c.cursor()
            if i == 0: cur.execute("UPDATE orders SET status='CONFIRMED' WHERE id=200 AND status='PENDING_CONFIRMATION'")
            else:      cur.execute("UPDATE orders SET status='CANCELLED',cancel_actor='CUSTOMER',cancellation_reason='x' WHERE id=200 AND status='PENDING_CONFIRMATION'")
            ok = cur.rowcount == 1; c.commit(); return "WIN" if ok else "LOSE"
        r = race(2, w6)
        check("C6 Xác nhận vs Hủy đồng thời: đúng 1 bên thắng (CAS: UPDATE ... WHERE status=trạng thái cũ)", sorted(r) == ["LOSE", "WIN"], r)

        # C7. Giỏ hàng: nhiều request bấm 'thêm món' cùng lúc cho cùng 1 món -> 1 dòng duy nhất
        admin("UPDATE carts SET restaurant_id=1 WHERE id=1")
        def w7(i, c):
            cur = c.cursor()
            cur.execute("INSERT INTO cart_items(cart_id,food_id,quantity) VALUES (1,2,1) ON DUPLICATE KEY UPDATE quantity=LEAST(quantity+1,99)")
            c.commit(); return "OK"
        r = race(N, w7)
        qty = admin("SELECT quantity, COUNT(*) FROM cart_items WHERE cart_id=1 AND food_id=2 GROUP BY quantity")
        check(f"C7 {N} lần 'thêm vào giỏ' cùng lúc: 1 dòng, số lượng cộng dồn đúng ({N})", r.count("OK") == N and len(qty) == 1 and qty[0][0] == N and qty[0][1] == 1, (r[:3], qty))

        # C8. Địa chỉ mặc định: 2 request cùng đặt mặc định cho 2 địa chỉ khác nhau
        admin("UPDATE user_addresses SET is_default=FALSE WHERE user_id=2")
        def w8(i, c):
            cur = c.cursor()
            cur.execute("UPDATE user_addresses SET is_default=TRUE WHERE id=%s", (1 + i,)); c.commit(); return "OK"
        r = race(2, w8)
        check("C8 Đặt 2 địa chỉ mặc định cùng lúc: đúng 1 thành công", r.count("OK") == 1 and r.count("ERR1062") == 1, r)

        # C9. Gửi lại OTP đồng thời: mỗi (user, mục đích) chỉ còn đúng 1 mã hiệu lực
        def w9(i, c):
            cur = c.cursor()
            cur.execute("UPDATE verification_tokens SET invalidated_at=UTC_TIMESTAMP(3) WHERE user_id=3 AND purpose='PASSWORD_RESET' AND consumed_at IS NULL AND invalidated_at IS NULL")
            cur.execute("""INSERT INTO verification_tokens(user_id,purpose,code_hash,code_salt,target_email,expires_at)
                           VALUES (3,'PASSWORD_RESET',REPEAT('a',64),REPEAT('b',32),'binh@fealen.local',UTC_TIMESTAMP(3)+INTERVAL 5 MINUTE)""")
            c.commit(); return "OK"
        r = race(10, w9)
        active = admin("SELECT COUNT(*) FROM verification_tokens WHERE user_id=3 AND purpose='PASSWORD_RESET' AND consumed_at IS NULL AND invalidated_at IS NULL")[0][0]
        check("C9 10 yêu cầu gửi lại OTP cùng lúc: đúng 1 thành công, còn đúng 1 mã hiệu lực (thua cuộc = 1062 hoặc deadlock 1213 => Backend phải retry/báo 'chờ')",
              r.count("OK") == 1 and active == 1 and all(x in ("OK", "ERR1062", "ERR1213") for x in r), (r, active))

        # C10. MỞ RỘNG giao ghép: giới hạn 2, 6 chuyến tranh nhau ô 1 và ô 2 của cùng 1 shipper
        admin("INSERT INTO users(id,full_name,phone,password_hash,status,email) VALUES (53,'SP4','0955555555','h','ACTIVE','sp53@t.vn')")
        admin("INSERT INTO shipper_profiles(user_id,verification_status,max_concurrent_deliveries) VALUES (53,'APPROVED',2)")
        for k in range(301, 307):
            admin("""INSERT INTO orders (id,order_code,customer_id,restaurant_id,restaurant_name_snapshot,recipient_name,recipient_phone,
                     delivery_address_snapshot,subtotal,delivery_fee,discount_amount,total_amount,platform_commission_rate,platform_commission,restaurant_payout,shipper_share_rate,shipper_payout,status)
                     VALUES (%s,%s,2,1,'x','A','0900000002','x',100000,15000,0,115000,0.1,10000,90000,1,15000,'PREPARING')""", (k, f"CONC-{k}"))
            admin("INSERT INTO deliveries(id,order_id) VALUES (%s,%s)", (k, k))
        def w10(i, c):
            cur = c.cursor()
            cur.execute("UPDATE deliveries SET shipper_id=53,status='ASSIGNED',slot_no=%s WHERE id=%s", (1 + (i % 2), 301 + i))
            c.commit(); return "OK"
        r = race(6, w10)
        held = admin("SELECT COUNT(*), COUNT(DISTINCT slot_no) FROM deliveries WHERE shipper_id=53 AND slot_no IS NOT NULL")[0]
        check("C10 Giới hạn 2, 6 chuyến tranh 2 ô: đúng 2 thắng (mỗi ô 1 chuyến), shipper không bao giờ vượt 2 chuyến",
              r.count("OK") == 2 and r.count("ERR1062") == 4 and held == (2, 2), (r, held))

        # C11. Nhiều yêu cầu hoàn tiền đồng thời cho cùng 1 thanh toán 114.000 (mỗi yêu cầu đòi hoàn toàn bộ)
        def w11(i, c):
            cur = c.cursor()
            cur.execute("INSERT INTO payment_refunds(payment_id,amount,reason_code,request_reference,requested_by_role) VALUES (1,114000,'ORDER_CANCELLED',%s,'ADMIN')", (f"C11-{i}",))
            c.commit(); return "OK"
        r = race(8, w11)
        reserved = admin("SELECT refund_reserved_amount FROM payments WHERE id=1")[0][0]
        check("C11 8 yêu cầu hoàn 100% cùng lúc: đúng 1 được tạo, tổng hoàn giữ nguyên 114.000 (không bao giờ hoàn quá số đã thu)",
              r.count("OK") == 1 and reserved == 114000 and all(x in ("OK", "ERR1644", "ERR1213") for x in r), (r, reserved))

        # C12. Hai SUPER_ADMIN cùng lúc gỡ quyền của nhau: luôn phải còn ít nhất 1
        admin("INSERT INTO user_roles(user_id,role_id,assigned_by) VALUES (9,4,1)")
        def w12(i, c):
            cur = c.cursor()
            cur.execute("DELETE FROM user_roles WHERE user_id=%s AND role_id=4", (1 if i == 0 else 9,))
            c.commit(); return "OK"
        r = race(2, w12)
        left = admin("SELECT COUNT(*) FROM user_roles WHERE role_id=4")[0][0]
        counter = admin("SELECT counter_value FROM system_counters WHERE counter_key='ACTIVE_SUPER_ADMINS'")[0][0]
        check("C12 Hai Super Admin cùng gỡ quyền của nhau: đúng 1 thành công, hệ thống không bao giờ mất hết Super Admin, bộ đếm khớp",
              r.count("OK") == 1 and left == 1 and counter == 1 and all(x in ("OK", "ERR1644", "ERR1213") for x in r), (r, left, counter))
    finally:
        teardown()
    ok = sum(RESULTS); print(f"\nTỔNG: {len(RESULTS)} kiểm tra | PASS {ok} | FAIL {len(RESULTS) - ok}")
    return 0 if ok == len(RESULTS) else 1

if __name__ == "__main__":
    sys.exit(main())
