#!/usr/bin/env python3
"""Nhập kết quả quét Ribbon (dòng `RIBBON|…` trong log của `ui-test.sh --keep`) vào sổ phủ `docs/ui-test/COVERAGE.tsv`.

    python3 scripts/ui_ribbon_import.py <run.log> [--apply]

Không có `--apply`: chỉ in bảng tóm tắt và các nút "bấm mà không phản hồi" (`none`), không ghi sổ.
Với `--apply`: điền `status=covered`, `test=UI-RIB-<workspace>-<tab>`, `expect=opens:…|state:…` cho nút bấm được.
Nút vô hiệu có chủ ý, nút bỏ qua (`skipped`) và nút vô hiệu ở nền quét vẫn `pending` để bước sau xử lý.
Chỉ dùng thư viện chuẩn.
"""
import os
import re
import sys
from collections import OrderedDict, defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ui_coverage as u  # noqa: E402

PRIORITY = ["sheet", "popover", "menu", "window", "toggle", "text-change", "ui-change", "none"]
EXPECT = {"sheet": "opens:sheet", "popover": "opens:popover", "menu": "opens:menu", "window": "opens:window",
          "toggle": "state:toggle", "text-change": "content:editor text changes", "ui-change": "state:changed"}


def parse(paths):
    """Gộp nhiều log; log đứng sau ghi đè log đứng trước cho cùng (workspace, tab, id, nền)."""
    seen = defaultdict(dict)  # (ws, tab, id) -> {background: (enabled, kind)}
    lines = []
    for path in paths:
        lines.extend(open(path, encoding="utf-8", errors="replace").read().splitlines())
    for line in lines:
        match = re.match(r"^RIBBON\|([^|]*)\|([^|]*)\|([^|]*)\|([AB])\|([^|]*)\|([^|]*)", line.strip())
        if match:
            ws, tab, ident, bg, enabled, kind = match.groups()
            seen[(ws, tab, ident)][bg] = (enabled, kind)
    return seen


reasons = {}


def parse_tooltips(paths):
    """Dòng `TOOLTIP|ws|tab|id|ok|mismatch|…`: kết quả kiểm tooltip của nút vô hiệu có chủ ý."""
    result = {}
    for path in paths:
        for line in open(path, encoding="utf-8", errors="replace").read().splitlines():
            parts = line.strip().split("|")
            if len(parts) >= 5 and parts[0] == "TOOLTIP":
                result[(parts[1], parts[2], parts[3])] = (parts[4], parts[5] if len(parts) > 5 else "")
                reasons[(parts[1], parts[2], parts[3])] = parts[6] if len(parts) > 6 else ""
    return result


def best(entries):
    kinds = [k for (_, k) in entries.values() if k in PRIORITY]
    if kinds:
        return min(kinds, key=PRIORITY.index)
    states = {e for (e, _) in entries.values()}
    if "missing" in states:
        return "missing"
    if any(k == "flow" for (_, k) in entries.values()):
        return "flow"
    return "disabled"


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    seen = parse([a for a in argv[1:] if not a.startswith("--")])
    apply = "--apply" in argv
    rows, _ = u.read_ledger()
    summary = defaultdict(int)
    noresponse, missing, other = [], [], []
    for (ws, tab, ident), entries in sorted(seen.items()):
        kind = best(entries)
        summary[kind] += 1
        key = ("ribbon", ident, f"{ws}/{tab}")
        if kind == "none":
            noresponse.append(key)
            if apply and key in rows:
                rows[key].update(status="quarantined", test="UI-RIB-" + ws + "-" + tab,
                                 reason="Bấm ở bộ quét mà không thấy phản hồi nhìn thấy được (hộp/menu/cửa sổ/đổi ảnh/đổi số visual); "
                                        "cần xem tay xem là lỗi hay hiệu ứng vô hình (xem evidence/ribbon-noresponse.md)")
        elif kind == "missing":
            missing.append(key)
        elif kind in EXPECT and apply and key in rows:
            rows[key].update(status="covered", test=f"UI-RIB-{ws}-{tab}", expect=EXPECT[kind])
        elif kind not in EXPECT:
            other.append((key, kind))
    print("Phân loại:", dict(summary))
    print(f"\nBấm mà không phản hồi (none): {len(noresponse)}")
    for key in noresponse:
        print("  -", u.fmt(key))
    print(f"\nKhông thấy nút (missing): {len(missing)}")
    for key in missing:
        print("  -", u.fmt(key))
    tooltips = parse_tooltips([a for a in argv[1:] if not a.startswith("--")])
    def norm(text):
        return "".join("i" if c in "l1|" else ("o" if c == "0" else c) for c in text.lower() if c.isalnum())

    # Nhận dạng chữ đọc sai ký hiệu ⌘ (thành "HC", "2F"…): so lại bằng phần đuôi của lý do (không chứa ký hiệu).
    for key, (status, text) in list(tooltips.items()):
        if status != "ok" and text and norm(reasons.get(key, "")[-24:]) and norm(reasons[key][-24:]) in norm(text):
            tooltips[key] = ("ok", text)
    bad = [(k, v) for k, v in tooltips.items() if v[0] != "ok"]
    print(f"\nTooltip nút vô hiệu: {len(tooltips) - len(bad)} đạt, {len(bad)} lệch")
    for (ws, tab, ident), (_, text) in bad:
        print(f"  - ribbon:{ident} [{ws}/{tab}]: đọc được \"{text}\"")
    if apply:
        for (ws, tab, ident), (status, _) in tooltips.items():
            key = ("ribbon", ident, f"{ws}/{tab}")
            if status == "ok" and key in rows:
                rows[key].update(status="disabled-by-design", test=f"UI-RIB-{ws}-{tab}")
        u.write_ledger(rows)
        print("\n✓ Đã ghi sổ phủ")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
