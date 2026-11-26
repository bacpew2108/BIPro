#!/usr/bin/env python3
"""Sổ phủ UI test (Phase I): kiểm `docs/ui-test/COVERAGE.tsv` khớp với mã nguồn.

Hợp đồng: specs/017-i-ui-test-xcode/contracts/coverage-ledger.md. Chỉ dùng thư viện chuẩn của Python.

    python3 scripts/ui_coverage.py check [--final] [--no-regen]
    python3 scripts/ui_coverage.py report
    python3 scripts/ui_coverage.py skeleton
    python3 scripts/ui_coverage.py selftest
"""
import csv
import json
import os
import re
import subprocess
import sys
import tempfile
from collections import Counter, OrderedDict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "docs/ui-test/COVERAGE.tsv")
CATALOG = os.path.join(ROOT, "build/ui-test/catalog.json")
SOURCES = os.path.join(ROOT, "Sources/BIPro")
UITESTS = os.path.join(ROOT, "UITests")
DUMP_TEST = os.path.join(ROOT, "Tests/BIProTests/PhaseI/RibbonCatalogDumpTests.swift")

COLUMNS = ["kind", "id", "context", "status", "source", "test", "expect", "reason"]
STATUSES = {"pending", "covered", "disabled-by-design", "quarantined", "exempt"}
KINDS = {"ribbon", "container", "visual", "shortcut", "workspace", "connector", "area", "dialog", "pqribbon"}
EXEMPT_CAP = 0.10


# ---------------------------------------------------------------- nguồn thật (mã nguồn)

def newest_mtime(*paths):
    newest = 0.0
    for base in paths:
        if os.path.isfile(base):
            newest = max(newest, os.path.getmtime(base))
            continue
        for dirpath, _, files in os.walk(base):
            for name in files:
                if name.endswith(".swift"):
                    newest = max(newest, os.path.getmtime(os.path.join(dirpath, name)))
    return newest


def ensure_catalog(regen=True):
    """Sinh lại catalog.json bằng test Swift nếu thiếu hoặc cũ hơn mã nguồn (để thêm lệnh mới là `check` thấy ngay)."""
    stale = (not os.path.exists(CATALOG)) or (os.path.getmtime(CATALOG) < newest_mtime(SOURCES, DUMP_TEST))
    if stale and regen:
        print("→ Sinh build/ui-test/catalog.json (swift test --filter RibbonCatalogDumpTests)…", file=sys.stderr)
        result = subprocess.run(["swift", "test", "--no-parallel", "--filter", "RibbonCatalogDumpTests"], cwd=ROOT,
                                capture_output=True, text=True)
        # Test khoá số lượng có thể trượt (thêm lệnh mới) mà catalog vẫn được ghi: chỉ coi là hỏng khi catalog không được làm mới.
        fresh = os.path.exists(CATALOG) and os.path.getmtime(CATALOG) >= newest_mtime(SOURCES, DUMP_TEST)
        if not fresh:
            sys.stderr.write(result.stdout[-2000:] + result.stderr[-2000:])
            raise SystemExit("✗ Không sinh được catalog.json (lỗi biên dịch?)")
    elif not os.path.exists(CATALOG):
        raise SystemExit("✗ Thiếu build/ui-test/catalog.json (chạy: swift test --filter RibbonCatalogDumpTests)")


def mods_text(text):
    found = []
    for name, short in (("command", "cmd"), ("shift", "shift"), ("option", "opt"), ("control", "ctrl")):
        if re.search(r"\." + name + r"\b", text):
            found.append(short)
    return found


def scan_shortcuts(sources=SOURCES):
    """Rút phím tắt từ `keyboardShortcut(`, `onKeyPress`, `onDeleteCommand`, `onExitCommand`.

    `.defaultAction` / `.cancelAction` (Enter/Esc của hộp thoại) không quét ở đây: gom theo hộp, ghi tay (source=manual).
    Trả `{(kind,id,context): meta}` với kind=shortcut, context = đường dẫn tệp tính từ Sources/BIPro.
    """
    items = OrderedDict()
    for dirpath, _, files in sorted(os.walk(sources)):
        for name in sorted(files):
            if not name.endswith(".swift"):
                continue
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, sources)
            text = open(path, encoding="utf-8").read()
            for match in re.finditer(r"keyboardShortcut\(\s*([^),]+)(?:,\s*modifiers:\s*([^)]*\]|[^)]*))?\)", text):
                key = match.group(1).strip()
                if key in (".defaultAction", ".cancelAction"):
                    continue
                key = key.strip('"') if key.startswith('"') else key.lstrip(".")
                mods = mods_text(match.group(2) or "")
                ident = "+".join(mods + [key.lower()])
                items[("shortcut", ident, rel)] = {"source": "code"}
            for match in re.finditer(r"onKeyPress\(\s*keys:\s*\[([^\]]*)\]", text):
                for key in re.findall(r"\.(\w+)", match.group(1)):
                    items[("shortcut", key, rel)] = {"source": "code"}
            if re.search(r"\.onDeleteCommand\b", text):
                items[("shortcut", "delete", rel)] = {"source": "code"}
            if re.search(r"\.onExitCommand\b", text):
                items[("shortcut", "escape", rel)] = {"source": "code"}
    return items


