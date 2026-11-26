# Kế hoạch triển khai: Phase I — Hạ tầng và bộ UI test bằng Xcode, phủ toàn bộ chức năng

**Nhánh:** `main` (không tạo nhánh riêng) · **Ngày:** 2026-11-24 · **Sửa phạm vi:** 2026-11-24 · **Spec:** [`spec.md`](spec.md)

**Đầu vào:** đặc tả ở `specs/017-i-ui-test-xcode/spec.md` (đã mở rộng sang "tất cả chức năng và phím bấm"). Nghiên cứu và spike ở [`research.md`](research.md).

## Tóm tắt

Thêm một **project Xcode chỉ chứa UI Testing Bundle** (`UITests/BIProUITests.xcodeproj`) mở `build/BI Pro.app` đã đóng gói bằng `XCUIApplication(url:)`, chạy bằng `xcodebuild test` qua `scripts/ui-test.sh`. Test tìm phần tử theo `accessibilityIdentifier` ([`contracts/accessibility-identifiers.md`](contracts/accessibility-identifiers.md)) và chạy trên **kho cài đặt cô lập do app tự chọn khi có `BIPRO_UITEST_SUITE`** ([`contracts/test-mode.md`](contracts/test-mode.md)). Spike: mở app, thấy 61 nút, qua trong ~3 giây, không đụng `Sources/`.

Phạm vi "tất cả" được đo bằng một **sổ phủ** `docs/ui-test/COVERAGE.tsv` và lệnh `scripts/ui-coverage.sh check` ([`contracts/coverage-ledger.md`](contracts/coverage-ledger.md)): mọi nút Ribbon (117, cộng 5 mã container), loại visual (40), phím tắt, workspace, connector và khu vực chức năng phải có ca test hoặc lý do miễn; thêm mục mới vào mã mà quên sổ thì kiểm trượt. Phần lớn ca là **ca quét theo danh mục** (một thân test chung chạy từng mục trong sổ), nên không phải viết tay hàng trăm ca. Thay đổi mã app: gom điểm đọc cài đặt (`AppDefaults.store`), chế độ test, mã định danh, `os_signpost`, và sửa BUG-01/02/03 sau khi có test đỏ.

## Bối cảnh kỹ thuật

**Ngôn ngữ/Phiên bản**: Swift 6.2.4 (Xcode 26.3); app dùng Swift 6 toolchain, UI test đặt `SWIFT_VERSION=5.0`; công cụ kiểm sổ phủ bằng `python3` chuẩn (không cài gói)
**Phụ thuộc chính**: XCTest, XCUIAutomation, `os` (signpost), Instruments (`xctrace`) — toàn bộ của Apple, không gói ngoài
**Lưu trữ**: `UserDefaults` suite cô lập mỗi lần chạy; fixture là bản sao trong `build/ui-test/<runID>/`; sổ phủ `docs/ui-test/COVERAGE.tsv` trong repo
**Kiểm thử**: XCUITest (mới) + giữ nguyên `swift test` (2553 test, thêm test xuất danh mục) và golden nặng
**Nền tảng đích**: macOS 15+ Apple Silicon; chạy trên máy phát triển, không CI
**Loại dự án**: ứng dụng desktop (SwiftUI/AppKit) + hạ tầng test
**Mục tiêu hiệu năng**: bộ khói < 5 phút, bộ đủ < 45 phút (SC-011); số đo nền kéo/resize lặp lại được (SC-006)
**Ràng buộc**: không thêm thư viện ngoài; `swift build`/`swift test`/`build-app.sh` không đổi kết quả; test chạy lúc không có người dùng chuột/bàn phím; không ghi đè file gốc; không đổi cài đặt người dùng
**Quy mô/Phạm vi**: ~270 mục sổ phủ (117 nút Ribbon + 5 container + 40 visual + ~25 phím/hộp + 5 workspace + 6 connector + ~70 khu vực/hộp thoại); ~150–200 ca (phần lớn là vòng quét); ≈ 150 mã định danh

## Kiểm tra Hiến pháp

