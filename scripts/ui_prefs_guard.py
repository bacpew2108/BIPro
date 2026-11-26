#!/usr/bin/env python3
"""Canh cài đặt thật của người dùng quanh một lượt UI test (SC-007; `specs/017-i-ui-test-xcode/research.md` R3).

    python3 scripts/ui_prefs_guard.py snapshot <miền> <tệp.plist>   # trước khi chạy
    python3 scripts/ui_prefs_guard.py restore  <miền> <tệp.plist>   # sau khi chạy
    python3 scripts/ui_prefs_guard.py selftest

Hộp mở/lưu và khung cửa sổ của macOS ghi thẳng vào miền cài đặt của app (khoá `NSNav*`, `NSOSP*`, `NSWindow Frame *`), app không
chặn được. `restore` trả **từng** khoá loại đó về như lúc chụp (không bao giờ chép đè cả miền). Khoá khác bị đổi thì không đụng vào,
in tên khoá và thoát mã 3. Chỉ dùng thư viện chuẩn và lệnh `defaults`.
"""
import os
import plistlib
import subprocess
import sys
import tempfile

SYSTEM_PREFIXES = ("NSNav", "NSOSP", "NSWindow Frame ")


def read(domain):
    """Nội dung miền qua cfprefsd; miền chưa có trả dict rỗng."""
    out = subprocess.run(["defaults", "export", domain, "-"], capture_output=True, check=True).stdout
    return plistlib.loads(out) if out.strip() else {}


def snapshot(domain, path):
    with open(path, "wb") as handle:
        plistlib.dump(read(domain), handle)


def restore(domain, path):
    """Trả (khoá hệ thống đã trả lại, khoá khác bị đổi)."""
    with open(path, "rb") as handle:
        before = plistlib.load(handle)
    now = read(domain)
    missing = object()
    changed = sorted(key for key in set(before) | set(now) if before.get(key, missing) != now.get(key, missing))
    restored, other = [], []
    for key in changed:
        if not key.startswith(SYSTEM_PREFIXES):
            other.append(key)
            continue
        if key in before:
            value = plistlib.dumps(before[key]).decode("utf-8")  # `defaults write` nhận giá trị dạng plist, giữ đúng kiểu
            subprocess.run(["defaults", "write", domain, key, value], capture_output=True, check=True)
        else:
            subprocess.run(["defaults", "delete", domain, key], capture_output=True, check=True)
        restored.append(key)
    return restored, other


def selftest():
    domain = "local.bipro.prefsguard-selftest"
    run = lambda *args: subprocess.run(["defaults", *args], capture_output=True, check=False)
    run("delete", domain)
    try:
        run("write", domain, "bipro.language", "-string", "en")
        run("write", domain, "NSOSPLastRootDirectory", "-data", "00ff10")
        run("write", domain, "NSNavPanelExpandedSizeForOpenMode", "-string", "{800, 448}")
        run("write", domain, "NSNavLastUserSetHideExtensionButtonState", "-bool", "false")
        original = read(domain)
        with tempfile.TemporaryDirectory() as tmp:
            shot = os.path.join(tmp, "before.plist")
            snapshot(domain, shot)

            # Chỉ khoá hệ thống đổi (sửa, thêm, xoá): trả đúng như cũ, không báo lỗi.
            run("write", domain, "NSOSPLastRootDirectory", "-data", "abcdef")
            run("write", domain, "NSWindow Frame GoToSheet", "-string", "1 2 3 4")
            run("delete", domain, "NSNavPanelExpandedSizeForOpenMode")
            run("write", domain, "NSNavLastUserSetHideExtensionButtonState", "-bool", "true")
            restored, other = restore(domain, shot)
            assert other == [], other
            assert sorted(restored) == ["NSNavLastUserSetHideExtensionButtonState", "NSNavPanelExpandedSizeForOpenMode",
                                        "NSOSPLastRootDirectory", "NSWindow Frame GoToSheet"], restored
            assert read(domain) == original, read(domain)

            # Khoá của app đổi: báo tên, giữ nguyên giá trị hiện tại; khoá hệ thống vẫn được trả.
            run("write", domain, "bipro.language", "-string", "vi")
            run("write", domain, "lastWorkspace", "-string", "table")
            run("write", domain, "NSOSPLastRootDirectory", "-data", "abcdef")
            restored, other = restore(domain, shot)
            assert other == ["bipro.language", "lastWorkspace"], other
            assert restored == ["NSOSPLastRootDirectory"], restored
            now = read(domain)
            assert now["bipro.language"] == "vi" and now["lastWorkspace"] == "table", now
            assert now["NSOSPLastRootDirectory"] == original["NSOSPLastRootDirectory"], now

            # Không đổi gì.
            snapshot(domain, shot)
            assert restore(domain, shot) == ([], [])
    finally:
        run("delete", domain)
    print("✓ ui_prefs_guard selftest đạt")


def main(argv):
    if len(argv) == 2 and argv[1] == "selftest":
        selftest()
        return 0
    if len(argv) != 4 or argv[1] not in ("snapshot", "restore"):
        print(__doc__)
        return 2
    command, domain, path = argv[1:]
    if command == "snapshot":
        snapshot(domain, path)
        return 0
    restored, other = restore(domain, path)
    if restored:
        print("  Đã trả lại khoá hộp thoại/cửa sổ của macOS: " + ", ".join(restored))
    if other:
        print("✗ Cài đặt thật của người dùng đã bị đổi (SC-007): " + ", ".join(other))
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