def expected_items(catalog, shortcuts):
    """Các mục mà mã nguồn đòi sổ phải có: `{(kind,id,context): meta}`."""
    items = OrderedDict()
    for row in catalog["ribbon"]:
        kind = "container" if row["kind"] == "container" else "ribbon"
        meta = {"source": "code", "availability": row["availability"], "reason": row["disabledReasonEn"]}
        items[(kind, row["id"], f'{row["workspace"]}/{row["tab"]}')] = meta
    for visual in catalog["visual"]:
        items[("visual", visual["id"], "gallery")] = {
            "source": "code", "availability": "always" if visual["supported"] else "alwaysDisabled", "reason": visual["reasonEn"]}
    for name in catalog["workspace"]:
        items[("workspace", name, "app")] = {"source": "code"}
    for name in catalog["connector"]:
        items[("connector", name, "getdata")] = {"source": "code"}
    for row in catalog.get("pqribbon", []):  # Ribbon Power Query (Phase J)
        items[("pqribbon", row["id"], row["tab"])] = {
            "source": "code", "availability": row["availability"], "reason": row["disabledReasonEn"]}
    items.update(shortcuts)
    return items


# ---------------------------------------------------------------- sổ

def read_ledger(path=LEDGER):
    rows = OrderedDict()
    dups = []
    with open(path, encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)
        header = reader.fieldnames or []
        if header != COLUMNS:
            raise SystemExit(f"✗ Tiêu đề sổ sai: {header} (cần {COLUMNS})")
        for line_no, row in enumerate(reader, start=2):
            clean = {c: (row.get(c) or "").strip() for c in COLUMNS}
            if not clean["kind"]:
                continue
            key = (clean["kind"], clean["id"], clean["context"])
            clean["_line"] = line_no
            if key in rows:
                dups.append((key, line_no))
            rows[key] = clean
    return rows, dups


def write_ledger(rows, path=LEDGER):
    with open(path, "w", encoding="utf-8", newline="") as handle:
        handle.write("\t".join(COLUMNS) + "\n")
        for row in rows.values():
            handle.write("\t".join((row.get(c) or "").replace("\t", " ").replace("\n", " ") for c in COLUMNS) + "\n")


def ui_test_text(root=UITESTS):
    chunks = []
    for dirpath, _, files in os.walk(root):
        for name in files:
            if name.endswith(".swift"):
                chunks.append(open(os.path.join(dirpath, name), encoding="utf-8").read())
    return "\n".join(chunks)


def fmt(key):
    return f"{key[0]}:{key[1]} [{key[2]}]"


