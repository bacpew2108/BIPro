#!/bin/zsh
# ui-test.sh — chạy UI test (XCUITest) của BI Pro. Hợp đồng: specs/017-i-ui-test-xcode/contracts/ui-test-runner.md
#
#   zsh scripts/ui-test.sh [--smoke|--full|--audit] [--release|--debug] [--only <Lớp[/hàm]>] [--group <nhóm>]
#                          [--perf] [--keep] [--skip-build] [--close-running]
#   --full: mọi ca trừ nhóm perf và audit. --audit (= --group audit): quét Ribbon, quét đủ visual, nút vô hiệu;
#   chạy khi đổi Ribbon hoặc visual.
#
# Mã thoát: 0 qua · 1 có ca trượt · 2 điều kiện đầu không đạt · 3 cài đặt thật bị đổi
#           4 còn tiến trình app · 5 sổ phủ không khớp mã nguồn
set -u

ROOT="${0:A:h:h}"
cd "$ROOT"

MODE=smoke; CONFIG=release; ONLY=""; GROUP=""; PERF=0; KEEP=0; SKIP_BUILD=0; CLOSE=0
while (( $# )); do
  case "$1" in
    --smoke) MODE=smoke ;;
    --full) MODE=full ;;
    --audit) GROUP=audit ;;
    --release) CONFIG=release ;;
    --debug) CONFIG=debug ;;
    --only) shift; ONLY="${1:-}" ;;
    --group) shift; GROUP="${1:-}" ;;
    --perf) PERF=1 ;;
    --keep) KEEP=1 ;;
    --skip-build) SKIP_BUILD=1 ;;
    --close-running) CLOSE=1 ;;
    -h|--help) sed -n 2,11p "$0"; exit 0 ;;
    *) echo "Tuỳ chọn không hợp lệ: $1" >&2; exit 2 ;;
  esac
  shift
done

APP="$ROOT/build/BI Pro.app"
PROJECT="$ROOT/UITests/BIProUITests.xcodeproj"
PREFS_DOMAIN="local.bipro.app"
RUN_ID="$(date +%Y%m%dT%H%M%S)"
OUT="$ROOT/build/ui-test"
LOG="$OUT/run-$RUN_ID.log"
RESULT="$OUT/result-$RUN_ID.xcresult"
mkdir -p "$OUT"

die() { echo "✗ $*" >&2; exit "${2:-2}"; }

# ---- Kiểm trước ------------------------------------------------------------
xcodebuild -version >/dev/null 2>&1 || die "Không chạy được xcodebuild. Cài Xcode và chạy: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
[[ -d "$PROJECT" ]] || die "Thiếu $PROJECT"

LOCKED=$(python3 - <<'PY' 2>/dev/null
import Quartz
d = Quartz.CGSessionCopyCurrentDictionary() or {}
print(1 if d.get("CGSSessionScreenIsLocked") else 0)
PY
)
[[ "${LOCKED:-0}" == "1" ]] && die "Màn hình đang khoá: mở khoá rồi chạy lại."

echo "⚠  UI test bấm thật trên màn hình: KHÔNG đụng chuột/bàn phím cho tới khi xong."

running_app() { pgrep -f "BI Pro.app/Contents/MacOS/BIPro" >/dev/null 2>&1 }
if running_app; then
  if (( CLOSE )); then
    osascript -e 'tell application "BI Pro" to quit' >/dev/null 2>&1; sleep 2
    running_app && pkill -f "BI Pro.app/Contents/MacOS/BIPro"; sleep 1
    running_app && die "Không đóng được BI Pro đang chạy."
  else
    die "BI Pro đang chạy: đóng nó hoặc thêm --close-running."
  fi
fi

# ---- Sổ phủ (chỉ bộ đủ) ----------------------------------------------------
if [[ "$MODE" == "full" && -x "$ROOT/scripts/ui-coverage.sh" || "$MODE" == "full" && -f "$ROOT/scripts/ui-coverage.sh" ]]; then
  zsh "$ROOT/scripts/ui-coverage.sh" check --final || die "Sổ phủ không khớp mã nguồn." 5
fi

