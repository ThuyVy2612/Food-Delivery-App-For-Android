#!/usr/bin/env python3
"""
Kiểm tra RÀNG BUỘC KIẾN TRÚC: CẤM FIREBASE dưới mọi hình thức (Realtime Database, Firestore, FCM, Authentication,
Storage, Analytics, Crashlytics, mọi SDK/dịch vụ Firebase) và cấm WebSocket/Socket.IO.

Quy tắc:
  - File KHÔNG phải Markdown (SQL, YAML, Gradle, Kotlin, Dart, pubspec, .env, JSON, script...): KHÔNG được có từ khóa nào,
    NGOẠI TRỪ dòng chú thích (comment) có từ phủ định (ví dụ comment ghi lệnh cấm). Dependency/import/cấu hình luôn là vi phạm.
  - File Markdown: được nhắc để GHI RÀNG BUỘC CẤM; mỗi dòng nhắc phải có từ phủ định/cấm (không, cấm, tuyệt đối, loại bỏ, độc lập...).
    Dòng viết như một đề xuất/lựa chọn (không có từ phủ định) sẽ bị báo lỗi.
  - Quét thêm các thư mục source CŨ nếu có (LEGACY_DIRS, mặc định ../FealenDelivery và ../fealen_delivery).
Thoát mã 1 nếu có vi phạm.
"""
import os, re, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
KW = re.compile(r"firebase|\bfcm\b|firestore|google-services|gms\.messaging|crashlytics|websocket|socket\.io|socketio", re.I)
NEG = re.compile(r"(không|cấm|tuyệt đối|loại bỏ|độc lập|rà soát|đã thay|kiểm tự động|check_no_firebase|ràng buộc|\bnot\b|\bnever\b|\bban\b)", re.I)
SKIP_DIRS = {".git", "node_modules", "__pycache__", "build", ".gradle", ".dart_tool", "backups"}
SKIP_FILES = {"check_no_firebase.py", "verify_all.sh"}   # script này chứa danh sách từ khóa; verify_all.sh chỉ gọi script này theo tên
BIN_EXT = {".zip", ".png", ".jpg", ".jpeg", ".webp", ".jar", ".so", ".gz", ".keystore", ".jks", ".class", ".ttf", ".otf", ".woff", ".woff2"}

def scan(root):
    bad, ok = [], 0
    for p in root.rglob("*"):
        if not p.is_file() or p.suffix.lower() in BIN_EXT or p.name in SKIP_FILES: continue
        if any(part in SKIP_DIRS for part in p.parts): continue
        try: text = p.read_text(encoding="utf-8")
        except Exception: continue
        is_md = p.suffix.lower() == ".md"
        for i, line in enumerate(text.splitlines(), 1):
            if KW.search(line):
                is_comment = bool(re.match(r"\s*(//|/\*|\*|#|--|<!--)", line))
                if (is_md or is_comment) and NEG.search(line): ok += 1; continue
                bad.append(f"{p.relative_to(root.parent)}:{i}: {line.strip()[:140]}")
    return bad, ok

failures = 0
targets = [("Repo Fealen mới", ROOT)]
for d in os.getenv("LEGACY_DIRS", f"{ROOT.parent}/FealenDelivery:{ROOT.parent}/fealen_delivery").split(":"):
    if pathlib.Path(d).exists(): targets.append((f"Source cũ {pathlib.Path(d).name}", pathlib.Path(d).resolve()))
for label, root in targets:
    bad, ok = scan(root)
    print(f"[{'PASS' if not bad else 'FAIL'}] {label}: {len(bad)} vi phạm ({ok} dòng nhắc ở dạng ràng buộc cấm: Markdown/comment)")
    for b in bad[:40]: print("        ", b)
    failures += len(bad)
dep_files = list(ROOT.rglob("build.gradle*")) + list(ROOT.rglob("libs.versions.toml")) + list(ROOT.rglob("pubspec.yaml")) + list(ROOT.rglob("settings.gradle*"))
dep_hits = [str(f) for f in dep_files if KW.search(f.read_text(encoding="utf-8"))]
print(f"[{'PASS' if not dep_hits else 'FAIL'}] Cấu hình build/dependency (Gradle, pubspec) của repo mới: {len(dep_files)} file, {len(dep_hits)} vi phạm")
failures += len(dep_hits)
print("\nKẾT QUẢ:", "KHÔNG CÓ FIREBASE/WEBSOCKET" if not failures else f"CÓ {failures} VI PHẠM")
sys.exit(1 if failures else 0)
