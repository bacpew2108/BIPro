#!/usr/bin/env python3
"""Đặt trạng thái cho nhiều mục sổ phủ cùng lúc (docs/ui-test/COVERAGE.tsv).

    python3 scripts/ui_ledger_set.py --status covered --test UI-PAGE-001 [--expect "..."] [--reason "..."] kind:id[:ngữ cảnh] …

`ngữ cảnh` bỏ trống = mọi mục cùng kind:id. Mục không tồn tại thì báo lỗi và không ghi gì. Chỉ dùng thư viện chuẩn.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ui_coverage as u  # noqa: E402


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--status", required=True, choices=["covered", "disabled-by-design", "quarantined", "exempt", "pending"])
    parser.add_argument("--test", default="")
    parser.add_argument("--expect", default="")
    parser.add_argument("--reason", default="")
    parser.add_argument("keys", nargs="+")
    args = parser.parse_args()
    rows, _ = u.read_ledger()
    chosen = []
    for spec in args.keys:
        parts = spec.split(":", 2)
        kind, ident = parts[0], parts[1]
        ctx = parts[2] if len(parts) > 2 else None
        hits = [k for k in rows if k[0] == kind and k[1] == ident and (ctx is None or k[2] == ctx)]
        if not hits:
            print(f"✗ Không có mục {spec}")
            return 1
        chosen.extend(hits)
    for key in chosen:
        rows[key].update(status=args.status, test=args.test, expect=args.expect, reason=args.reason)
    u.write_ledger(rows)
    print(f"✓ Đã đặt {len(chosen)} mục thành {args.status} ({args.test})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