# ---- Đóng gói app ----------------------------------------------------------
need_build=0
if (( ! SKIP_BUILD )); then
  if [[ ! -x "$APP/Contents/MacOS/BIPro" ]]; then need_build=1
  elif [[ -n "$(find Sources Package.swift -newer "$APP/Contents/MacOS/BIPro" \( -name '*.swift' -o -name Package.swift \) 2>/dev/null | head -1)" ]]; then need_build=1
  fi
fi
if (( need_build )); then
  echo "→ Đóng gói app ($CONFIG)…"
  zsh "$ROOT/scripts/build-app.sh" "$CONFIG" >"$OUT/build-$RUN_ID.log" 2>&1 || { tail -20 "$OUT/build-$RUN_ID.log"; die "Đóng gói app thất bại (xem $OUT/build-$RUN_ID.log)."; }
fi
[[ -x "$APP/Contents/MacOS/BIPro" ]] || die "Chưa có $APP: chạy zsh scripts/build-app.sh release"

# ---- Chọn tập ca ----------------------------------------------------------
declare -a SELECT
class_of() { echo "BIProUITests/${1##*/}"; }
if [[ -n "$ONLY" ]]; then
  [[ "$ONLY" == BIProUITests/* ]] && SELECT+=("-only-testing:$ONLY") || SELECT+=("-only-testing:BIProUITests/$ONLY")
elif [[ -n "$GROUP" ]]; then
  found=0
  if [[ -f "$ROOT/UITests/groups.txt" ]]; then
    while IFS=$'\t' read -r g cls; do
      [[ -z "$g" || "$g" == \#* ]] && continue
      [[ "$g" == "$GROUP" ]] && { SELECT+=("-only-testing:BIProUITests/$cls"); found=1; }
    done < "$ROOT/UITests/groups.txt"
  fi
  (( found )) || die "Nhóm '$GROUP' chưa có trong UITests/groups.txt."
elif [[ "$MODE" == "smoke" ]]; then
  if [[ -f "$ROOT/UITests/smoke.txt" ]]; then
    while IFS= read -r line; do
      [[ -z "$line" || "$line" == \#* ]] && continue
      SELECT+=("-only-testing:BIProUITests/${line#BIProUITests/}")
    done < "$ROOT/UITests/smoke.txt"
  fi
  (( ${#SELECT[@]} )) || SELECT+=("-only-testing:BIProUITests/SupportSmokeTests")
fi
# Hiệu năng chỉ chạy khi có --perf; tầng audit không nằm trong --full (chạy bằng --audit).
if [[ -f "$ROOT/UITests/groups.txt" ]]; then
  while IFS=$'\t' read -r g cls; do
    (( ! PERF )) && [[ "$g" == "perf" ]] && SELECT+=("-skip-testing:BIProUITests/$cls")
    [[ "$MODE" == "full" && -z "$ONLY" && -z "$GROUP" && "$g" == "audit" ]] && SELECT+=("-skip-testing:BIProUITests/$cls")
  done < "$ROOT/UITests/groups.txt"
fi

# ---- Chạy ------------------------------------------------------------------
# SC-007: chụp cài đặt thật; sau khi chạy trả lại khoá hộp thoại của macOS, khoá khác bị đổi thì lỗi.
PREFS_SHOT="$OUT/prefs-$RUN_ID.plist"
python3 "$ROOT/scripts/ui_prefs_guard.py" snapshot "$PREFS_DOMAIN" "$PREFS_SHOT" || die "Không chụp được cài đặt thật (SC-007)."
guard_restore() { python3 "$ROOT/scripts/ui_prefs_guard.py" restore "$PREFS_DOMAIN" "$PREFS_SHOT" }
trap '[[ -n "${LOGPID:-}" ]] && kill "$LOGPID" 2>/dev/null; pkill -f "BI Pro.app/Contents/MacOS/BIPro" 2>/dev/null; sleep 1; guard_restore; exit 130' INT TERM
echo "→ Chạy UI test ($MODE${GROUP:+, nhóm $GROUP}${ONLY:+, $ONLY})…"
# --perf: ghi mọi signpost kéo để tính số đo từng khung (XCTOSSignpostMetric chỉ lấy khung đầu mỗi lượt).
SIGNPOSTS="$OUT/signposts-$RUN_ID.ndjson"; LOGPID=""
if (( PERF )); then
  /usr/bin/log stream --signpost --style ndjson --predicate 'subsystem == "local.bipro.app" AND category == "UITestPerf"' >"$SIGNPOSTS" 2>/dev/null &
  LOGPID=$!
  sleep 2
fi
START=$(date +%s)
# Ký bằng chứng chỉ Apple Development thật (nếu có `UITests/signing.local.env`, không commit) để macOS nhớ quyền "Allow"
# của runner (Desktop…) thay vì hỏi lại sau mỗi lần dựng. Không có tệp → ký tạm `-`, hộp cấp quyền hiện lại mỗi lần.
SIGN=()
if [[ -f "$ROOT/UITests/signing.local.env" ]]; then
  source "$ROOT/UITests/signing.local.env"
  SIGN=(-allowProvisioningUpdates DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development")
fi
xcodebuild test -project "$PROJECT" -scheme BIProUITests -destination 'platform=macOS' "${SIGN[@]}" \
  -parallel-testing-enabled NO -derivedDataPath "$OUT/dd" -resultBundlePath "$RESULT" \
  "${SELECT[@]}" >"$LOG" 2>&1
XC=$?
ELAPSED=$(( $(date +%s) - START ))
[[ -n "$LOGPID" ]] && { sleep 2; kill "$LOGPID" 2>/dev/null; }

# ---- Kiểm sau --------------------------------------------------------------
PASSED=$(grep -cE "^Test Case .* passed" "$LOG")
FAILED=$(grep -cE "^Test Case .* failed" "$LOG")
SKIPPED=$(grep -cE "^Test Case .* skipped" "$LOG")
echo
echo "== Kết quả UI test ($ELAPSED s) =="
echo "  qua: $PASSED · trượt: $FAILED · bỏ qua: $SKIPPED"
if (( FAILED )); then
  echo "  Ca trượt:"
  grep -E "^Test Case .* failed" "$LOG" | sed -E "s/^Test Case '-\[(.*)\]' failed.*/    - \1/"
  grep -E "error: " "$LOG" | sed -E 's/^.*error: /      lý do: /' | head -20
  echo "  Ảnh chụp lúc trượt (đã chép về $OUT/failures/$RUN_ID/):"
  mkdir -p "$OUT/failures/$RUN_ID"
  grep -E "^BIPRO_ARTIFACT " "$LOG" | sed 's/^BIPRO_ARTIFACT //' | while IFS= read -r f; do
    [[ -f "$f" ]] && cp "$f" "$OUT/failures/$RUN_ID/" && echo "    $OUT/failures/$RUN_ID/${f:t}"
  done
  echo "  Chi tiết: $RESULT  ·  log: $LOG"
fi
(( XC != 0 && FAILED == 0 )) && { echo "  xcodebuild thoát $XC không kèm ca trượt (lỗi biên dịch/quyền?). Cuối log:"; tail -15 "$LOG" | sed 's/^/    /'; }

CODE=0
(( FAILED > 0 || XC != 0 )) && CODE=1

if running_app; then
  echo "✗ Còn tiến trình BI Pro sau khi chạy."; pkill -f "BI Pro.app/Contents/MacOS/BIPro"; sleep 1; (( CODE == 0 )) && CODE=4
fi
guard_restore || CODE=3
trap - INT TERM
if (( PERF )) && grep -q '"signpostName"' "$SIGNPOSTS" 2>/dev/null; then
  echo "== Số đo kéo visual (mỗi pid là một ca; tệp: $SIGNPOSTS) =="
  python3 "$ROOT/scripts/ui_perf_summary.py" "$SIGNPOSTS" | sed 's/^/  /'
fi
if [[ "$MODE" == "full" && -f "$ROOT/scripts/ui-coverage.sh" ]]; then
  echo; zsh "$ROOT/scripts/ui-coverage.sh" report
fi

# ---- Dọn -------------------------------------------------------------------
if (( KEEP == 0 && CODE == 0 )); then
  rm -rf "$RESULT" "$LOG" "$OUT/build-$RUN_ID.log" "$PREFS_SHOT"
  rm -rf "$OUT/failures/$RUN_ID" 2>/dev/null
fi
exit $CODE
