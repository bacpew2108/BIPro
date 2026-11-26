#!/usr/bin/env python3
"""Tóm tắt signpost kéo visual từ `log stream --signpost --style ndjson` (`docs/ui-test/PERFORMANCE.md`).

    python3 scripts/ui_perf_summary.py <signposts.ndjson> [--warmup 2] [--ns-per-tick 41.6667]
    python3 scripts/ui_perf_summary.py selftest

Mỗi tiến trình app (một ca đo) được tính riêng. Một "cú kéo" là chuỗi sự kiện cách nhau không quá 0,4 s; `--warmup` cú đầu
(lượt làm nóng của XCTest) bị bỏ. Chỉ dùng thư viện chuẩn.
"""
import datetime
import json
import math
import sys

NS_PER_TICK = 125 / 3  # đơn vị `machTimestamp` trên Apple Silicon
GAP = 0.4


def stats(values):
    """{n, avg, p95, max} (ms), hoặc None khi không có giá trị."""
    if not values:
        return None
    values = sorted(values)
    return {"n": len(values), "avg": sum(values) / len(values), "p95": values[math.ceil(0.95 * len(values)) - 1], "max": values[-1]}


def summarize(lines, warmup=2, ns_per_tick=NS_PER_TICK):
    """{pid: {"drags": số cú tính, tên khoảng: {"start", "middle", "drop": stats}}}, theo thứ tự xuất hiện."""
    begun, spans = {}, {}  # spans[pid] = [(giờ bắt đầu, tên, ms)]
    for line in lines:
        if not line.startswith("{"):
            continue
        event = json.loads(line)
        pid, name, kind = event["processID"], event["signpostName"], event.get("signpostType")
        key = (pid, name, event.get("signpostID"))
        if kind == "begin":
            stamp = datetime.datetime.strptime(event["timestamp"][:26], "%Y-%m-%d %H:%M:%S.%f")
            begun[key] = (stamp, event["machTimestamp"])
        elif kind == "end" and key in begun:
            stamp, ticks = begun.pop(key)
            spans.setdefault(pid, []).append((stamp, name, (event["machTimestamp"] - ticks) * ns_per_tick / 1e6))
    result = {}
    for pid, items in spans.items():
        items.sort(key=lambda item: item[0])
        drags, last = [], None
        for stamp, name, ms in items:
            if last is None or (stamp - last).total_seconds() > GAP:
                drags.append([])
            drags[-1].append((name, ms))
            last = stamp
        drags = drags[warmup:]
        if not drags:
            continue
        data = {"drags": len(drags)}
        for name in sorted({name for drag in drags for name, _ in drag}):
            per_drag = [[ms for other, ms in drag if other == name] for drag in drags]
            per_drag = [values for values in per_drag if values]
            data[name] = {"start": stats([v[0] for v in per_drag]),
                          "middle": stats([ms for v in per_drag for ms in v[1:-1]]),
                          "drop": stats([v[-1] for v in per_drag if len(v) > 1])}
        result[pid] = data
    return result


def report(result):
    out = []
    for pid, data in result.items():
        out.append(f"pid={pid} · {data['drags']} cú kéo")
        for name, phases in data.items():
            if name == "drags":
                continue
            for phase, label in (("start", "khung đầu"), ("middle", "khung giữa"), ("drop", "khung thả")):
                s = phases[phase]
                if s:
                    out.append(f"  {name:20} {label:10} n={s['n']:4} trung bình={s['avg']:7.2f} p95={s['p95']:7.2f} chậm nhất={s['max']:7.2f} ms")
    return "\n".join(out)


def selftest():
    def line(pid, name, kind, ident, seconds):
        stamp = datetime.datetime(2026, 1, 1) + datetime.timedelta(seconds=seconds)
        return json.dumps({"processID": pid, "signpostName": name, "signpostType": kind, "signpostID": ident,
                           "machTimestamp": int(round(seconds * 1_000_000)), "timestamp": stamp.strftime("%Y-%m-%d %H:%M:%S.%f") + "+0700"})

    def span(pid, ident, start, ms, name="visual.drag.frame"):
        # Với ns_per_tick=1000 một "tick" là 1 µs.
        return [line(pid, name, "begin", ident, start), line(pid, name, "end", ident, start + ms / 1000)]

    lines = ["Filtering the log data using …"]
    # Tiến trình 7: cú làm nóng (500 ms, bị bỏ), rồi hai cú: [10, 20, 30] và [40].
    lines += span(7, 1, 0.0, 500)
    for ident, (start, ms) in enumerate([(2.0, 10), (2.1, 20), (2.2, 30), (4.0, 40)], start=2):
        lines += span(7, ident, start, ms)
    lines.append(line(7, "visual.redraw", "event", 99, 2.05))
    # Tiến trình 8: chỉ một cú sau làm nóng; một "begin" không có "end" bị bỏ.
    lines += span(8, 1, 10.0, 100) + span(8, 2, 12.0, 8)
    lines.append(line(8, "visual.drag.frame", "begin", 3, 12.1))
    result = summarize(lines, warmup=1, ns_per_tick=1000)
    assert list(result) == [7, 8], result
    seven = result[7]["visual.drag.frame"]
    assert result[7]["drags"] == 2, result[7]
    close = lambda stats, n, avg, worst: stats["n"] == n and math.isclose(stats["avg"], avg) and math.isclose(stats["max"], worst)
    assert close(seven["start"], 2, 25, 40), seven      # khung đầu: 10 và 40
    assert close(seven["middle"], 1, 20, 20), seven     # khung giữa: 20
    assert close(seven["drop"], 1, 30, 30), seven       # khung cuối của cú có từ hai khung
    eight = result[8]["visual.drag.frame"]
    assert result[8]["drags"] == 1 and eight["start"]["n"] == 1 and eight["middle"] is None and eight["drop"] is None, result[8]
    assert "visual.redraw" not in result[7]
    assert "pid=7 · 2 cú kéo" in report(result)
    print("✓ ui_perf_summary selftest đạt")


def main(argv):
    if argv[1:] == ["selftest"]:
        selftest()
        return 0
    if len(argv) < 2:
        print(__doc__)
        return 2
    def option(name, default):
        return float(argv[argv.index(name) + 1]) if name in argv else default
    with open(argv[1], encoding="utf-8", errors="replace") as handle:
        result = summarize(handle, warmup=int(option("--warmup", 2)), ns_per_tick=option("--ns-per-tick", NS_PER_TICK))
    if not result:
        print("✗ Không có khoảng signpost nào trong tệp.")
        return 1
    print(report(result))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
