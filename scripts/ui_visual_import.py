#!/usr/bin/env python3
"""Nhập kết quả quét visual (Phase 10) vào sổ phủ `docs/ui-test/COVERAGE.tsv`.

    python3 scripts/ui_visual_import.py <run.log> [<run.log> …] [--apply]

Đọc dòng `VISUAL|loại|cách chèn|chèn|vẽ|đổi|xoá|hoàn tác|giây` và `TOOLTIP|visual|gallery|loại|ok|…` trong log của
`ui-test.sh --keep`. Không có `--apply`: chỉ in bảng tóm tắt. Với `--apply`:
  - chèn + xoá + hoàn tác đều `yes` → `covered` (`expect` ghi rõ vẽ/đổi loại);
  - chèn được nhưng xoá/hoàn tác hỏng, hoặc không chèn được → `quarantined`;
  - ô chưa hỗ trợ có tooltip khớp → `disabled-by-design`.
Chỉ dùng thư viện chuẩn.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ui_coverage as u  # noqa: E402

FAMILY = {}
# Loại không có ô riêng: cùng một ô với loại khác (`VisualCatalog.matches`: Stacked bar chart ghi `barChart`).
ALIAS = {"stackedBarChart": "barChart"}


def family(vis_id):
    import re
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "UITests", "BIProUITests", "Sweeps", "VisualSweepTests.swift")
    if not FAMILY:
        text = open(path, encoding="utf-8").read()
        for name, key in (("charts", "charts"), ("dataVisuals", "data"), ("moreVisuals", "more"), ("unsupported", "unsupported")):
            m = re.search(r"static let %s = \[(.*?)\]" % name, text, re.S)
            for item in re.findall(r'"(\w+)"', m.group(1)):
                FAMILY[item] = key
    return FAMILY.get(vis_id, "other")


def main(argv):
    paths = [a for a in argv[1:] if not a.startswith("--")]
    if not paths:
        print(__doc__)
        return 2
    apply = "--apply" in argv
    visuals, tooltips = {}, {}
    for path in paths:
        for line in open(path, encoding="utf-8", errors="replace").read().splitlines():
            parts = line.strip().split("|")
            if parts[0] == "VISUAL" and len(parts) >= 8:
                visuals[parts[1]] = parts[2:]
            elif parts[0] == "TOOLTIP" and len(parts) >= 5 and parts[1] == "visual":
                tooltips[parts[3]] = (parts[4], parts[5] if len(parts) > 5 else "")
    rows, _ = u.read_ledger()
    problems, covered, undrawn, unchanged = [], 0, [], []
    for vis_id, (via, ins, drawn, changed, deleted, undone, *_rest) in sorted(visuals.items()):
        key = ("visual", vis_id, "gallery")
        ok = ins == "yes" and deleted == "yes" and undone == "yes"
        if not ok:
            problems.append((vis_id, f"chèn={ins} xoá={deleted} hoàn tác={undone}"))
        if drawn == "no":
            undrawn.append(vis_id)
        if changed == "no":
            unchanged.append(vis_id)
        if apply and key in rows:
            if ok:
                expect = f"inserts:{via}|draws:{drawn}|changeType:{changed}|delete+undo"
                rows[key].update(status="covered", test=f"UI-VIS-{family(vis_id)}", expect=expect, reason="")
                covered += 1
            else:
                rows[key].update(status="quarantined", test=f"UI-VIS-{family(vis_id)}",
                                 reason=f"Quét visual: chèn={ins} xoá={deleted} hoàn tác={undone} (xem evidence/new-bugs.md)")
    for alias, target in ALIAS.items():
        key = ("visual", alias, "gallery")
        if target in visuals and visuals[target][2] and key in rows and apply:
            via, ins, drawn, changed, deleted, undone, *_ = visuals[target]
            if ins == "yes" and deleted == "yes" and undone == "yes":
                rows[key].update(status="covered", test=f"UI-VIS-{family(target)}", reason="",
                                 expect=f"alias:{target} (cùng ô Visualizations; {target} đã quét)")
                covered += 1
    bad_tips = []
    for vis_id, (status, text) in sorted(tooltips.items()):
        key = ("visual", vis_id, "gallery")
        if status == "ok":
            if apply and key in rows:
                rows[key].update(status="disabled-by-design", test="UI-VIS-unsupported", reason="")
        else:
            bad_tips.append((vis_id, text))
    print(f"Loại đã quét: {len(visuals)} · đạt chèn/xoá/hoàn tác: {len(visuals) - len(problems)} · tooltip ô vô hiệu: {len(tooltips)} ({len(bad_tips)} lệch)")
    for vis_id, why in problems:
        print(f"  ✗ {vis_id}: {why}")
    if undrawn:
        print("  Chèn được nhưng chưa vẽ nội dung với công thức chung (operation + amount):", ", ".join(undrawn))
    if unchanged:
        print("  Đổi loại không thành:", ", ".join(unchanged))
    for vis_id, text in bad_tips:
        print(f"  ✗ tooltip {vis_id}: đọc được \"{text}\"")
    if apply:
        u.write_ledger(rows)
        print("✓ Đã ghi sổ phủ")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
