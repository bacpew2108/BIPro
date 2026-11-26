---
description: "Danh sách tác vụ Phase I — Hạ tầng và bộ UI test bằng Xcode, phủ toàn bộ chức năng"
---

# Tác vụ: Phase I — Hạ tầng và bộ UI test bằng Xcode (XCUITest), phủ toàn bộ chức năng

**Thư mục spec:** `specs/017-i-ui-test-xcode/`
**Ngày lập:** 2026-11-24 · **Trạng thái:** Đã duyệt · đã qua `/speckit-analyze` và sửa (I1, I2, U1–U4, G1–G5, F1–F3, R1) · sẵn sàng `implement` khi người dùng cho phép
**Đầu vào:** [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Kiểm thử:** có. `CLAUDE.md` yêu cầu `/tdd` khi viết code app: test đơn vị đỏ trước rồi mới cài đặt. Bản thân bộ UI test là sản phẩm của phase; với lỗi còn tồn (BUG-01/02/03) phải thấy test **đỏ** trước khi sửa (FR-007).

**Lệnh dùng chung** (chạy ở gốc repo):
- Build: `swift build`
- Test đơn vị: `swift test --no-parallel` (thêm `--filter PhaseI` cho test mới). Mốc hiện tại: **2553 test qua** (ngày 2026-11-24).
- Golden nặng (hồi quy): `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6|ORA|VIS|ExportCSVTests|ExportRenderTests|QuickLookSummaryTests|V11BDAXGoldenTests"`
- Đóng gói: `zsh scripts/build-app.sh release` (tạo `build/BI Pro.app`)
- UI test (mới): `zsh scripts/ui-test.sh [--smoke|--full] [--group <nhóm>] [--only <lớp/hàm>]`
- Sổ phủ (mới): `zsh scripts/ui-coverage.sh check|report|skeleton`
- Chạy xcodebuild trực tiếp: `xcodebuild test -project UITests/BIProUITests.xcodeproj -scheme BIProUITests -destination 'platform=macOS' -parallel-testing-enabled NO`

**Quy ước tham chiếu:** `[contracts/X.md]` = tệp trong `specs/017-i-ui-test-xcode/contracts/`. Mã định danh theo [contracts/accessibility-identifiers.md]. Ca có mã `UI-<KHU-VỰC>-<NNN>` ghi trong tên hàm test.

**Đối chiếu Đợt ↔ Phase của `plan.md`:** Đợt 0 = Phase 1 · Đợt 1 = Phase 2 + 3 · Đợt 2 (sổ phủ) = Phase 5 · Đợt 3 (khoá lỗi) = Phase 4 · Đợt 4 = Phase 7 + 8 · Đợt 5 = Phase 9 · Đợt 6 = Phase 10 + 11 · Đợt 7 = Phase 12 · Đợt 8 = Phase 13. Thứ tự thực hiện theo tệp này (khoá lỗi trước sổ phủ).

**Quy ước sổ phủ trong lúc làm:** mục mới sinh có `status=pending`; `ui-coverage.sh check` (thường) chấp nhận `pending` nên `swift test` không đỏ; chỉ `check --final` (T104, T107, `--full`) cấm `pending`.

## Định dạng

`- [ ] Txxx [P?] [USn?] Mô tả kèm đường dẫn tệp`. **[P]** = làm song song được (tệp khác nhau, không phụ thuộc tác vụ chưa xong). **[USn]** gắn với user story của `spec.md`. Hai tác vụ cùng sửa một tệp (kể cả `docs/ui-test/COVERAGE.tsv`) **không** được đánh [P].

**Quy tắc chung cho mọi tác vụ thêm mã định danh:** chỉ thêm `.accessibilityIdentifier(...)`, không đổi `accessibilityLabel/Value/Hint`, bố cục hay hành vi (FR-003); mã nằm trong `Sources/BIPro/DesignSystem/AccessibilityID.swift` (T014) và được ghi vào bảng ở [contracts/accessibility-identifiers.md] cùng lát việc.

**Quy tắc chung cho lỗi lộ ra khi quét:** ghi thành lỗi mới trong `specs/017-i-ui-test-xcode/evidence/NEW-BUGS.md` (mã `NB-nnn`, bước tái hiện, ảnh), đặt mục sổ phủ là `quarantined` kèm mã lỗi, **không tự sửa** ngoài BUG-01/02/03, báo người dùng quyết định.

---

## Phase 1: Chuẩn bị (Đợt 0 — chưa đổi mã app)

**Mục đích:** bảng sở hữu tệp, khung project Xcode, ca khói mở app.

- [x] T001 Lập `docs/phase-i-ownership.tsv` (định dạng `area<TAB>glob<TAB>owner<TAB>notes` như `docs/phase-h-ownership.tsv`): `UITests/**` (lead), `scripts/ui-test.sh` + `scripts/ui-coverage.sh` + `scripts/ui_coverage.py` (lead), `docs/ui-test/**` (lead), từng nhóm `UITests/BIProUITests/Sweeps|Areas|Flows|Regression|Performance` (một chủ mỗi thư mục), `Sources/BIPro/Settings/AppDefaults.swift` (lead). Chạy `zsh scripts/check-ownership.sh` nếu script hỗ trợ phase này.
- [x] T002 Tạo `UITests/BIProUITests.xcodeproj/project.pbxproj` viết tay theo [research.md] R2: `objectVersion = 77`, một target `BIProUITests` kiểu `com.apple.product-type.bundle.ui-testing`, thư mục `UITests/BIProUITests` là `PBXFileSystemSynchronizedRootGroup`, cài đặt `SDKROOT=macosx`, `MACOSX_DEPLOYMENT_TARGET=15.0`, `SWIFT_VERSION=5.0`, `GENERATE_INFOPLIST_FILE=YES`, `CODE_SIGN_STYLE=Automatic`, `CODE_SIGN_IDENTITY="-"`, `PRODUCT_BUNDLE_IDENTIFIER=local.bipro.uitests`, `PRODUCT_NAME=$(TARGET_NAME)`. Mẫu đã chạy được ở spike (thư mục tạm của phiên 2026-11-24, nếu còn); nếu không còn thì viết lại theo cùng cấu trúc.
- [x] T003 [P] Tạo `UITests/BIProUITests/Support/SmokeTests.swift`: một ca mở `build/BI Pro.app` bằng `XCUIApplication(url:)`, đợi cửa sổ đầu tiên (≤ 20 s), đếm nút > 3, `app.terminate()`. Chỉ để chứng minh khung chạy.
- [x] T004 Chạy `xcodebuild -list -project UITests/BIProUITests.xcodeproj` (thấy target + scheme `BIProUITests`) rồi `xcodebuild test ... -only-testing:BIProUITests/SmokeTests` (qua). Kiểm `swift build` và `swift test --no-parallel --filter AppPreferences` vẫn qua (SwiftPM bỏ qua `UITests/`). Ghi kết quả ngắn vào `specs/017-i-ui-test-xcode/evidence/phase1-check.md`.
- [x] T005 [P] Cập nhật `.gitignore`: thêm `UITests/**/xcuserdata/`, `UITests/**/*.xcuserstate`, `UITests/**/DerivedData/`, `UITests/**/*.xcresult` (thư mục `build/` đã được bỏ qua).
- [x] T006 [P] Tạo `docs/ui-test/COVERAGE.tsv` chỉ có dòng tiêu đề đúng cột của [contracts/coverage-ledger.md]: `kind	id	context	status	test	expect	reason`.

**Checkpoint:** `xcodebuild test` mở app và qua một ca; `swift build`/`swift test` không đổi; bảng sở hữu có.

---

## Phase 2: Nền tảng (Đợt 1 — chặn mọi story)

**Mục đích:** cô lập cài đặt ở phía app, chế độ test, bộ khung `Support/`, mã định danh trung tâm, kiểm chứng kéo thả/gõ phím. Theo [contracts/test-mode.md] và [research.md] R3, R4, R6.

### Cài đặt cô lập và chế độ test (mã app, `/tdd`)

- [x] T007 Viết test đơn vị **đỏ** `Tests/BIProTests/PhaseI/AppDefaultsTests.swift`: (a) không có `BIPRO_UITEST_SUITE` → `AppDefaults.store` là `UserDefaults.standard`; (b) có biến → là suite đúng tên và **không** đọc/ghi khoá `bipro.*`, `lastWorkspace`, `recentFiles` của `.standard`; (c) các khoá `bipro.*` và `lastWorkspace` có trong argument domain được chép vào suite khi khởi tạo, khoá khác bị bỏ; (d) ở chế độ test `bipro.onboarding.seen` và `bipro.tmdl.introSeen` mặc định là `true` trừ khi argument domain đặt khác. Dùng bộ nhận tham số (môi trường, argument domain) để test không phụ thuộc môi trường thật.
- [x] T008 Cài đặt `Sources/BIPro/Settings/AppDefaults.swift`: `enum AppDefaults` với `static var store: UserDefaults` (đọc `ProcessInfo.processInfo.environment["BIPRO_UITEST_SUITE"]`), `static var isUITestMode: Bool`, và bước gieo giá trị khởi đầu của T007(c)(d). Không đổi hành vi khi không có biến môi trường. Làm T007 xanh.
- [x] T009 Chuyển mọi chỗ dùng `UserDefaults.standard` sang `AppDefaults.store` (kiểm kê bằng `grep -rn "UserDefaults.standard\|odbcDefaults\|in defaults: UserDefaults = .standard" Sources/BIPro`): `Sources/BIPro/Settings/AppPreferences.swift:132` (tham số `defaults`; `AppPreferences.shared`), `Sources/BIPro/DocumentState.swift:113` và `:353` (`lastWorkspace`), `Sources/BIPro/Settings/UITranslator.swift:79` (`bipro.language`), `Sources/BIPro/Report/Edit/DocumentActions.swift:393-404` (`RecentFiles`), `Sources/BIPro/Query/NavigatorState.swift:91` và `Sources/BIPro/Query/SourceQuery.swift:50-55` (`SQLiteODBC`). Chạy `swift test --no-parallel` (phải ≥ 2553 qua).
- [x] T010 Chế độ test không ghi Recent của hệ thống: tìm chỗ tài liệu được ghi nhận vào `NSDocumentController` (mở tài liệu, `Sources/BIPro/Shell/UntitledDocuments.swift`, `Sources/BIPro/Report/Edit/DocumentActions.swift`) và, khi `AppDefaults.isUITestMode`, không gọi `noteNewRecentDocumentURL` cũng không dựa vào Recent hệ thống cho `RecentFilesList`. Hỗ trợ cờ `-bipro.uitest.recentSystem YES` (bật lại ghi/đọc Recent hệ thống, chỉ cho ca BUG-01 ở T034). Viết test đơn vị đỏ trước trong `Tests/BIProTests/PhaseI/RecentFilesTestModeTests.swift` cho cả hai trạng thái của cờ. **Chế độ test không sửa BUG-01** (loại `Untitled` khỏi Recent ở chế độ thường là T035, Phase 4).

### Khung UI test (`UITests/BIProUITests/Support/`)

- [x] T011 Tạo `UITests/BIProUITests/Support/AppLauncher.swift`: dựng `XCUIApplication(url:)` trỏ `build/BI Pro.app` (đường dẫn gốc repo lấy từ biến `BIPRO_REPO_ROOT`, mặc định tính từ vị trí tệp; cho phép ghi đè bản app bằng `BIPRO_APP_PATH`); đặt `launchEnvironment["BIPRO_UITEST_SUITE"]="bipro.uitest.<runID>"`; `launchArguments` gồm `-ApplePersistenceIgnoreState YES`, `-bipro.language <vi|en>` (mặc định `en`), `-bipro.appearance light`, và đường dẫn `.pbix` khi cần mở; `tearDown` gọi `terminate()` và xoá suite (`UserDefaults(suiteName:)?.removePersistentDomain`). Đo hộp thoại chắn đầu tiên: không có.
- [x] T012 [P] Tạo `UITests/BIProUITests/Support/Waits.swift`: hàm `waitFor(_ element:, timeout:)` dùng `waitForExistence`, `waitForPredicate`, hằng thời gian (nạp file lớn 60 s, giao diện 10 s, hộp thoại 5 s); **cấm `sleep` cố định** trừ ở `Support/EventDriver.swift`.
- [x] T013 [P] Tạo `UITests/BIProUITests/Support/FailureArtifacts.swift`: ghi `XCTAttachment` ảnh chụp cửa sổ app khi ca trượt (qua `addTeardownBlock` đọc `testRun.failureCount`/`record`) và chèn tên phần tử không tìm thấy vào thông báo lỗi (FR-006, SC-008). Tạo base class `BIProTestCase` trong cùng tệp mà mọi lớp test kế thừa.
- [x] T014 Tạo `Sources/BIPro/DesignSystem/AccessibilityID.swift`: `enum AXID` với hằng và hàm dựng mã đúng quy ước `bipro.<khu-vực>.<tên>` ([contracts/accessibility-identifiers.md]) và `extension View { func axID(_ id: String) -> some View }` gọi `.accessibilityIdentifier`. Chưa gắn vào view nào.
- [x] T015 Tạo `UITests/BIProUITests/Support/IDs.swift`: bản sao hằng của `AXID` phía test (không import được app; **làm sau T014**). Thêm test đơn vị `Tests/BIProTests/PhaseI/AXIDContractTests.swift` đọc bảng ở [contracts/accessibility-identifiers.md] và kiểm mọi mã trong `AXID` khớp một dòng bảng (và ngược lại).
- [x] T016 [P] Tạo `UITests/BIProUITests/Support/Fixtures.swift`: sao `~/Downloads/bipro-golden/Nhom6_work.pbix` vào `build/ui-test/<runID>/Nhom6_work.pbix` (ghi `XCTSkip("Thiếu Nhom6_work.pbix")` nếu thiếu); sao tệp nguồn dữ liệu mẫu (`sales_2026.csv`, `.xlsx`, `orders.json`, `.sqlite`, `.parquet`, `customers.csv`) từ `build/f-out/samples/`; **không bao giờ ghi vào tệp gốc**; dọn thư mục khi xong (giữ nếu ca trượt).
- [x] T017 [P] Tạo `UITests/BIProUITests/Support/EventDriver.swift`: kéo bằng `coordinate.click(forDuration:thenDragTo:)` và `dragAndHold` bằng `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`. **`CGEvent` đã đo là không dùng được** trong runner sandbox (`evidence/r6-drag.md`), nên không có đường dự phòng đó.
- [x] T018 [P] Tạo `UITests/BIProUITests/Support/AppReset.swift`: `returnToBaseline()` (đóng sheet/hộp thoại bằng Esc lặp tới khi hết, bỏ chọn bằng bấm nền), `restartClean()` (terminate + relaunch với cùng suite) theo D13.

### Kiểm chứng rủi ro R6 và R3

- [x] T019 Chạy thử R6: viết ca tạm trong `UITests/BIProUITests/Support/DragProbeTests.swift` mở Nhom6, chọn một visual, kéo bằng cách (a) rồi (b) của T017; ghi cách nào làm vị trí đổi (đọc `frame` của phần tử AX hoặc so ảnh). Ghi kết luận vào `specs/017-i-ui-test-xcode/evidence/r6-drag.md` và đặt cách chọn làm mặc định trong `EventDriver`. (Phụ thuộc tiến: cần mã định danh visual của T029 ở Phase 4; tại Phase 2 dùng toạ độ chuẩn hoá tạm cho ca thăm dò này và **làm lại ca với mã định danh ngay sau T029**.)
- [x] T020 Chạy thử R3: ca tạm đổi giao diện sang Dark trong Settings trên suite cô lập, băm `~/Library/Preferences/local.bipro.app.plist` trước/sau (bằng ca này, **không** chạy trên cài đặt thật khi chưa xong T008-T009); phải bằng nhau. Ghi vào `specs/017-i-ui-test-xcode/evidence/r3-isolation.md`.

**Checkpoint:** `AppDefaults` xanh; `swift test` ≥ 2553 qua; khung `Support/` biên dịch; R3 và R6 có kết luận bằng chứng.

---

## Phase 3: User Story 1 — Chạy bộ UI test bằng một lệnh, ổn định (Ưu tiên: P1) 🎯 MVP

**Mục tiêu:** một lệnh mở app, chạy ca, báo kết quả, đóng app, không đổi cài đặt người dùng.

**Kiểm thử độc lập:** `zsh scripts/ui-test.sh` ở máy sạch chạy ca mở file và qua; lặp 5 lần cho cùng kết quả; cài đặt thật không đổi.

- [x] T021 [US1] Cài đặt `scripts/ui-test.sh` đúng [contracts/ui-test-runner.md]: cờ `--smoke|--full|--release|--debug|--only|--group|--perf|--keep|--skip-build|--close-running`; kiểm trước (Xcode; màn hình mở khoá + cảnh báo "không đụng chuột/bàn phím"; quyền Accessibility/Automation: thiếu thì dừng mã 2 kèm hướng dẫn; không còn tiến trình `BIPro` hoặc đóng có kiểm soát khi có `--close-running`; ghi SHA plist); đóng gói app nếu mã nguồn mới hơn `build/BI Pro.app` (`zsh scripts/build-app.sh release`); chạy `xcodebuild test` với `-parallel-testing-enabled NO -resultBundlePath build/ui-test/<runID>/result.xcresult`; kiểm sau (SHA plist, tiến trình `BIPro`, bảng tóm tắt, ảnh ca trượt; với `--full` chạy `zsh scripts/ui-coverage.sh report` và in tóm tắt sổ phủ, FR-022); mã thoát 0–5; dọn thư mục trừ `--keep`/ca trượt. `--smoke` ánh xạ sang tập `-only-testing` ghi trong tệp `UITests/smoke.txt` (gồm nền, 6 lỗi, vài luồng chính và **một mẫu mỗi vòng quét**: Ribbon, phím, visual; các mẫu này thêm ở T065, T068, T080). `--full` chạy `ui-coverage.sh check --final` trước.
- [x] T022 [P] [US1] Gắn mã định danh Màn hình Khởi động: `bipro.start.card.<blank|excel|sql|other>`, `bipro.start.recent.list`, `bipro.start.recent.item.<n>` trong `Sources/BIPro/Shell/StartScreen.swift` và `Sources/BIPro/Shell/RecentFilesList.swift`; cửa sổ chính `bipro.window.main` trong `Sources/BIPro/Shell/ShellView.swift`.
- [x] T023 [P] [US1] Gắn mã định danh Settings: `bipro.settings.window`, `bipro.settings.appearance.<system|light|dark>`, `bipro.settings.language.<system|vi|en>` trong `Sources/BIPro/Settings/SettingsView.swift`; `bipro.titlebar.settings`, `bipro.titlebar.theme` trong `Sources/BIPro/Shell/TitleBar.swift`.
- [x] T024 [US1] Ca `UITests/BIProUITests/Flows/BootTests.swift` (UI-BOOT-001…): app mở → thấy Start Screen với 6 thẻ (2 thẻ vô hiệu có tooltip); bấm Blank report → vào Report workspace trống; mở file mẫu bằng tham số dòng lệnh → cửa sổ tiêu đề `Nhom6_work.pbix`, trang `D3 · Chăm sóc KH`.
- [x] T025 [US1] Ca `UITests/BIProUITests/Flows/IsolationTests.swift` (UI-BOOT-010): đổi giao diện và ngôn ngữ trong Settings rồi so SHA `~/Library/Preferences/local.bipro.app.plist` trước/sau (phải bằng nhau) và suite bị xoá khi xong (FR-005, SC-007).
- [x] T026 [US1] Kiểm ca trượt có bằng chứng (SC-008): thêm ca cố ý trượt `UITests/BIProUITests/Support/DeliberateFailureTests.swift` (tắt mặc định bằng biến môi trường), chạy một lần, xác nhận kết quả có ảnh cửa sổ và tên phần tử không tìm thấy; lưu `.xcresult` đường dẫn vào `specs/017-i-ui-test-xcode/evidence/failure-artifacts.md`.
- [x] T027 [US1] Chạy `zsh scripts/ui-test.sh --smoke` 5 lần liên tiếp (SC-002) và ghi kết quả từng lần (ca qua/trượt, thời gian) vào `specs/017-i-ui-test-xcode/evidence/stability-smoke.md`; đổi vị trí/màn hình cửa sổ giữa các lần để kiểm story 1 kịch bản 2.

**Checkpoint:** MVP: một lệnh chạy ổn định, cô lập, có ảnh khi trượt. **Dừng báo người dùng** trước khi sang các story còn lại.

---

## Phase 4: User Story 2 — Khoá lỗi đã biết, đỏ trước rồi mới sửa (Ưu tiên: P1)

**Mục tiêu:** 6 lỗi có test; BUG-01/02/03 thấy đỏ rồi sửa; BUG-04/05/06 đỏ trên bản cũ (`94fb75b`), xanh trên bản hiện tại.

**Kiểm thử độc lập:** mỗi lỗi có `.xcresult`/log đỏ lưu trong `evidence/` và xanh sau cùng.

### Dựng bản app cũ để chứng minh test có thể đỏ (D9)

- [x] T028 [US2] Dựng bản cũ: `git worktree add build/ui-test/old-app 94fb75b` rồi `cd build/ui-test/old-app && zsh scripts/build-app.sh release` (đầu ra `build/ui-test/old-app/build/BI Pro.app`; chạy nền, mất vài phút). Không sửa gì trong worktree; xoá bằng `git worktree remove` ở Phase cuối. (`AppLauncher` đã hỗ trợ `BIPRO_APP_PATH`, T011.) Lưu ý: bản cũ chưa có `AppDefaults` nên chưa cô lập cài đặt: chạy các ca trên bản cũ chỉ sau khi sao lưu `local.bipro.app.plist` và khôi phục ngay sau (ghi trong `evidence/old-app-run.md`). **Khôi phục thủ công nếu tiến trình chết giữa chừng:** `cp build/ui-test/plist-backup.plist ~/Library/Preferences/local.bipro.app.plist` rồi `killall cfprefsd`; kiểm lại bằng băm.

### BUG-05 — kéo di chuyển visual (đã sửa, `123d28a`)

- [x] T029 [P] [US2] Gắn mã định danh visual và tay nắm: `bipro.canvas.visual.<visualID>` trong `PositionedVisual` ở `Sources/BIPro/Report/ReportCanvas.swift`; `bipro.canvas.handle.<n|s|e|w|ne|nw|se|sw>` ở `handles(for:)` trong `Sources/BIPro/Report/Edit/EditCanvasOverlay.swift`; `bipro.canvas.page` cho vùng trang; `bipro.pages.tab.<pageID>` ở thanh trang (tìm bằng `grep -rn "PageTabs" Sources/BIPro`).
- [x] T030 [US2] Ca `UITests/BIProUITests/Regression/Bug05MoveTests.swift` (UI-REG-005): mở Nhom6, chọn visual (một thẻ KPI), kéo +60/+60 điểm bằng `EventDriver`, kiểm khung AX của visual đã đổi vị trí tương ứng (dung sai 4 điểm), `Undo` (`⌘Z`) đưa về đúng vị trí cũ trong **một** bước. Chạy trên bản hiện tại (xanh) và trên bản cũ qua `BIPRO_APP_PATH` (đỏ); lưu log đỏ `evidence/bug05-red.txt`.

### BUG-06 — resize co nội dung trực tiếp (đã sửa, `123d28a`)

- [x] T031 [US2] Ca `UITests/BIProUITests/Regression/Bug06LiveResizeTests.swift` (UI-REG-006): chọn một biểu đồ cột, giữ chuột trên tay nắm `se` và kéo vào 120×50, **dừng khi còn giữ chuột** (`dragAndHold`), kiểm (a) khung AX của visual đã nhỏ lại và (b) ảnh chụp riêng của phần tử khác ảnh lúc đầu; thả chuột; kích thước giữ nguyên. Đỏ trên bản cũ (nội dung chỉ đổi khi thả); lưu `evidence/bug06-red.txt`.

### BUG-04 — Light → System đổi ngay (đã sửa, `123d28a`)

- [x] T032 [US2] Ca `UITests/BIProUITests/Regression/Bug04AppearanceSystemTests.swift` (UI-REG-004): đọc chế độ hệ thống bằng `UserDefaults(suiteName: ".GlobalPreferences")?.string(forKey: "AppleInterfaceStyle")`; khởi tạo app với giao diện **ngược** hệ thống (qua `-bipro.appearance`); mở Settings (`⌘,`), chọn System; trong tối đa 2 s ảnh chụp cửa sổ chính phải có độ sáng nền tương ứng giao diện hệ thống **khi Settings vẫn mở**. Đỏ trên bản cũ; lưu `evidence/bug04-red.txt`.

### BUG-01 — `Untitled.pbix` tạm lọt vào Recent (còn tồn)

- [x] T033 [P] [US2] Gắn mã `bipro.backstage.recent.list` và `bipro.backstage.item.<home|open|save|saveas|getdata|export|options|about>` trong `Sources/BIPro/Shell/BackstageView.swift`; `bipro.start.recent.item.<n>` đã có ở T022.
- [x] T034 [US2] Ca **đỏ trước** `UITests/BIProUITests/Regression/Bug01RecentTests.swift` (UI-REG-001): bấm Blank report (chưa lưu), mở File ▸ Home, danh sách Recent không được chứa mục tên `Untitled.pbix` (cả ở Start Screen quay lại). Chạy trên mã hiện tại, xác nhận **đỏ**, lưu `evidence/bug01-red.txt`. Ca này phải chạy với cờ `-bipro.uitest.recentSystem YES` (định nghĩa ở T010 và `contracts/test-mode.md`) để Recent hệ thống bật trở lại và tái hiện lỗi thật, và phải dọn các mục nó đã thêm vào Recent hệ thống khi kết thúc (kể cả khi trượt).
- [x] T035 [US2] Sửa BUG-01: trong `Sources/BIPro/Shell/RecentFilesList.swift` (nguồn `NSDocumentController.shared.recentDocumentURLs + RecentFiles.urls`) loại mọi URL mà `UntitledDocuments.isUntitled(_:)` đúng; và không ghi `Untitled` tạm vào `NSDocumentController` ở chỗ mở tài liệu (`Sources/BIPro/Shell/UntitledDocuments.swift:129`). Thêm test đơn vị `Tests/BIProTests/PhaseI/RecentFilesUntitledTests.swift` (đỏ trước). Chạy lại T034 → xanh.

### BUG-02/03 — chuỗi Việt/Anh lẫn nhau (còn tồn)

- [x] T036 [P] [US2] Gắn mã `bipro.empty.card.<excel|sql|paste|sample>` trong `Sources/BIPro/Report/AddDataPanel.swift`; `bipro.buildpane.well.<tên-well>` trong `Sources/BIPro/Panes/BuildWells.swift`.
- [x] T037 [US2] Ca **đỏ trước** `UITests/BIProUITests/Regression/Bug02Bug03LanguageTests.swift` (UI-REG-002/003): với `-bipro.language vi` duyệt các màn: trạng thái trống "Add data", Visualizations pane, Fields well của một visual rỗng, thanh trạng thái, Backstage; thu mọi `staticText` hiển thị và kiểm không chứa cụm tiếng Anh thuộc danh sách cấm (`Import data from Excel`, `Import data from SQL Server`, `Paste data into a blank table`, `Try a sample dataset`, `Get data from another source`). Với `-bipro.language en` kiểm không có chữ có dấu tiếng Việt trong cùng các màn (bắt "DỮ LIỆU"). Chạy trên mã hiện tại → **đỏ**, lưu `evidence/bug02-bug03-red.txt`.
- [x] T038 [US2] Sửa BUG-02/03: đưa các chuỗi trên qua `bi(_:_:)`/`UITranslator.table` tại `Sources/BIPro/Report/AddDataPanel.swift` và `Sources/BIPro/Panes/BuildWells.swift`, thêm bản dịch vào `Sources/BIPro/Settings/UITranslator.swift`; chạy `swift test --no-parallel --filter "Bilingual|UITranslator"` (phải qua) rồi T037 → xanh.

### Chốt story

- [x] T039 [US2] Chạy lại T030–T032 trên bản **hiện tại** (xanh) và đối chiếu bảng: lỗi, đỏ ở đâu (`evidence/…`), xanh ở đâu; ghi tóm tắt `specs/017-i-ui-test-xcode/evidence/bugs-summary.md` (SC-003). Đưa các ca vào `UITests/smoke.txt`. Khôi phục `local.bipro.app.plist` nếu T028 đã chạm.

**Checkpoint:** 6/6 lỗi có test; BUG-01/02/03 đã thấy đỏ rồi sửa; BUG-04/05/06 đỏ trên bản cũ, xanh trên bản hiện tại.

---

## Phase 5: User Story 3 — Sổ phủ và lệnh kiểm (Ưu tiên: P1)

**Mục tiêu:** "tất cả" đo được: sổ `COVERAGE.tsv` + `scripts/ui-coverage.sh check` khớp với mã nguồn.

**Kiểm thử độc lập:** `check` đạt trên mã hiện tại; thêm mã lệnh giả → trượt và nêu tên; bỏ mã giả → đạt.

- [x] T040 [US3] Viết test xuất danh mục `Tests/BIProTests/PhaseI/RibbonCatalogDumpTests.swift`: dùng `RibbonCatalog.allRegisteredSpecs()` và `RibbonCatalog.tabs(mode:visualSelected:)` ghi `build/ui-test/catalog.json` gồm `ribbon` (workspace, tab, `RibbonCommandID`, loại nút, `Availability` tĩnh, khoá lý do vô hiệu), `visual` (từ `VisualTypes` + ô vô hiệu trong `Sources/BIPro/Panes/VisualCatalog.swift`), `workspace` (`WorkspaceMode`), `connector` (danh sách trong `Sources/BIPro/Shell/GetDataDialog.swift`). Test kiểm tổng 122 mã `RibbonCommandID` = **117 nút + 5 container** (`clipboardStack`, `themeActionsStack`, `drillActionsStackLeft`, `drillActionsStackRight`, `formattingQuickRow`, xuất kind `container`), 40 loại visual, 5 workspace; `Availability` xuất kèm chuỗi tiếng Anh `disabledReason.en` (không có "khoá" trong mã).
- [x] T041 [US3] Cài đặt `scripts/ui_coverage.py` (chỉ `python3` chuẩn, không cài gói) và vỏ `scripts/ui-coverage.sh` với ba lệnh `check`, `report`, `skeleton` đúng [contracts/coverage-ledger.md]: đọc `build/ui-test/catalog.json` (tự chạy `swift test --filter RibbonCatalogDumpTests` nếu thiếu), quét `keyboardShortcut(` và `onKeyPress` trong `Sources/BIPro` để lấy mục `shortcut`, đọc `docs/ui-test/COVERAGE.tsv` (khoá `(kind,id,context)`, cột `status` gồm `pending`, cột `source` `code|manual`); quy tắc trượt của `check` theo hợp đồng (mục mồ côi chỉ áp cho `source=code`; `pending` hợp lệ ở chế độ thường, cấm ở `check --final`); với `onKeyPress` tách từng nhánh `case .leftArrow/.rightArrow/.upArrow/.downArrow/.escape` thành mục phím riêng; trần `exempt` ≤ 10% (không tính `container`); mã thoát 1 khi trượt. Thêm `python3 scripts/ui_coverage.py selftest` kiểm bằng dữ liệu giả (đủ, thiếu mục, mồ côi `code` vs `manual`, thiếu `test`, thiếu `reason`, vượt trần, `pending` ở hai chế độ).
- [x] T042 [US3] Sinh khung sổ: chạy `zsh scripts/ui-coverage.sh skeleton` để thêm dòng `status=pending` (và `source=code`) cho mọi mục `ribbon` (theo workspace/tab), `visual`, `shortcut`, `workspace`, `connector`; thêm tay (với `source=manual`) các mục `area` và `dialog`, cùng `⌘,` và Enter/Esc theo hộp, theo danh sách Story 8 của [spec.md] (Table view, Model/Measure/Calculated column/table/Quick measure/Relationships/Manage relationships/Mark as Date Table/Manage Roles/View As, TMDL, Get Data, Enter Data, Power Query/Advanced Editor/Close & Apply, Refresh, Format, Analytics, Filters, Bookmarks, Edit interactions, Pages, Insert, Theme, Conditional Formatting, Export PDF/PNG/CSV, Save/Save as/Reopen, Quick Look; các hộp thoại/sheet liệt kê bằng `grep -rln "\.sheet(" Sources/BIPro`). Mục nào đã có ca ở Phase 3–4 thì điền `covered` + `test` + `expect` ngay; 5 mã container ghi kind `container`.
- [x] T043 [US3] Đặt `status=disabled-by-design` cho mọi nút có `Availability.when(..., disabledReason:)` luôn vô hiệu (OneLake, Dataverse, Copilot, Sensitivity, Publish, Share, R/Python visual, Key influencers, Q&A…) lấy trực tiếp từ `catalog.json`, điền `expect=tooltip:<chuỗi tiếng Anh của disabledReason>` và `test=UI-RIB-DIS-<n>`; vì ca này chưa tồn tại tới Phase 11, để `status=pending` rồi chuyển `disabled-by-design` ở T095 (ca viết ở Phase 9, T095). Kiểm quy tắc 6 của `check` (nút trong mã thực sự có `disabledReason`).
- [x] T044 [US3] Thử SC-012: thêm tạm một `case fakeCommandForCoverageTest` vào `Sources/BIPro/Shell/Ribbon/RibbonCommandID.swift` → `ui-coverage.sh check` **trượt** nêu đúng tên; xoá mã giả → đạt. Ghi vào `specs/017-i-ui-test-xcode/evidence/coverage-gate.md` (không để mã giả lại trong cây).
- [x] T045 [US3] Gắn `ui-coverage.sh check --final` vào `scripts/ui-test.sh --full` (mã thoát 5 khi trượt) và **`check` (chế độ thường, cho phép `pending`)** vào `swift test`: thêm `Tests/BIProTests/PhaseI/CoverageLedgerTests.swift` chạy `python3 scripts/ui_coverage.py check` ở chế độ đọc tệp (bỏ qua nếu thiếu `python3`), để thay đổi mã mà quên sổ trượt ngay ở `swift test`.

**Checkpoint:** `check` đạt trên cây hiện tại; thử trượt bằng mã giả thành công; sổ có khung cho mọi mục.

---

## Phase 6: User Story 10 — Không phá build và đóng gói (Ưu tiên: P1)

**Mục tiêu:** thêm hạ tầng không đổi kết quả build/test/đóng gói. (Kiểm ở đây là mốc giữa; kiểm cuối ở Phase 13.)

**Kiểm thử độc lập:** chạy bốn lệnh trước và sau, so kết quả.

- [x] T046 [US10] Chạy `swift build`, `swift test --no-parallel` (phải ≥ 2553 + các test mới của Phase 2/5 đều qua), `zsh scripts/build-app.sh release`, rồi `codesign --verify --deep --strict "build/BI Pro.app"` (thoát 0) và kiểm hai extension `PBIXQuickLook.appex`, `PBIXThumbnail.appex` còn trong `Contents/PlugIns/`. Ghi số liệu vào `specs/017-i-ui-test-xcode/evidence/us10-midcheck.md`.
- [x] T047 [US10] Kiểm "chỉ thêm": `git diff --stat main -- Sources/BIPro` và `git status --short` cho thấy `Sources/` chỉ có tệp mới (`AppDefaults.swift`, `AccessibilityID.swift`) hoặc sửa nhỏ (đổi `UserDefaults.standard` → `AppDefaults.store`, thêm `.accessibilityIdentifier`, sửa BUG-01/02/03); không xoá/đổi tên thư mục; `Package.swift` không đổi. Kiểm FR-011: project Xcode không có phụ thuộc gói ngoài (`grep -c XCRemoteSwiftPackageReference UITests/BIProUITests.xcodeproj/project.pbxproj` = 0) và công cụ kiểm sổ chỉ dùng `python3` chuẩn (không `import` ngoài thư viện chuẩn).

**Checkpoint:** build, test, đóng gói, ký không đổi; thay đổi mã app đúng phạm vi.

---

## Phase 7: User Story 4 — Phủ các luồng chính (Ưu tiên: P2)

**Mục tiêu:** 6 luồng chính có ca (FR-008, SC-004).

**Kiểm thử độc lập:** từng lớp trong `UITests/BIProUITests/Flows/` chạy riêng và qua.

- [x] T048 [P] [US4] Gắn mã Backstage/Options: `bipro.backstage.*` đã có ở T033; thêm `bipro.options.section.<datalod|regional|report>` và `bipro.dialog.options.<default|cancel|close>` trong `Sources/BIPro/Shell/OptionsDialog.swift`; `bipro.dialog.fileoptions.*` trong `Sources/BIPro/Shell/FileOptionsView.swift`.
- [x] T049 [US4] Ca `UITests/BIProUITests/Flows/ShellTests.swift` (UI-SHELL-001…): File (Backstage 11 mục, Save/Share vô hiệu đúng), Options (Data Load, Regional, Report settings mở được; mục vô hiệu mờ), Cài đặt `⌘,` mở cửa sổ; Rail chuyển 5 workspace (`bipro.rail.*`); thanh trạng thái; menu bar (kiểm danh sách mục menu qua `app.menuBars`).
- [x] T050 [P] [US4] Gắn mã Rail/Ribbon-tab/titlebar: `bipro.rail.<report|table|model|dax|tmdl>` trong `Sources/BIPro/Shell/Rail.swift`; `bipro.ribbon.tab.<…>` trong `Sources/BIPro/Shell/Ribbon/RibbonView.swift`; `bipro.titlebar.save|undo|redo` trong `Sources/BIPro/Shell/TitleBar.swift`.
- [x] T051 [US4] Ca `UITests/BIProUITests/Flows/CanvasInteractionTests.swift` (UI-CANVAS-001…): bấm một ô treemap → visual được chọn, Filters pane mở, các visual khác lọc chéo (KPI đổi so với giá trị ban đầu đọc được từ trước khi bấm), tooltip hiện; bấm nền → trở về số liệu ban đầu; chuyển trang (`bipro.pages.tab.*`) và trang ẩn.
- [x] T052 [P] [US4] Gắn mã Data pane: `bipro.datapane.table.<bảng>` và `bipro.datapane.field.<bảng>.<cột>` (giữ `.accessibilityElement(children: .combine)` của hàng, không đổi nhãn VoiceOver) trong `Sources/BIPro/Panes/DataPane.swift`; `bipro.filters.pane` trong `Sources/BIPro/Panes/FilterEditor.swift`/`ReportPanes.swift`.
- [x] T053 [US4] Ca `UITests/BIProUITests/Flows/DataPaneTests.swift` (UI-DATA-001…): mở Nhom6, mở rộng bảng `Fact_Transaction`, chọn một visual rỗng, tích ô chọn của `amount` bằng bấm toạ độ tương đối trong hàng (R5: ô tích ở độ lệch cố định bên trái hàng), kiểm trường vào ô Values của visual (đọc `bipro.buildpane.well.*`); bỏ tích thì gỡ. **Nếu đỏ**: ghi `NB-nnn` theo quy tắc chung (đã có nghi vấn từ test tay 2026-11-24) và đặt `quarantined`; không sửa DataPane.
- [x] T054 [US4] Ca `UITests/BIProUITests/Flows/AppearanceLanguageTests.swift` (UI-SETTINGS-001…): Light/Dark/System và Tiếng Việt/English đổi ngay; bền qua lần mở sau (relaunch với cùng suite, `restartClean()`); ghi nhớ rằng BUG-02/03/04 đã có ca riêng ở Phase 4.
- [x] T055 [P] [US4] Gắn mã DAX Query: `bipro.dax.editor`, `bipro.dax.run`, `bipro.dax.results` trong `Sources/BIPro/Query/QueryWorkspaces.swift`, `Sources/BIPro/Query/CodeActionBar.swift`, `Sources/BIPro/Query/QueryResultsView.swift`.
- [x] T056 [US4] Ca `UITests/BIProUITests/Flows/DAXQueryTests.swift` (UI-DAX-001…): chuyển sang DAX query view, gõ `EVALUATE ROW("x", 1+1)` vào trình soạn, chạy bằng nút Run và bằng `⌘↩`, bảng kết quả có 1 hàng giá trị `2`; một truy vấn lỗi cho thông báo lỗi và giữ trình soạn; hover measure (nếu ổn định).
- [x] T057 [US4] Điền sổ phủ cho các luồng T049–T056 (`status=covered`, `test`, `expect`) trong `docs/ui-test/COVERAGE.tsv`, thêm các ca vào `UITests/smoke.txt` (chỉ vài ca đại diện), chạy `ui-coverage.sh check`.

**Checkpoint:** 6 luồng chính có ca; ô tích Data pane có kết quả rõ (qua hoặc `NB-nnn`).

---

## Phase 8: User Story 6 — Phủ toàn bộ phím bấm (Ưu tiên: P2)

**Mục tiêu:** mọi tổ hợp phím và phím điều hướng có ca (FR-017).

**Kiểm thử độc lập:** mỗi phím một ca chạy riêng; sổ phủ liệt kê từng phím.

- [x] T058 [P] [US6] (đóng 2026-11-26, **lệch kế hoạch**: mã `bipro.dialog.*` chỉ gắn cho Options và FileOptions; các hộp còn lại không gắn vì ca Esc/Enter dò hộp bằng `app.sheets` + nhãn nút, đủ ổn định; sổ phủ `dialog` 21/21 covered) Gắn mã nút mặc định/huỷ của từng hộp thoại và sheet: `bipro.dialog.<tên>.<default|cancel|close>` cho mọi chỗ khai báo `.keyboardShortcut(.defaultAction|.cancelAction)` (kiểm kê bằng `grep -rn "defaultAction\|cancelAction" Sources/BIPro`, ~56 chỗ; nhóm theo hộp thoại và ghi bảng hộp → mã vào [contracts/accessibility-identifiers.md]).
- [x] T059 [US6] Lập danh sách phím trong sổ phủ: chạy `ui-coverage.sh skeleton` để có mục `shortcut` cho `⌘N`, `⌘O`, `⌘S`, `⇧⌘S`, `⌘W`, `⌘Z`, `⇧⌘Z`, `⌘X`, `⌘C`, `⌘V`, `⌘D`, `⌘E`, `⌘G`, `⇧⌘G`, `⇧⌘R`, `⌘K`, `⌘,`, `⌘↩`, `⌘.`, phím mũi tên (± Shift), Enter/Esc theo hộp; điền `context` (workspace/điều kiện) và `expect` cho từng mục. Xác định công dụng của `⌘.` bằng `grep -rn 'modifiers: .command' Sources/BIPro | grep '"\."'` trước khi viết ca.
- [x] T060 [US6] (**thực hiện dạng ca rời** trong `Sweeps/ShortcutTests`, `AppShortcutTests`, `DialogKeyTests`, không dạng vòng lặp đọc sổ; sổ phủ gắn từng phím với mã ca) Cài `UITests/BIProUITests/Sweeps/ShortcutSweep.swift` (UI-KEY-xxx): đọc các mục `kind=shortcut` từ `docs/ui-test/COVERAGE.tsv` (đóng gói tệp sổ vào bundle test hoặc đọc theo `BIPRO_REPO_ROOT`), chạy từng mục trong `XCTContext.runActivity` với bước chuẩn bị theo `context`, gõ phím qua `EventDriver`, kiểm `expect`, rồi `returnToBaseline()`. Mục `⌘O`/`⇧⌘S` mở hộp hệ thống: kiểm hộp xuất hiện rồi đóng bằng Esc (R12); không chọn tệp.
- [x] T061 [US6] Ca ngữ cảnh không hợp lệ (UI-KEY-INV-xxx) trong `UITests/BIProUITests/Sweeps/ShortcutSweep.swift`: gõ `⌘G`/`⇧⌘G`/`⌘D`/`⌘X` khi chưa chọn gì, `⌘Z` khi chưa có gì để hoàn tác, `⌘↩` ở workspace không có trình soạn: không có tác dụng phụ, app không sập (`app.state == .runningForeground`).
- [x] T062 [US6] Ca nhích visual bằng mũi tên (UI-KEY-ARROW-001/002): chọn visual, `→` nhích đúng một bước, `⇧→` nhích lớn hơn (`LayoutGeometry.nudge`/`nudgeBig` trong `Sources/BIPro/Report/Edit/LayoutGeometry.swift`), `⌘Z` hoàn tác; đọc bước từ khung AX.
- [x] T063 [US6] Ca phím với ô nhập chữ đang giữ focus (UI-KEY-TEXT-001): gõ vào ô tìm của Data pane rồi `⌘Z` → hoàn tác văn bản trước, `⌘Z` lần hai hoàn tác mô hình (hành vi đã ghi nhận trong `EditCommands.perform`).
- [x] T064 [US6] Ca Enter/Esc cho từng hộp thoại (UI-KEY-DLG-xxx): với mỗi hộp trong bảng của T058, mở bằng cách đã biết, gõ Esc → nút huỷ chạy (hộp đóng, không đổi dữ liệu); với hộp có nút mặc định, Enter → nút mặc định chạy. Các hộp cần dữ liệu đầu vào đặt `precondition` rõ. (trong `UITests/BIProUITests/Sweeps/ShortcutSweep.swift`, nhóm `UI-KEY-DLG`)
- [x] T065 [US6] Chạy `zsh scripts/ui-test.sh --group shortcut`; phím nào không có tác dụng ghi `NB-nnn` + `quarantined`; điền sổ phủ; thêm 3 phím đại diện (`⌘Z`, `⌘E`, Esc của một hộp) vào `UITests/smoke.txt`; `ui-coverage.sh check`.

**Checkpoint:** mọi phím trong sổ có ca (qua, `quarantined` có lỗi, hoặc `exempt` có lý do).

---

## Phase 9: User Story 5 — Quét toàn bộ lệnh Ribbon (Ưu tiên: P2)

**Mục tiêu:** 117 nút Ribbon (122 mã trừ 5 container), ở mọi workspace/tab nơi chúng xuất hiện, được bấm và phân loại (FR-016).

**Kiểm thử độc lập:** quét riêng từng tab (`--group ribbon`), mỗi lệnh một dòng kết quả.

- [x] T066 [P] [US5] (**làm phần Ribbon chính; mã `bipro.pq.ribbon.*` của Query editor làm ở Phase 11**) Gắn mã nút Ribbon: `bipro.ribbon.cmd.<commandID>` (mọi `RibbonCommandID.rawValue`) và `bipro.ribbon.tab.*` (nếu chưa có ở T050) trong `Sources/BIPro/Shell/Ribbon/RibbonItemViews.swift` và `Sources/BIPro/Shell/Ribbon/RibbonView.swift`; mã cho hai tab Query editor: `Sources/BIPro/Query/Editor/QueryRibbonView.swift` (`bipro.pq.ribbon.<cmd>`).
- [x] T067 [US5] (**dạng khác**: danh mục từ `catalog.json`, phân loại phản ứng tổng quát, nhập kết quả bằng `scripts/ui_ribbon_import.py`; chưa gồm kiểm tooltip và nút vô hiệu theo điều kiện) Cài `UITests/BIProUITests/Sweeps/RibbonSweep.swift` (UI-RIB-xxx): đọc mục `kind=ribbon` từ sổ phủ; với mỗi (workspace, tab) chuyển workspace bằng `bipro.rail.*`, chọn tab bằng `bipro.ribbon.tab.*` (tab ngữ cảnh Format/Data-Drill cần chọn một visual trước), chạy bước chuẩn bị theo `context`; mỗi lệnh trong `XCTContext.runActivity`: nút bật → bấm, kiểm `expect` (`opens:<mã>` / `state:` / `content:`), `returnToBaseline()`; nút vô hiệu → kiểm `isEnabled == false` và tooltip (`help`) chứa khoá `expect=tooltip:`; lệnh làm đổi báo cáo (`expect=state:`) phải được `⌘Z` hoàn tác **đúng một bước** và trạng thái trở về như trước (Story 5 kịch bản 4); nút bật mà `expect` không xảy ra → ghi lỗi ca với mã lệnh/tab/workspace (Story 5 kịch bản 5).
- [x] T068 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Quét dựng khung chạy được trên **một** ribbon trước (Report ▸ Home) để chỉnh `RibbonSweep`: điền `expect` cho các lệnh của tab này trong `docs/ui-test/COVERAGE.tsv` (Paste/Cut/Copy/Format painter, Get data, Excel workbook, SQL Server, Enter data, Transform data, Refresh, New visual, Text box, More visuals, New measure, Quick measure, và các nút vô hiệu), chạy `--only BIProUITests/Sweeps/RibbonSweepTests/testReportHome`, sửa bộ khung cho tới khi ổn định (3 lần liên tiếp cùng kết quả); thêm 3 lệnh đại diện của tab này vào `UITests/smoke.txt` (một nút mở hộp thoại, một nút đổi trạng thái, một nút vô hiệu).
- [x] T069 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Điền `expect` và chạy quét **Report ▸ Insert** (và hộp New page, Buttons, Shapes, Image) trong sổ phủ. (sổ `docs/ui-test/COVERAGE.tsv`, ca chạy bằng `UITests/BIProUITests/Sweeps/RibbonSweep.swift`)
- [x] T070 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Điền `expect` và chạy quét **Report ▸ Modeling** (Manage relationships, New measure/column/table, Quick measure, Mark as date table, Manage roles, View as, các nút vô hiệu). (sổ `docs/ui-test/COVERAGE.tsv`, ca chạy bằng `UITests/BIProUITests/Sweeps/RibbonSweep.swift`)
- [x] T071 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Điền `expect` và chạy quét **Report ▸ Design** (Themes, Page view, Gridlines/Snap, …) và **Report ▸ View** (Edit mode, Zoom, Performance analyzer, Filters/Bookmarks pane, …). (sổ `docs/ui-test/COVERAGE.tsv`, ca chạy bằng `UITests/BIProUITests/Sweeps/RibbonSweep.swift`)
- [x] T072 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Điền `expect` và chạy quét **Report ▸ Optimize**, **Help** (dùng chung 4 tab Help), **Format** và **Data / Drill** (cần visual đang chọn; Drill up/down, Expand, Show as a table + hộp CSV). (sổ `docs/ui-test/COVERAGE.tsv`, ca chạy bằng `UITests/BIProUITests/Sweeps/RibbonSweep.swift`)
- [x] T073 [US5] (NB-004 đã sửa 2026-11-25; quét 4 tab Table chạy được, 31 mục thoát quarantined; còn ô nhập/dropdown, nút định dạng số cho cột số, New measure/column/table chuyển sang Phase 11) Quét **Table view ▸ Home, Table tools, Column tools, Help**.
- [x] T074 (**đã quét, sổ có kết quả**; xem `evidence/ribbon-noresponse.md`) [US5] Điền `expect` và chạy quét **Model ▸ Home**, **DAX query ▸ Home** (Run, Format, Update model with changes), **TMDL ▸ Home** (Apply, Preview). (sổ `docs/ui-test/COVERAGE.tsv`, ca chạy bằng `UITests/BIProUITests/Sweeps/RibbonSweep.swift`)
- [x] T075 [US5] (đóng 2026-11-26: phủ bằng ca riêng, mỗi ca mở app sạch: Refresh nguồn lỗi UI-REFRESH-002, Close & Apply UI-PQ-001, xoá trang UI-PAGE-005; BI Pro không có lệnh xoá bảng/cột khỏi mô hình nên phần đó không áp dụng) Quét nhóm lệnh **phá trạng thái** ở cuối mỗi workspace trên bản sao: Refresh với nguồn lỗi (đổi tên tệp nguồn của bản sao), Close & Apply, xoá bảng/cột; mỗi lệnh `restartClean()` trước lệnh kế tiếp (D13). (nhóm lệnh phá trong `UITests/BIProUITests/Sweeps/RibbonSweep.swift`, mục sổ trong `docs/ui-test/COVERAGE.tsv`)
- [x] T076 [US5] (**đã chạy toàn bộ bộ quét** trừ Table view; 15 nút không phản hồi ghi ở `evidence/ribbon-noresponse.md`) Chạy `zsh scripts/ui-test.sh --group ribbon` toàn bộ (117 nút; 5 container kiểm gián tiếp qua nút con), xử lý ca không ổn định (chuyển `quarantined` có nguyên nhân), ghi lỗi mới theo quy tắc chung; điền các lệnh còn lại; `ui-coverage.sh check`.

**Checkpoint:** 117/117 nút Ribbon (và 5 container) có ca hoặc trạng thái hợp lệ; nút "bấm mà không phản hồi" đã được báo thành lỗi.

---

## Phase 10: User Story 7 — Quét 40 loại visual (Ưu tiên: P2)

**Mục tiêu:** mỗi loại visual được thêm, gán trường, vẽ, đổi loại, xoá và hoàn tác (FR-018).

**Kiểm thử độc lập:** mỗi loại một ca (`--group visual`).

- [x] T077 [P] [US7] Gắn `bipro.vis.gallery.<loại>` cho từng ô trong Visualizations pane (lấy tên từ `VisualCatalog.gallery`) trong `Sources/BIPro/Panes/VisualCatalog.swift` và nơi vẽ lưới (`Sources/BIPro/Report/ReportWorkspace.swift`); ô vô hiệu có mã `bipro.vis.gallery.<loại>` và tooltip.
- [x] T078 [US7] Tạo `UITests/BIProUITests/Support/VisualRecipes.swift`: bảng *loại visual → trường hợp lệ trong Nhom6* (bảng/cột cho từng ô: Axis/Legend/Values/Details/Rows/Columns…) theo `WellRules` ở `Sources/BIPro/Panes/BuildWells.swift`; mỗi công thức ghi rõ trường nào tích bằng ô tích (T053). Nếu T053 báo ô tích hỏng, dùng đường thay thế đã duyệt (hỏi người dùng) hoặc đặt các ca cần tích là `quarantined` kèm `NB-nnn`.
- [x] T079 [US7] Cài `UITests/BIProUITests/Sweeps/VisualSweep.swift` (UI-VIS-xxx): đọc mục `kind=visual` từ sổ; trên trang trống mới: bấm `bipro.vis.gallery.<loại>`, gán trường theo `VisualRecipes`, kiểm visual vẽ ra có nội dung (không placeholder, không dòng lỗi đỏ), đổi sang loại tương thích và kiểm trường được giữ, xoá rồi `⌘Z` đưa về đúng vị trí; ô vô hiệu kiểm `isEnabled == false` + tooltip.
- [x] T080 [US7] Chạy nhóm khói của vòng quét và đưa vào `UITests/smoke.txt` (một loại mỗi họ: card, slicer, bar/column, line, combo, pie/donut/treemap, table/matrix, map, gauge/KPI); sửa khung cho ổn định; sau đó chạy đủ 40 loại (`--group visual`), ghi lỗi mới; điền sổ phủ (40/40 mục có ca, hoặc `disabled-by-design`/`quarantined`/`exempt` có lý do).

**Checkpoint:** 40/40 loại visual có trạng thái hợp lệ; loại nào vẽ lỗi đã thành `NB-nnn`.

---

## Phase 11: User Story 8 — Phủ các khu vực còn lại (Ưu tiên: P2)

**Mục tiêu:** mọi khu vực ở Story 8 có ít nhất một ca đường chính và (khi có) đường lỗi (FR-019).

**Kiểm thử độc lập:** từng lớp trong `UITests/BIProUITests/Areas/` chạy riêng.

**Lưu ý song song:** các tác vụ dưới đây sửa tệp view và tệp test khác nhau nên có thể giao song song ([P]); **riêng `docs/ui-test/COVERAGE.tsv` do lead cập nhật tuần tự** sau mỗi tác vụ (T096 gom).

- [x] T081 [P] [US8] (xong 2026-11-25: `Areas/TableViewTests` 3 ca; mã `bipro.table.grid/filter`; chưa có `bipro.table.cell/header`) Table view: mã `bipro.table.cell`, `bipro.table.header.<cột>` trong `Sources/BIPro/Table/TableWorkspace.swift`; ca `UITests/BIProUITests/Areas/TableViewTests.swift` (UI-TABLE-001…): mở bảng, đọc số dòng và giá trị ô đã biết, sắp xếp cột, bộ lọc cột, thanh công thức, cột chọn → Column tools.
- [x] T082 [P] [US8] (xong 2026-11-25: `Areas/ModelViewTests` 3 ca) Model view cơ bản: mã `bipro.model.relationship.<id>`, `bipro.model.table.<bảng>` trong `Sources/BIPro/Model/ModelWorkspace.swift`; ca `Areas/ModelViewTests.swift` (UI-MODEL-001…): sơ đồ hiện các bảng, chọn quan hệ, **Manage relationships** (`Sources/BIPro/Panes/ManageRelationshipsSheet.swift`: danh sách, Sửa, Xoá, hoàn tác), Model properties (`Sources/BIPro/Model/ModelPropertiesPanel.swift`).
- [x] T083 [P] [US8] (xong 2026-11-26: `Areas/ModelingTests`, `QuickMeasureTests` (5/8 mẫu đạt, NB-007/008), `RenameTests` (đổi tên bảng có cascade + hoàn tác; đổi tên hiển thị trong visual); New measure ở Model view là NB-011) Measure/cột/bảng tính toán + Quick Measure: mã trong `Sources/BIPro/Table/MeasurePropertiesPanel.swift`, `Sources/BIPro/Panes/QuickMeasureSheet.swift`, `Sources/BIPro/Table/ColumnPropertiesEditor.swift`; ca `Areas/ModelingTests.swift` (UI-MODEL-010…): tạo measure bằng thanh công thức và đọc giá trị trong visual, cột tính toán, bảng tính toán, 8 mẫu Quick Measure (mỗi mẫu một ca), đổi tên có cascade (`RenameConfirmationSheet`) và hoàn tác.
- [x] T084 [P] [US8] (xong 2026-11-25: `Areas/DateTableTests`, `Areas/RolesTests`) Mark as Date Table + RLS: mã trong `Sources/BIPro/Panes/MarkAsDateTableSheet.swift`, `ManageRolesSheet.swift`, `ViewAsRoleSheet.swift`; ca `Areas/SecurityDateTests.swift` (UI-MODEL-020…): đánh dấu bảng ngày hợp lệ và không hợp lệ (thông báo lỗi), tạo vai trò + bộ lọc, View as hiện dải vàng và số liệu đổi, hủy View as.
- [x] T085 [P] [US8] (xong 2026-11-26: `Areas/ModelMoreTests`, TMDL xem/sửa) TMDL view: mã trong `Sources/BIPro/Query/QueryWorkspaces.swift` (TMDL), hộp giới thiệu lần đầu; ca `Areas/TMDLTests.swift` (UI-TMDL-001…): xem mã TMDL của một bảng, sửa nhỏ và Apply, Problems(n)/Output, hộp giới thiệu hiện đúng khi bật lại.
- [x] T086 [P] [US8] (xong 2026-11-26: CSV, Excel, SQLite, Parquet; JSON NB-010 (`XCTExpectFailure`); PostgreSQL exempt; tệp sai định dạng UI-GETDATA-007) Get Data (CSV, Excel, JSON, SQLite, Parquet): mã `bipro.getdata.connector.<…>` trong `Sources/BIPro/Shell/GetDataDialog.swift`; ca `Areas/GetDataTests.swift` (UI-GETDATA-001…): với mỗi connector trên bản sao tệp mẫu, đi hết luồng tới Load (hoặc Transform) và kiểm bảng vào Data pane với số hàng đã biết; đường lỗi: tệp sai định dạng → thông báo lỗi, dữ liệu cũ giữ nguyên. Hộp chọn tệp: đường vòng theo R12.
- [x] T087 [P] [US8] (xong 2026-11-26: Enter Data, hai bảng tự nối quan hệ UI-GETDATA-022; PostgreSQL exempt, cần máy chủ) PostgreSQL + Enter Data: mã trong `Sources/BIPro/Shell/DatabaseConnectView.swift`, `Sources/BIPro/Query/EnterDataView.swift`; ca `Areas/EnterDataPostgresTests.swift` (UI-GETDATA-020…): Enter Data tạo 2 bảng và tự phát hiện quan hệ; PostgreSQL chỉ chạy khi có máy chủ cục bộ (`scripts/f2-samples/pg_seed.sh`), thiếu thì `XCTSkip("Không có PostgreSQL")`.
- [x] T088 [P] [US8] (xong 2026-11-26: `Areas/PowerQueryTests` 8 ca, gồm ⌘Z/⇧⌘Z Applied Steps, bước Text/Date/Split/Replace Errors UI-PQ-008, dấu nháy NB-013 UI-PQ-006/007) Power Query: mã `bipro.pq.step.<n>`, `bipro.pq.advanced.<done|editor>` trong `Sources/BIPro/Query/Editor/QueryEditorWindow.swift`, `AdvancedEditorSheet.swift`; ca `Areas/PowerQueryTests.swift` (UI-PQ-001…): mở Transform data, thêm vài bước (Text/Date/Split/Replace Errors), thấy Applied Steps, mở Advanced Editor (nút "Xong"/Done theo ngôn ngữ), gõ M hợp lệ và M lỗi (thông báo lỗi rõ), Close & Apply.
- [x] T089 [P] [US8] (xong 2026-11-26: `Areas/RefreshTests`) Refresh: mã trong `Sources/BIPro/Panes/RefreshProgressSheet.swift`; ca `Areas/RefreshTests.swift` (UI-REFRESH-001…): `⇧⌘R` với nguồn tốt (hộp tiến trình, dữ liệu đổi), và với nguồn lỗi (báo lỗi, giữ dữ liệu, quan hệ và measure còn nguyên). Chạy trên bản sao, `restartClean()` sau ca lỗi.
- [x] T090 [P] [US8] (xong 2026-11-26: Format, Analytics, Theme, Conditional formatting) Format, Analytics, Conditional Formatting, Theme: mã `bipro.format.card.<tên>`, `bipro.format.search`, `bipro.analytics.<đường>` trong `Sources/BIPro/Panes/FormatPane.swift`, `AnalyticsPane.swift`, `ConditionalFormattingSheet.swift`, `ThemePickerPopover.swift`; ca `Areas/FormatTests.swift` (UI-FMT-001…): tìm thẻ bằng ô tìm, đổi một thuộc tính và thấy visual đổi, thêm Constant line, Conditional Formatting (Rules/Gradient/Field value), 6 theme preset.
- [x] T091 [P] [US8] (xong 2026-11-26: trang, Bookmarks, Edit interactions, Filters cơ bản/nâng cao/ngày UI-FILTER-003/004; drill vẫn quarantined vì Nhom6 không có phân cấp, cần fixture riêng) Filters, Bookmarks, Edit interactions, trang: mã trong `Sources/BIPro/Panes/FilterEditor.swift`, `Sources/BIPro/Report/UserBookmark.swift`, thanh trang; ca `Areas/FiltersBookmarksPagesTests.swift` (UI-FILTER-001…, UI-BOOKMARK-001…, UI-PAGE-001…): bộ lọc cơ bản/nâng cao/ngày, thêm/áp/xoá Bookmark, Edit interactions (huy hiệu Filter/Highlight/None), thêm/đổi tên/nhân đôi/xoá trang, hoàn tác.
- [x] T092 [P] [US8] (xong 2026-11-26: chèn ở `Areas/InsertTests`; Copy/Paste, căn lề, nhóm, Cut/Paste sang trang khác UI-INS-013, Format painter UI-INS-014 ở `Areas/ArrangeTests`) Chèn, Cut/Copy/Paste, Format painter: mã trong `Sources/BIPro/Report/Edit/EditCommands.swift`; ca `Areas/InsertTests.swift` (UI-INS-001…): hộp chữ, hình khối (rectangle/oval/line), nút, ảnh PNG/SVG, Cut/Copy/Paste cùng trang và sang trang khác, Format painter, nhóm/bỏ nhóm/căn lề.
- [x] T093 [P] [US8] (xong 2026-11-25: `Areas/ExportTests`, `Areas/FileTests`) Export + Lưu/Lưu thành/Mở lại: mã `bipro.export.<pdf|png|csv>` trong `Sources/BIPro/Export/ExportSheet.swift`; ca `Areas/ExportSaveTests.swift` (UI-EXPORT-001…, UI-FILE-001…): xuất PDF/PNG/CSV vào `build/ui-test/<runID>/`, kiểm tệp ra có và không rỗng; Lưu thành bản sao, đóng, mở lại, kiểm số liệu và trang còn nguyên; tệp gốc không bị ghi (so SHA). Hộp lưu: đường vòng R12.
- [x] T094 [P] [US8] (xong dưới dạng `exempt`: qlmanage treo, kiểm tay ghi ở sổ phủ) Quick Look: ca `Areas/QuickLookTests.swift` (UI-QL-001): chạy `qlmanage -t` trên bản sao `.pbix` (qua `Process`), kiểm sinh được ảnh thumbnail; nếu không ổn định, ghi `exempt` có lý do và cách bạn kiểm tay (xem trước bằng phím Space trong Finder).
- [x] T095 [US8] (xong 2026-11-26: 5 ca theo workspace, 119 nút, đọc từ sổ phủ; so tooltip bỏ qua ký hiệu ⌘ vì nhận dạng chữ đọc sai) Ca nút vô hiệu có chủ ý `UITests/BIProUITests/Sweeps/DisabledByDesignTests.swift` (UI-RIB-DIS-xxx): với mỗi mục sổ đang `pending` chờ ca này (T043), sau khi ca viết xong chuyển sang `disabled-by-design`; với mỗi mục `disabled-by-design`, tìm nút theo mã, kiểm `isEnabled == false` và tooltip bằng chuỗi tiếng Anh đã ghi (OneLake, Dataverse, Copilot, Sensitivity, Publish, Share, R/Python visual, Key influencers, Decomposition tree, Q&A, Azure map…).
- [x] T096 [US8] (xong 2026-11-26: 472 mục, 0 pending, `check --final` qua) Điền sổ phủ cho mọi khu vực/hộp thoại ở T081–T095 (`covered`/`quarantined`/`exempt` có lý do), gom mục `area` và `dialog` còn trống; chạy `ui-coverage.sh check` và xử lý mục thiếu.
- [x] T097 [US8] (xong 2026-11-26: thêm nhóm vào `UITests/groups.txt`; 9 nhóm model/table/getdata/pq/format/filter/insert/export/misc 91/91 qua, không lỗi mới) Chạy các nhóm `Areas/` theo từng nhóm (`--group model|table|getdata|pq|format|filter|export…`), sửa ổn định bộ khung, ghi lỗi mới theo quy tắc chung vào `evidence/NEW-BUGS.md`.

**Checkpoint:** mọi `area`/`dialog` trong sổ có ca hoặc trạng thái hợp lệ; số mục `exempt` ≤ 10%.

---

## Phase 12: User Story 9 — Đo hiệu năng kéo/resize (Ưu tiên: P2)

**Mục tiêu:** có số đo nền kéo di chuyển và resize cho biểu đồ combo (FR-009, SC-006).

**Kiểm thử độc lập:** làm theo `docs/ui-test/PERFORMANCE.md` ra số cho hai kịch bản.

- [x] T098 [US9] (xong 2026-11-26: `DesignSystem/PerfSignpost.swift`) Thêm `os_signpost` (subsystem `local.bipro.app`, category `UITestPerf`, tên `visual.drag.update`) quanh phần việc cập nhật `preview` mỗi sự kiện kéo trong `Sources/BIPro/Report/Edit/EditCanvasOverlay.swift` (hàm `update(to:from:)` và `resizeGesture`) và phần vẽ lại trong `PositionedVisual` (`Sources/BIPro/Report/ReportCanvas.swift`); không đổi hành vi (tắt chi phí khi không có trình ghi).
- [x] T099 [US9] (xong 2026-11-26: không dùng `XCTOSSignpostMetric`, xem `research.md` R7) Ca `UITests/BIProUITests/Performance/DragMovePerfTests.swift` và `DragResizePerfTests.swift` (UI-PERF-001/002): trang `D3` của Nhom6, cửa sổ đặt `1600×1000`, biểu đồ combo `lineClusteredColumnComboChart`, `measure(metrics: [XCTOSSignpostMetric(subsystem:category:name:)], options:)` với 5 lần; chỉ chạy khi `--perf`.
- [x] T100 [US9] (xong 2026-11-26) Viết `docs/ui-test/PERFORMANCE.md`: điều kiện cố định (file, trang, cỡ cửa sổ, loại biểu đồ, bản app, máy), cách chạy ca, quy trình sâu bằng `xcrun xctrace record --template 'Time Profiler' --attach BIPro` (và mẫu `SwiftUI`/`Animation Hitches`) kèm lệnh xuất; bảng **số đo nền** (trung bình, lần chậm nhất, ms) cho hai kịch bản.
- [x] T101 [US9] (xong 2026-11-26: hai lần lệch ≤ 1,5×) Đo lại lần 2 trong cùng điều kiện và ghi vào `docs/ui-test/PERFORMANCE.md`; xác nhận không lệch quá gấp đôi (SC-006); nếu lệch, nêu nguyên nhân và đo lại tới khi ổn định.

**Checkpoint:** số đo nền ghi lại, đo lại lệch ≤ 2×.

---

## Phase 13: Hoàn thiện (Đợt 8 — chéo mọi story)

- [x] T102 (xong 2026-11-26: một dòng UI test trong `CLAUDE.md`, constitution thêm `ui-test.sh` vào lệnh build/test) Cập nhật `CLAUDE.md` bằng `/writing-for-agents`: thêm `zsh scripts/ui-test.sh [--smoke|--full] [--group …]` và `zsh scripts/ui-coverage.sh check` vào danh sách lệnh build/test, ghi quy ước mã định danh, chế độ test `BIPRO_UITEST_SUITE`, và "Xcode 26.3 đã được chọn"; ngắn gọn, không chép log. Đồng bộ `.specify/memory/constitution.md` nếu `CLAUDE.md` mâu thuẫn (CLAUDE.md thắng).
- [x] T103 (xong 2026-11-26: 32 dòng, 28 có ca mới, 4 không chuyển có lý do) Đối chiếu `build/gui-test/results.tsv` (FR-013): với mỗi dòng đã qua/lỗi, ghi ca mới tương ứng hoặc lý do chưa chuyển vào `specs/017-i-ui-test-xcode/evidence/results-reconciliation.md`.
- [x] T104 (xong 2026-11-26: `--smoke` 5/5 lần 22/22 ~194 s, `--full` 150/150 28,5 phút, `--audit` 28/28 45 phút; `evidence/stability-full.md`; đổi 2026-11-26 theo người dùng: tách tầng `--audit` khỏi `--full`; SC-002 chạy bộ mặc định (`--smoke`) 5 lần + `--full` 1 lần, `--audit` 1 lần) Chạy `zsh scripts/ui-coverage.sh check --final` rồi `zsh scripts/ui-test.sh --full` **5 lần liên tiếp** (SC-002); lập bảng kết quả từng lần; ca không ổn định chuyển `quarantined` có nguyên nhân rồi chạy lại 5 lần; đo thời gian bộ khói (< 5 phút) và bộ đủ (< 45 phút) (SC-011), ghi `specs/017-i-ui-test-xcode/evidence/stability-full.md`.
- [x] T105 (xong 2026-11-26: cài đặt không đổi qua mọi lượt, Recent của app sạch, không còn tiến trình; Recent hệ thống bị macOS chặn đọc) Kiểm cô lập lần cuối (SC-007): băm `~/Library/Preferences/local.bipro.app.plist` trước/sau một lần `--full`, phải bằng nhau; kiểm danh sách `recentDocumentURLs` hệ thống không chứa tệp test; kiểm không còn tiến trình `BIPro`.
- [x] T106 (xong 2026-11-26: build, `swift test` 2578 qua, đóng gói release, codesign app + 2 extension; golden nặng qua, trừ 2 ca đo giờ trượt khi máy bận, chạy riêng thì qua; Quick Look đăng ký lại về bản hiện tại) Kiểm cuối US10 (SC-005): `swift build`, `swift test --no-parallel` (≥ 2553 + test mới, 100% qua), golden nặng, `zsh scripts/build-app.sh release`, `codesign --verify --deep --strict "build/BI Pro.app"`, hai extension Quick Look; `git status` cho thấy chỉ tệp mới hoặc sửa nhỏ đúng phạm vi.
- [x] T107 (xong 2026-11-26: `docs/ui-test/COVERAGE-REPORT.md`) Chạy `zsh scripts/ui-coverage.sh report` và đối chiếu SC-009/SC-010: chạy `zsh scripts/ui-coverage.sh check --final` (cấm `pending`); 100% mục có trạng thái hợp lệ, `exempt` ≤ 10% (mỗi mục lý do + cách bạn kiểm tay), 117/117 nút Ribbon (+5 container), 40/40 visual, 5/5 workspace, mọi phím. Lưu bản báo cáo vào `docs/ui-test/COVERAGE-REPORT.md`.
- [x] T108 (xong 2026-11-26: gỡ worktree old-app, xoá ~25 GB kết quả chạy cũ, cài đặt thật light/en, không còn tiến trình app) Dọn: `git worktree remove build/ui-test/old-app` (T028), xoá thư mục chạy cũ trong `build/ui-test/`, kiểm không còn tiến trình app, trả `defaults` về `bipro.appearance=light`/`bipro.language=en` nếu bị đổi.
- [x] T109 (xong 2026-11-26) Cập nhật `docs/STATE.md` (mục tiêu, tiến độ, quyết định đã chốt: UI test bằng XCUITest, sổ phủ, cô lập bằng `BIPRO_UITEST_SUITE`; lệnh mới; việc tiếp theo) — ngắn gọn.
- [x] T110 (xong 2026-11-26: báo cáo trong phiên) Báo cáo cho người dùng: số liệu SC-001…SC-012, danh sách lỗi mới `NB-nnn` (`quarantined`) và các mục `exempt` với cách kiểm tay; **không commit/push** khi người dùng chưa bảo. Nguồn: `specs/017-i-ui-test-xcode/evidence/NEW-BUGS.md`, `docs/ui-test/COVERAGE-REPORT.md` và các tệp `evidence/stability-*.md`.
- [x] T111 (xong 2026-11-26: 5 phát hiện → Phase 14, T112–T116; `evidence/converge.md`) Chạy `/speckit-converge` (đã có `specs/017-…/`) để rà phần chưa xây theo spec/plan/tasks; ghi kết quả vào `evidence/converge.md`.

---

## Phụ thuộc và thứ tự thực hiện

### Phụ thuộc giữa các Phase

- **Phase 1 (Chuẩn bị)** → **Phase 2 (Nền tảng, chặn mọi story)** → các story.
- **US1 (Phase 3)** chạy ngay sau Phase 2; mọi story khác dựa vào `scripts/ui-test.sh` và `Support/`.
- **US2 (Phase 4)** sau US1 (cần `ui-test.sh`, `BIProTestCase`). T028 (dựng bản cũ) có thể chạy nền sớm, ngay từ Phase 2.
- **US3 (Phase 5)** sau Phase 2 (cần `AXID` và khung); **chặn** US5, US6, US7, US8 (cần sổ để quét).
- **US10 (Phase 6)** là mốc giữa sau US1–US3; kiểm cuối ở Phase 13.
- **US4 (Phase 7)** sau US1; **US6 (Phase 8)** sau US3 và các mã hộp thoại (T058); **US5 (Phase 9)** sau US3 và khung ở US6 (`EventDriver`, `AppReset`); **US7 (Phase 10)** sau US3 và T053 (ô tích); **US8 (Phase 11)** sau US3; **US9 (Phase 12)** sau US2 (`EditCanvasOverlay` mã định danh).
- **Phase 13** sau tất cả.

### Thứ tự khuyến nghị (một lead, tuần tự)

Phase 1 → 2 → **3 (MVP, dừng báo)** → 4 → 5 → 6 → 7 → 8 → 9 → 10 → 11 → 12 → 13.

### Cơ hội song song

- Phase 2: T012–T018 (`Support/` mỗi tệp một chủ) và T007 với `Support/` không giao nhau.
- Phase 11: T081–T094 (tệp view và tệp test khác nhau); `COVERAGE.tsv` do lead gom.
- Phase 9: T067 (thân quét) độc lập với T066 (mã định danh) về tệp, nhưng T068 trở đi cần cả hai.
- Nếu giao agy: mỗi worker một thư mục `UITests/BIProUITests/<Sweeps|Areas|Flows>/` không giao nhau, theo quy tắc worktree và `docs/tasks/<tên>.md` của `CLAUDE.md`.

### Ví dụ chạy song song cho Phase 11

```text
Worker A: T081 (Table), T082 (Model), T083 (Modeling)
Worker B: T085 (TMDL), T086 (Get Data), T087 (Enter Data/PostgreSQL), T088 (Power Query)
Worker C: T090 (Format/Analytics/CF/Theme), T091 (Filters/Bookmarks/Pages), T092 (Insert)
Lead:     T084, T089, T093, T094, rồi T095–T097 (sổ phủ tuần tự)
```

## Chiến lược triển khai

- **MVP trước:** Phase 1–3 (US1): một lệnh chạy ổn định, cô lập, có ảnh khi trượt. Dừng báo người dùng.
- **Giá trị sớm:** Phase 4 (US2) khoá 6 lỗi; Phase 5 (US3) cho thấy "tất cả" đo được ngay cả khi chưa có ca quét.
- **Tăng dần:** US4 → US6 → US5 → US7 → US8 → US9. Mỗi story kết thúc bằng `ui-coverage.sh check` đạt và bộ khói chạy xanh.
- **Cổng dừng:** sau Phase 3 (MVP), sau Phase 5 (sổ phủ), sau Phase 9 (quét Ribbon) và sau Phase 11 báo người dùng số liệu và danh sách lỗi mới trước khi tiếp.
- **Lỗi mới:** ghi `NB-nnn` và `quarantined`; người dùng quyết định sửa; không tự mở rộng phase.
- **Cam kết kỷ luật:** không `sleep` cố định ngoài `EventDriver`; không ghi ngoài `build/ui-test/` (và `evidence/`, `docs/ui-test/`); không ghi đè tệp gốc; không commit/push khi người dùng chưa bảo.

## Phase 14: Convergence

- [x] T112 (xong 2026-11-26: `Areas/TableRibbonTests` UI-TABLE-020/021, gắn mã cho hàng định dạng nhanh; decimalPlaces, dataGroups sang disabled-by-design) Viết ca cho 13 nút Ribbon Table view và 2 container đang `quarantined` vì thiếu ca (New measure/column/table ở tab Home/Table tools/Column tools của Table view; currencyFormat, percentFormat, thousandsFormat, decimalFormat, decimalPlaces khi chọn cột số; tooltip `dataGroups`; container `clipboardStack`, `formattingQuickRow`), rồi chuyển trạng thái trong `docs/ui-test/COVERAGE.tsv` per FR-016 (partial)
- [x] T113 (xong 2026-11-26) Sửa FR-021 trong `specs/017-i-ui-test-xcode/spec.md` và D14/Đợt 8 trong `plan.md` cho khớp quyết định 2026-11-26: bộ đủ không gồm tầng `--audit` per FR-021 (contradicts)
- [x] T114 (xong 2026-11-26: không cần tệp mẫu riêng: ca UI-DRILL-003 dựng biểu đồ với phân cấp "Loại giao dịch" có sẵn trong Nhom6; mã mới `bipro.datapane.hierarchy.*`) Dựng báo cáo mẫu có visual phân cấp ngày (bản sao trong `build/ui-test/`), viết ca drill (Drill down/up, Expand next level, container drill) và chuyển 6 mục drill khỏi `quarantined` per FR-016, FR-019 (partial)
- [x] T115 (xong 2026-11-26: `VisualSweepTests.testMeasureOnlyVisualsDraw`, nhóm audit) Thêm ca gán measure cho `cardVisual` và `gauge` và kiểm vẽ (thay `draws:no`) trong `UITests/BIProUITests/Sweeps/VisualSweepTests.swift` per FR-018 (partial)
- [x] T116 (xong 2026-11-26: 22/24 nút kiểm bằng `Areas/RibbonEffectTests`, không phải lỗi; `refreshVisuals`, `guidedLearning` người dùng xem tay: bình thường) Người dùng xem tay 24 nút "bấm không phản hồi" theo `evidence/ribbon-noresponse.md`, rồi chuyển mỗi mục thành `covered` (hiệu ứng vô hình) hoặc lỗi `NB-nnn` per SC-010 (partial)