*Cổng: phải đạt trước nghiên cứu; kiểm lại sau thiết kế.* Hiến pháp: `.specify/memory/constitution.md` v1.2.0.

| Nguyên tắc | Đánh giá |
|---|---|
| I. Quan sát Power BI trước | **Không áp dụng:** hạ tầng test, không thêm hành vi Power BI. Ghi rõ trong spec. Hiệu ứng mong đợi của từng lệnh (`expect`) lấy từ hành vi đã quan sát ở các phase trước và từ chính mã (`disabledReason` của catalog), không bịa. |
| II. Power BI là golden | **Không áp dụng:** không tính số mới. Ca đọc KPI/hàng so với giá trị đã quan sát, không hard-code để test qua một lỗi. |
| III. Native, không thư viện ngoài | **Đạt:** chỉ XCTest/XCUIAutomation/`os`/Instruments và `python3` chuẩn cho công cụ kiểm sổ. Loại XcodeGen/Tuist (R1). |
| IV. Ranh giới dữ liệu và mạng | **Đạt:** fixture là bản sao, gốc `~/Downloads/bipro-golden/` chỉ đọc; ra ở `build/ui-test/`; không mạng, không cài gói. Cài đặt người dùng được bảo vệ (R3, SC-007). |
| V. Hợp đồng trước, mỗi file một chủ | **Đạt có điều kiện:** 4 hợp đồng đã chốt trong `contracts/`. Đợt 0 lập `docs/phase-i-ownership.tsv`. Một lead làm tuần tự nên không có xung đột file; nếu giao agy cho vòng quét thì mỗi worker một thư mục `UITests/BIProUITests/<nhóm>/` không giao nhau. |
| Ràng buộc sản phẩm | Không đổi tên app, định dạng `.pbix`, màu nhấn, trạng thái nút vô hiệu. Test VM Power BI Desktop vẫn do người dùng làm tay (không liên quan). |
| Quy trình | `docs/` là cấp trên: **sửa `CLAUDE.md`** (thêm `scripts/ui-test.sh`, `scripts/ui-coverage.sh`, dùng `/writing-for-agents`) và `docs/STATE.md`. Hiến pháp ghi lệnh test là những lệnh trong `CLAUDE.md`, nên đây là việc bắt buộc. Commit/push chỉ khi người dùng bảo. |

**Vi phạm cần biện minh:** không có.

Kiểm lại sau thiết kế: cùng kết quả. Bề mặt thay đổi mã app rộng hơn (mã định danh ở nhiều view), nhưng chỉ thêm thuộc tính trợ năng, không đổi hành vi; chế độ test và `AppDefaults` được khoá bằng test đơn vị.

## Cấu trúc dự án

### Tài liệu của phase

```text
specs/017-i-ui-test-xcode/
├── spec.md
├── plan.md                       # tệp này
├── research.md                   # Phase 0 (kèm kết quả spike, R11 và R12 cho phạm vi "tất cả")
├── data-model.md                 # Phase 1
├── quickstart.md                 # Phase 1
├── contracts/
│   ├── accessibility-identifiers.md
│   ├── ui-test-runner.md
│   ├── test-mode.md
│   └── coverage-ledger.md
├── evidence/                     # log đỏ trước khi sửa, ảnh trượt chủ đích
└── tasks.md                      # /speckit-tasks (chưa tạo)
```

### Mã nguồn (gốc repo)

