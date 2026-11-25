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
    if apply:
        u.write_ledger(rows)
        print("\n✓ Đã ghi sổ phủ")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