def check(expected, rows, dups, ui_text, final=False):
    """Trả danh sách lỗi (rỗng = đạt)."""
    errors = []
    for key, line in dups:
        errors.append(f"Khoá trùng trong sổ (dòng {line}): {fmt(key)}")
    for key in expected:  # 1. mã có mà sổ không có
        if key not in rows:
            errors.append(f"Mã nguồn có mà sổ thiếu: {fmt(key)}")
    for key, row in rows.items():  # 2. mồ côi
        if row["source"] == "code" and key not in expected:
            errors.append(f"Mục source=code không còn trong mã nguồn (mồ côi): {fmt(key)}")
        if row["kind"] not in KINDS:
            errors.append(f"kind lạ ở dòng {row['_line']}: {row['kind']}")
        if row["status"] not in STATUSES:
            errors.append(f"status lạ ở dòng {row['_line']}: {row['status']}")
        if row["source"] not in ("code", "manual"):
            errors.append(f"source lạ ở dòng {row['_line']}: {row['source']}")
    for key, row in rows.items():
        status = row["status"]
        if status in ("covered", "disabled-by-design"):  # 3
            if not row["test"] or not row["expect"]:
                errors.append(f"{status} thiếu test/expect: {fmt(key)}")
            else:
                for test in re.split(r"[,;]\s*", row["test"]):
                    if test and test not in ui_text:
                        errors.append(f"test `{test}` không có trong UITests/: {fmt(key)}")
        if status in ("quarantined", "exempt") and not row["reason"]:  # 4
            errors.append(f"{status} thiếu reason: {fmt(key)}")
        if status == "pending" and final:  # 5b
            errors.append(f"Còn pending ở --final: {fmt(key)}")
        meta = expected.get(key)  # 6
        if meta and "availability" in meta:
            if status == "disabled-by-design" and meta["availability"] != "alwaysDisabled":
                errors.append(f"disabled-by-design nhưng nút không luôn vô hiệu trong mã: {fmt(key)}")
            if status == "covered" and meta["availability"] == "alwaysDisabled":
                errors.append(f"covered nhưng nút luôn vô hiệu (phải là disabled-by-design): {fmt(key)}")
            if status == "disabled-by-design" and not row["expect"].startswith("tooltip:"):
                errors.append(f"disabled-by-design phải có expect=tooltip:…: {fmt(key)}")
    counted = [r for k, r in rows.items() if k[0] != "container"]  # 5
    exempt = [r for r in counted if r["status"] == "exempt"]
    if counted and len(exempt) > EXEMPT_CAP * len(counted):
        errors.append(f"exempt vượt trần {int(EXEMPT_CAP * 100)}%: {len(exempt)}/{len(counted)}")
    return errors


def skeleton_rows(expected, rows):
    """Thêm dòng `pending` cho mục còn thiếu, giữ nguyên dòng cũ."""
    added = 0
    for key, meta in expected.items():
        if key in rows:
            continue
        expect = f"tooltip:{meta['reason']}" if meta.get("availability") == "alwaysDisabled" and meta.get("reason") else ""
        rows[key] = {"kind": key[0], "id": key[1], "context": key[2], "status": "pending", "source": meta["source"],
                     "test": "", "expect": expect, "reason": ""}
        added += 1
    return added


def report(rows):
    kinds = sorted({k[0] for k in rows})
    print(f"Tổng số mục: {len(rows)}")
    print(f"{'kind':<10}" + "".join(f"{s:>20}" for s in sorted(STATUSES)))
    for kind in kinds:
        counts = Counter(r["status"] for k, r in rows.items() if k[0] == kind)
        print(f"{kind:<10}" + "".join(f"{counts.get(s, 0):>20}" for s in sorted(STATUSES)))
    for status in ("quarantined", "exempt"):
        listed = [(k, r) for k, r in rows.items() if r["status"] == status]
        if listed:
            print(f"\n{status} ({len(listed)}):")
            for key, row in listed:
                print(f"  - {fmt(key)}: {row['reason']}")
    pending = [k for k, r in rows.items() if r["status"] == "pending"]
    print(f"\npending còn lại: {len(pending)}")


# ---------------------------------------------------------------- lệnh

def load_expected(regen=True):
    ensure_catalog(regen=regen)
    with open(CATALOG, encoding="utf-8") as handle:
        catalog = json.load(handle)
    return expected_items(catalog, scan_shortcuts())


def cmd_check(args):
    final = "--final" in args
    expected = load_expected(regen="--no-regen" not in args)
    rows, dups = read_ledger()
    errors = check(expected, rows, dups, ui_test_text(), final=final)
    if errors:
        print(f"✗ Sổ phủ không khớp ({len(errors)} lỗi):")
        for error in errors[:80]:
            print("  -", error)
        if len(errors) > 80:
            print(f"  … và {len(errors) - 80} lỗi nữa")
        return 1
    pending = sum(1 for r in rows.values() if r["status"] == "pending")
    print(f"✓ Sổ phủ khớp mã nguồn: {len(rows)} mục, {pending} pending" + (" (--final)" if final else ""))
    return 0


def cmd_report(_):
    rows, _ = read_ledger()
    report(rows)
    return 0


def cmd_skeleton(_):
    expected = load_expected()
    rows, _ = read_ledger()
    added = skeleton_rows(expected, rows)
    write_ledger(rows)
    print(f"✓ Thêm {added} dòng pending; sổ có {len(rows)} mục")
    return 0


# ---------------------------------------------------------------- tự kiểm