```text
UITests/                                    # MỚI: ngoài Sources/ và Tests/, SwiftPM bỏ qua
├── BIProUITests.xcodeproj/
│   └── project.pbxproj                     # viết tay, objectVersion 77, thư mục đồng bộ
└── BIProUITests/                           # tự gom vào target, không sửa pbxproj khi thêm tệp
    ├── Support/                            # AppLauncher (mở app, cô lập, fixture), Waits, Drag/Key helper (CGEvent), Reset/khởi động lại sạch, ảnh chụp khi trượt, đọc sổ phủ
    ├── Flows/                              # Boot, Shell, CanvasInteraction, DataPane, AppearanceLanguage, DAXQuery  (Story 4)
    ├── Sweeps/                             # RibbonSweep, ShortcutSweep, VisualSweep (vòng quét theo sổ; Story 5, 6, 7)
    ├── Areas/                              # TableView, ModelView, TMDL, GetData, EnterData, PowerQuery, Refresh, FormatPane, Analytics, Filters, Bookmarks, Pages, Insert, Theme, CondFormat, Export, SaveReopen, QuickLook  (Story 8)
    ├── Regression/                         # Bug01 … Bug06  (Story 2)
    └── Performance/                        # DragMovePerf, DragResizePerf  (Story 9)

scripts/ui-test.sh                          # MỚI: chạy test (hợp đồng ui-test-runner.md)
scripts/ui-coverage.sh                      # MỚI: kiểm/báo cáo/sinh khung sổ phủ (hợp đồng coverage-ledger.md)

Sources/BIPro/                              # CHỈ thêm/sửa nhỏ, không đổi cấu trúc thư mục
├── Settings/AppDefaults.swift              # MỚI: điểm duy nhất chọn UserDefaults (standard hoặc suite test)
├── Settings/AppPreferences.swift, UITranslator.swift, DocumentState.swift, Report/Edit/DocumentActions.swift, Query/NavigatorState.swift, Query/SourceQuery.swift   # dùng AppDefaults
└── (nhiều view)                            # chỉ thêm .accessibilityIdentifier + os_signpost; sửa BUG-01/02/03

Tests/BIProTests/                           # test đơn vị: AppDefaults, RibbonCatalogDumpTests (xuất catalog.json), test BUG-01/02/03 ở tầng logic nếu có seam

docs/ui-test/COVERAGE.tsv                   # MỚI: sổ phủ (nguồn sự thật của "tất cả")
docs/ui-test/PERFORMANCE.md                 # MỚI: quy trình xctrace + số đo nền
docs/phase-i-ownership.tsv                  # MỚI: bảng sở hữu file (Đợt 0)
CLAUDE.md, docs/STATE.md                    # cập nhật lệnh test và trạng thái
```

**Quyết định cấu trúc:** UI test bundle độc lập ở `UITests/`, không đụng `Package.swift`. App không đổi cấu trúc; chỉ thêm `AppDefaults.swift`.

## Quyết định thiết kế (bằng chứng ở research.md)

| # | Quyết định | Căn cứ |
|---|---|---|
| D1 | Mở app đã đóng gói bằng `XCUIApplication(url:)`, không dựng app trong Xcode | R1 (spike 1) |
| D2 | `project.pbxproj` tối thiểu + thư mục đồng bộ (`objectVersion 77`) | R2 (spike 2, 4) |
| D3 | Cô lập cài đặt **ở phía app** bằng `BIPRO_UITEST_SUITE`; **không** dùng `CFFIXED_USER_HOME` | R3 (spike 3: không hiệu lực) |
| D4 | Chế độ test không ghi Recent của hệ thống; `Untitled` tạm không vào Recent (sửa BUG-01) | R3 |
| D5 | Mở tệp mẫu bằng tham số dòng lệnh + `-ApplePersistenceIgnoreState YES`; fixture là bản sao | R4 (spike 2) |
| D6 | Mã định danh `bipro.<khu-vực>.<tên>`; ô tích Data pane bấm theo toạ độ trong hàng | R5 |
| D7 | Kéo thả bằng API gốc `click(forDuration:thenDragTo:)` (đã đo: hoạt động); `CGEvent` bị loại vì runner sandbox | R6, R13 |
| D8 | Hiệu năng: `os_signpost` + `XCTOSSignpostMetric`; sâu hơn bằng `xctrace` | R7 |
| D9 | Chứng minh test có thể đỏ cho BUG-04/05/06 bằng worktree `94fb75b` | R8 |
| D10 | `scripts/ui-test.sh` kiểm Xcode, tiến trình, băm cài đặt thật, mã thoát 0–4 | R9, `ui-test-runner.md` |
| D11 | **Sổ phủ** là nguồn sự thật của "tất cả"; `scripts/ui-coverage.sh check` so với mã nguồn | R11, `coverage-ledger.md` |
| D11b | Trong lúc làm, mục sổ mới có `status=pending`; `check` thường chấp nhận, `check --final` (chốt, `--full`) cấm — để `swift test` không đỏ giữa chừng | analyze I1, `coverage-ledger.md` |
| D12 | Ca quét theo danh mục: một thân test, vòng lặp theo sổ, mỗi mục trong `XCTContext.runActivity`; danh mục Ribbon/visual xuất từ test Swift (`catalog.json`), phím tắt quét bằng `grep` | R11 |
| D13 | Mỗi mục kết thúc bằng "về trạng thái chuẩn" (Esc, hoàn tác, hoặc khởi động lại app sạch sau lệnh phá); lệnh phá chạy cuối nhóm trên bản sao | R11 |
| D14 | Ba tầng chạy: **khói** (nền + 6 lỗi + vài luồng chính + 1 mẫu mỗi vòng quét), **đủ** (`--full`) và **kiểm toàn bộ** (`--audit`: quét Ribbon, quét đủ visual, nút vô hiệu; tách khỏi bộ đủ ngày 2026-11-26) | FR-021, SC-011 |
| D15 | Hộp tệp hệ thống: đường vòng (tham số dòng lệnh, `⇧⌘G` điền đường dẫn); không ổn định thì `exempt` có lý do | R12 |

