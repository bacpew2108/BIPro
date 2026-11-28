import sys, pathlib, math
def load(p, kind):
    lines = p.read_text(encoding="utf-8-sig").replace("\r", "").rstrip("\n").split("\n")
    head = lines[0].split("\t")
    rows = []
    for line in lines[1:]:
        vals = line.split("\t")
        out = []
        for v in vals:
            if v in ("∅", "NULL"): out.append(None)
            elif v.startswith(("n:", "d:")): out.append(("num", float(v[2:])))
            elif v.startswith("b:"): out.append(("bool", v[2:].upper()))
            else: out.append(("str", v[2:] if v.startswith("s:") else v))
        rows.append(out)
    return head, rows
def same(a, b):
    if a is None or b is None: return a is None and b is None
    if a[0] == "num" and b[0] == "num": return math.isclose(a[1], b[1], rel_tol=0, abs_tol=2e-9)
    return a == b
exp = pathlib.Path(sys.argv[1]); got = pathlib.Path(sys.argv[2])
ignore = set(sys.argv[3].split(',')) if len(sys.argv) > 3 else set()   # cột có khác biệt đã biết
bad = 0
for f in sorted(exp.glob("*.tsv")):
    g = got / f.name
    if not g.exists(): print(f"{f.stem}: THIẾU"); bad += 1; continue
    eh, er = load(f, "e"); gh, gr = load(g, "g")
    problems = []
    if sorted(eh) != sorted(gh): problems.append(f"cột {eh} ≠ {gh}")
    else:
        order = [gh.index(c) for c in eh]
        gr = [[r[i] for i in order] for r in gr]
        if len(er) != len(gr): problems.append(f"số dòng BI Pro {len(er)} ≠ Desktop {len(gr)}")
        else:
            key = lambda r: str([(None if v is None else (v[0], round(v[1], 6) if v[0] == "num" else v[1])) for v in r])
            a, b = sorted(er, key=key), sorted(gr, key=key)
            for i, (x, y) in enumerate(zip(a, b)):
                for c, (u, v) in enumerate(zip(x, y)):
                    if eh[c] not in ignore and not same(u, v): problems.append(f"dòng {i} [{eh[c]}]: BI Pro {u} ≠ Desktop {v}")
    if problems:
        bad += 1; print(f"{f.stem}:"); [print("   ", p) for p in problems[:8]]
        if len(problems) > 8: print(f"    … và {len(problems) - 8} chỗ nữa")
    else: print(f"{f.stem}: khớp")
print("bảng lệch:", bad)