def selftest():
    def row(kind, ident, ctx, status="covered", source="code", test="UI-X-1", expect="state:ok", reason=""):
        return (kind, ident, ctx), {"kind": kind, "id": ident, "context": ctx, "status": status, "source": source,
                                    "test": test, "expect": expect, "reason": reason, "_line": 2}

    ui = "// UI-X-1\n"
    exp = OrderedDict([(("ribbon", "a", "report/home"), {"source": "code", "availability": "always"}),
                       (("ribbon", "dis", "report/home"), {"source": "code", "availability": "alwaysDisabled", "reason": "no"})])

    def base():
        return OrderedDict([row("ribbon", "a", "report/home"),
                            row("ribbon", "dis", "report/home", "disabled-by-design", expect="tooltip:no")])

    def has(errors, text):
        return any(text in e for e in errors)

    failures = []

    def expect(name, cond):
        if not cond:
            failures.append(name)

    expect("đủ → đạt", check(exp, base(), [], ui) == [])
    rows = base(); del rows[("ribbon", "a", "report/home")]
    expect("thiếu mục", has(check(exp, rows, [], ui), "sổ thiếu: ribbon:a"))
    rows = base(); rows.update([row("ribbon", "ghost", "report/home")])
    expect("mồ côi code", has(check(exp, rows, [], ui), "mồ côi"))
    rows = base(); rows.update([row("area", "table-view", "app", source="manual")])
    expect("manual không mồ côi", check(exp, rows, [], ui) == [])
    rows = base(); rows[("ribbon", "a", "report/home")]["test"] = ""
    expect("thiếu test", has(check(exp, rows, [], ui), "thiếu test/expect"))
    rows = base(); rows[("ribbon", "a", "report/home")]["test"] = "UI-NOPE-9"
    expect("test không tồn tại", has(check(exp, rows, [], ui), "không có trong UITests"))
    rows = base(); rows[("ribbon", "a", "report/home")].update(status="quarantined", test="", expect="")
    expect("quarantined thiếu reason", has(check(exp, rows, [], ui), "thiếu reason"))
    rows = base(); rows[("ribbon", "a", "report/home")].update(status="exempt", reason="x")
    expect("exempt vượt trần", has(check(exp, rows, [], ui), "vượt trần"))
    rows = base(); rows[("ribbon", "a", "report/home")].update(status="pending", test="", expect="")
    expect("pending hợp lệ ở chế độ thường", check(exp, rows, [], ui) == [])
    expect("pending bị cấm ở --final", has(check(exp, rows, [], ui, final=True), "Còn pending"))
    rows = base(); rows[("ribbon", "dis", "report/home")]["status"] = "covered"
    expect("covered nhưng luôn vô hiệu", has(check(exp, rows, [], ui), "phải là disabled-by-design"))
    rows = base(); rows[("ribbon", "a", "report/home")]["status"] = "disabled-by-design"
    expect("disabled-by-design nhưng bật được", has(check(exp, rows, [], ui), "không luôn vô hiệu"))
    expect("khoá trùng", has(check(exp, base(), [(("ribbon", "a", "report/home"), 9)], ui), "Khoá trùng"))
    rows = OrderedDict(); added = skeleton_rows(exp, rows)
    expect("skeleton sinh pending + tooltip", added == 2 and rows[("ribbon", "dis", "report/home")]["expect"] == "tooltip:no"
           and all(r["status"] == "pending" for r in rows.values()))

    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "A.swift")
        with open(src, "w", encoding="utf-8") as handle:
            handle.write('Button("") {}.keyboardShortcut("z", modifiers: [.command, .shift])\n'
                         'Button("") {}.keyboardShortcut(.return, modifiers: .command)\n'
                         'Button("") {}.keyboardShortcut(.cancelAction)\n'
                         '.onKeyPress(keys: [.leftArrow, .escape], phases: [.down]) { _ in .ignored }\n'
                         '.onDeleteCommand { }\n')
        found = {k[1] for k in scan_shortcuts(tmp)}
    expect("quét phím tắt", found == {"cmd+shift+z", "cmd+return", "leftArrow", "escape", "delete"})

    if failures:
        print("✗ selftest trượt:", ", ".join(failures))
        return 1
    print("✓ selftest đạt (17 tình huống)")
    return 0


def main(argv):
    if len(argv) < 2 or argv[1] not in ("check", "report", "skeleton", "selftest"):
        print(__doc__)
        return 2
    commands = {"check": cmd_check, "report": cmd_report, "skeleton": cmd_skeleton, "selftest": lambda _: selftest()}
    return commands[argv[1]](argv[2:])


if __name__ == "__main__":
    sys.exit(main(sys.argv))