## Các đợt làm việc

**Đối chiếu Đợt ↔ Phase của `tasks.md`:** Đợt 0 = Phase 1 · Đợt 1 = Phase 2 + Phase 3 (US1) · Đợt 2 (sổ phủ) = Phase 5 (US3) · Đợt 3 (khoá lỗi) = Phase 4 (US2) · Đợt 4 = Phase 7 (US4) + Phase 8 (US6) · Đợt 5 = Phase 9 (US5) · Đợt 6 = Phase 10 (US7) + Phase 11 (US8) · Đợt 7 = Phase 12 (US9) · Đợt 8 = Phase 13; US10 kiểm giữa ở Phase 6. Thứ tự thực hiện theo **`tasks.md`**: khoá lỗi (Phase 4) làm **trước** sổ phủ (Phase 5) vì chứng minh sớm giá trị của hạ tầng; hai Đợt 2 và 3 trong danh sách dưới đây giữ để đối chiếu nội dung, không phải thứ tự.

Làm tuần tự bởi lead; `/tdd` cho mã app, `/diagnosing-bugs` cho lỗi khó. Mỗi đợt kết thúc bằng build + test liên quan qua và báo người dùng. Vòng quét (Đợt 3–6) có thể giao agy theo thư mục riêng nếu người dùng muốn, theo quy tắc worktree và `docs/tasks/` trong `CLAUDE.md`.

- **Đợt 0 — Hợp đồng và khung.** Chốt `contracts/` (xong), lập `docs/phase-i-ownership.tsv`, tạo `UITests/` với project + một ca khói, `scripts/ui-test.sh` và `scripts/ui-coverage.sh` khung, `RibbonCatalogDumpTests`. Đạt khi `xcodebuild test` chạy một ca mở app và qua; `swift build`/`swift test` không đổi.
- **Đợt 1 — Nền ổn định (US1, US10, FR-001…006).** `AppDefaults` + chế độ test + Recent; `AppLauncher`, khởi động lại sạch, ảnh khi trượt; kiểm cô lập SC-007; chứng minh kéo thả và gõ phím (D7) bằng ca BUG-05. Đóng R3, R6.
- **Đợt 2 — Sổ phủ và khung quét (US3, FR-014, 015).** `catalog.json`, sinh khung `COVERAGE.tsv` (`status=pending`) cho 117 nút + 5 container, 40 visual, phím, workspace; `scripts/ui-coverage.sh check/report`; lead điền `expect` cho từng mục; thử trượt bằng mã giả (SC-012). Đóng R11.
- **Đợt 3 — Khoá lỗi (US2, FR-007, FR-012).** Test BUG-01/02/03 → đỏ (lưu `evidence/`) → sửa → xanh. Test BUG-04/05/06 → đỏ trên `94fb75b`, xanh trên hiện tại.
- **Đợt 4 — Luồng chính + quét phím (US4, US6, FR-008, FR-017).** Khởi động, Backstage/Options/Cài đặt, lọc chéo, tích trường, Appearance/ngôn ngữ, DAX Query; ca cho mọi tổ hợp phím và Enter/Esc từng hộp.
- **Đợt 5 — Quét Ribbon (US5, FR-016).** Quét theo workspace/tab, nhóm lệnh phá cuối nhóm; lệnh "bấm mà không phản hồi" ghi thành lỗi.
- **Đợt 6 — Quét visual và khu vực (US7, US8, FR-018, 019).** 40 loại visual; Table, Model/RLS, TMDL, Get Data (+Enter Data), Power Query, Refresh, Format/Analytics/Filters, Bookmarks/Edit interactions, trang, Chèn, Theme, Conditional Formatting, Export, Lưu/Mở lại, Quick Look.
- **Đợt 7 — Hiệu năng (US9, FR-009).** `os_signpost`, ca `Performance/`, `docs/ui-test/PERFORMANCE.md` kèm số đo nền.
- **Đợt 8 — Chốt (FR-010, FR-013, FR-021, FR-022).** `swift build`/`swift test --no-parallel`/`build-app.sh` + `codesign`; `ui-coverage.sh check` đạt; bộ khói chạy 5 lần (SC-002, bộ mặc định), bộ đủ và tầng kiểm toàn bộ mỗi tầng một lần; bộ khói < 5 phút, bộ đủ < 45 phút (SC-011); đối chiếu `build/gui-test/results.tsv`; cập nhật `CLAUDE.md`, `docs/STATE.md`.

## Rủi ro

| Rủi ro | Xử lý |
|---|---|
| XCUITest không sinh đủ sự kiện kéo trung gian cho `DragGesture` (R6) | Chứng minh sớm ở Đợt 1; dự phòng `press(forDuration:thenDragTo:…)` rồi `CGEvent` |
| Danh sách Recent của hệ thống làm bẩn kết quả (R3) | Chế độ test không ghi Recent; ca BUG-01 khoá hành vi |
| Quét 117 nút làm trạng thái bẩn, ca sau trượt giả (R11) | "Về trạng thái chuẩn" sau mỗi mục; lệnh phá chạy cuối nhóm; khởi động lại sạch; đo tỷ lệ trượt giả ở SC-002 |
| Viết cột `expect` cho 117 nút tốn công và dễ sai | Sinh khung tự động; điền theo từng tab; lệnh không có hiệu ứng thấy được thì `exempt` có lý do (trần 10%) |
| Nhiều lệnh Ribbon bật theo ngữ cảnh (có dữ liệu, có visual đang chọn) | Cột `context` trong sổ; ca chuẩn bị đúng điều kiện trước khi bấm |
| Quét làm lộ nhiều lỗi thật (nút không phản hồi, ô tích Data pane) | Ghi thành lỗi mới, `quarantined` kèm mã lỗi; **không tự sửa ngoài phạm vi**, báo người dùng quyết |
| Thời gian chạy bộ đủ vượt ngân sách | Bộ khói cho vòng lặp; chia theo workspace; chạy lại riêng từng nhóm; đo ở Đợt 8 |
| Xcode nâng cấp/ghi lại `project.pbxproj` | Commit lại; thư mục đồng bộ giữ cấu trúc nhỏ |
| Hộp tệp hệ thống / Quick Look không điều khiển được | `exempt` có lý do và cách kiểm tay (D15); trần 10% |
| Quyền Accessibility/Automation lần đầu | `ui-test.sh` phát hiện và dừng với hướng dẫn, không báo qua im lặng |
| Test chiếm màn hình lúc người dùng đang làm việc | Cảnh báo trước khi chạy; không chạy tự động nền |
