# Nghiên cứu: Phase I — Hạ tầng UI test bằng Xcode

**Ngày:** 2026-11-24 · Xcode 26.3 (17C529), Swift 6.2.4, macOS 15.6.1, `MACOSX_DEPLOYMENT_TARGET` của app = 15.
Mọi kết luận dưới đây có **spike chạy thật** (project thử ở thư mục tạm, không nằm trong repo) trừ khi ghi khác.

## R1. Chạy UI test lên app đã đóng gói bằng cách nào?

- **Quyết định:** project Xcode chỉ chứa **một UI Testing Bundle** (`com.apple.product-type.bundle.ui-testing`), không có target app. Test mở app đã đóng gói bằng `XCUIApplication(url:)` (API có sẵn trên macOS, `XCUIApplication.h` dòng 42), trỏ tới `build/BI Pro.app` do `scripts/build-app.sh` tạo.
- **Bằng chứng (spike 1):** `xcodebuild test` mở `BI Pro.app`, thấy cửa sổ, đếm 61 nút, qua trong 3,2 s; app tự đóng khi xong; không hộp thoại quyền nào chặn.
- **Vì sao:** giữ nguyên cách build/đóng gói/ký (hai extension Quick Look, `codesign --deep --strict`), không sao chép mã nguồn app sang Xcode, đúng ràng buộc FR-010 và "chỉ thêm".
- **Phương án đã loại:**
  - Bọc package bằng target app trong `.xcodeproj` (UI test chuẩn của Xcode): nhân đôi cấu hình app, dễ lệch với `build-app.sh`, phải tự dựng lại hai `.appex`.
  - Target test của SwiftPM: SwiftPM không có UI test bundle.
  - Dùng công cụ sinh project bên thứ ba (XcodeGen, Tuist): thêm công cụ ngoài, vi phạm nguyên tắc III nếu chưa hỏi.

## R2. `project.pbxproj` viết tay có bền không?

- **Quyết định:** viết tay một `project.pbxproj` tối thiểu, `objectVersion = 77`, dùng **`PBXFileSystemSynchronizedRootGroup`** cho thư mục nguồn test.
- **Bằng chứng (spike 2 và 4):** `xcodebuild -list` nhận target + scheme; tệp `Sub/Helper.swift` trong thư mục con tự được biên dịch mà không sửa `project.pbxproj`.
- **Vì sao:** thêm tệp test mới không đụng `project.pbxproj`, nên việc bảo trì thủ công gần như bằng 0 và agent không làm hỏng được cấu trúc.
- **Cài đặt cần có:** `SDKROOT=macosx`, `MACOSX_DEPLOYMENT_TARGET=15.0`, `SWIFT_VERSION=5.0` (UI test không cần Swift 6 strict), `GENERATE_INFOPLIST_FILE=YES`, `CODE_SIGN_STYLE=Automatic` + `CODE_SIGN_IDENTITY="-"` (ký cục bộ, không cần tài khoản Apple), `PRODUCT_BUNDLE_IDENTIFIER=local.bipro.uitests`.
- **Rủi ro:** Xcode lần sau mở và "nâng cấp" project có thể ghi lại tệp. Chấp nhận: kết quả vẫn hợp lệ, chỉ cần commit lại.

## R3. Cô lập cài đặt người dùng (FR-005, SC-007)

- **Kết quả spike 3 (quan trọng):** đặt `CFFIXED_USER_HOME` trong `launchEnvironment` **không** cô lập: bấm Dark trong Settings đã ghi `bipro.appearance = dark` vào cài đặt thật của người dùng (tôi đã khôi phục về `light`). Thư mục tạm không nhận tệp nào.
- **Quyết định:** cô lập **ở phía app**: khi biến môi trường `BIPRO_UITEST_SUITE=<tên>` có mặt, mọi chỗ đọc/ghi cài đặt dùng `UserDefaults(suiteName:)` đó thay cho `.standard`.
- **Chỗ cần đổi (kiểm kê bằng grep, mọi chỗ trong `Sources/BIPro`):** `AppPreferences.swift:132` (tham số `defaults`), `DocumentState.swift:113, 353` (`lastWorkspace`), `UITranslator.swift:79` (`bipro.language`), `DocumentActions.swift:393-404` (`RecentFiles`), `NavigatorState.swift:91` và `SourceQuery.swift:50-55` (`SQLiteODBC`). Gom về một điểm `AppDefaults.store`.
- **Danh sách "Recent" của hệ thống** (`NSDocumentController.recentDocumentURLs`) không nằm trong `UserDefaults`: ở chế độ test, app không ghi tài liệu mới vào danh sách đó (BUG-01 cũng liên quan: tệp `Untitled.pbix` tạm đang lọt vào danh sách).
- **Gieo giá trị khởi đầu** (ví dụ ngôn ngữ English): chạy với `launchArguments` kiểu `-bipro.language en` (argument domain). Ở chế độ test, app chép các khoá `bipro.*`/`lastWorkspace` từ argument domain sang suite khi khởi động, để test không phải mở Settings chỉ để đặt ngôn ngữ.
- **Kiểm chứng ngoài app:** `scripts/ui-test.sh` so cài đặt thật trước và sau; khác nhau thì báo lỗi (SC-007).
- **Bổ sung 2026-11-26 (người dùng duyệt):** hộp mở/lưu và khung cửa sổ của macOS ghi thẳng vào miền của app, cô lập phía app không chặn được. `scripts/ui_prefs_guard.py` trả lại **từng khoá** loại này sau mỗi lượt; khoá khác bị đổi vẫn là lỗi. Không chép đè cả miền (giữ lý do loại bên dưới: dừng giữa chừng thì tệ nhất chỉ còn khoá hộp thoại bị lệch).
- **Phương án đã loại:** sao lưu/khôi phục plist thật quanh mỗi lần chạy (mất cài đặt nếu tiến trình chết giữa chừng); `CFFIXED_USER_HOME` (không hiệu lực, đã đo).

## R4. Mở file mẫu và tránh khôi phục cửa sổ

- **Bằng chứng (spike 2):** truyền đường dẫn `.pbix` làm `launchArguments` mở được tài liệu; cửa sổ có tiêu đề `Nhom6_work.pbix`; 4,4 s.
- **Quyết định:** truyền `-ApplePersistenceIgnoreState YES` để macOS không khôi phục cửa sổ cũ (đã gây hai cửa sổ ở lần test tay). Fixture luôn là **bản sao** trong `build/ui-test/<run>/`, không bao giờ là file gốc ở `~/Downloads/bipro-golden/`.
- Vị trí cửa sổ đổi theo lần mở (đã thấy ở màn phụ x=-1734, màn chính, v.v.): test tìm phần tử theo mã định danh, không phụ thuộc toạ độ.

## R5. Mã định danh (`accessibilityIdentifier`)

- **Hiện trạng đo được (cây AX, ngày 2026-11-24):** nhiều nút chỉ có nhãn `help` (tooltip), không có tên/mã; nút trong Settings có tiêu đề rỗng; hàng pane Data gộp con (`.accessibilityElement(children: .combine)`) nên ô tích **không** là phần tử riêng.
- **Quyết định:** thêm `.accessibilityIdentifier("bipro.<khu-vực>.<tên>")` cho các điều khiển mà bộ test cần; danh mục là hợp đồng ở `contracts/accessibility-identifiers.md`. Mã bằng tiếng Anh không dấu, ổn định giữa Việt/Anh, không đổi hành vi hay nhãn VoiceOver.
- **Ngoại lệ ô tích Data pane:** giữ hàng gộp cho VoiceOver; test bấm ô tích bằng toạ độ **tương đối trong khung hàng** (ô tích nằm ở độ lệch cố định trong hàng) thay cho phần tử riêng. Nếu bấm mà trường không vào visual thì ghi thành lỗi mới (đây là lỗi nghi ngờ từ đợt test tay, spec Giả định).

## R6. Kéo thả trong XCUITest

- **Bằng chứng (spike 2):** `coordinate.click(forDuration:thenDragTo:)` chạy không lỗi. **Chưa chứng minh** nó sinh đủ sự kiện kéo trung gian để `DragGesture` của SwiftUI nhận (lỗi BUG-05 chính là chỗ cử chỉ kéo).
- **Quyết định:** kiểm chứng ở Đợt 1 bằng chính test BUG-05; dự phòng theo thứ tự: (1) `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`, (2) tiện ích gửi chuỗi sự kiện chuột bằng `CGEvent` từ tiến trình test (đã chạy được ở đợt test tay, runner có quyền Accessibility như script).
- **Kết quả đã đo (T019, 2026-11-24, `evidence/r6-drag.md`):** (1) hoạt động: dời đúng quãng kéo; dự phòng (2) `CGEvent` **không dùng được** vì runner sandbox (R13). Chỉ còn cách (1), kèm biến thể giữ chuột `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`.
- **Test live-resize (BUG-06):** cần dừng giữa lúc đang giữ chuột để kiểm nội dung đã co; dùng tiện ích gửi sự kiện từng bước (giữ chuột, kéo, chụp/đọc trạng thái, thả).

## R7. Đo hiệu năng (US4, FR-009, SC-006)

- **Công cụ có sẵn:** `xcrun xctrace` 26.0 (Instruments dòng lệnh: Time Profiler, SwiftUI, Animation Hitches) và `XCTOSSignpostMetric`/`XCTClockMetric`/`XCTCPUMetric` trong XCTest.
- **Quyết định:** hai lớp đo:
  1. **Tự động, lặp lại được:** app phát `os_signpost` (subsystem `local.bipro.app`, category `UITestPerf`) quanh phần việc mỗi lần cập nhật khung tạm khi kéo/resize; test dùng `measure(metrics: [XCTOSSignpostMetric(...)])` cho ra thời gian trung bình và lần chậm nhất, lưu làm số đo nền. **Đổi 2026-11-26:** đo thật cho thấy `XCTOSSignpostMetric` chỉ lấy khoảng **đầu tiên** của mỗi lượt (5 giá trị trùng khớp khung đầu trong luồng signpost) và một lượt đã làm runner sập trong `MXMOSSignpostMetric` (SIGSEGV). Thay bằng: ca chỉ tạo thao tác, `ui-test.sh --perf` ghi luồng `log stream --signpost`, `scripts/ui_perf_summary.py` tính trung bình, p95, chậm nhất cho khung đầu/giữa/thả; thêm khoảng `visual.drag.frame` (tới khi main thread sắp nghỉ) vì phần tính khung tạm chỉ 0,06 ms, không phản ánh độ mượt.
  2. **Thủ công, sâu:** quy trình `xctrace record --template 'Time Profiler'` (và `SwiftUI`) gắn vào app đang chạy kịch bản kéo; ghi lại ở `docs/ui-test/PERFORMANCE.md`.
- Signpost rất rẻ khi không có trình ghi; không đổi hành vi app.
- **Điều kiện cố định để so sánh:** cùng báo cáo mẫu, cùng trang, cùng cỡ cửa sổ (`1600×1000` đặt qua test), cùng biểu đồ combo; ghi phiên bản app và máy trong tệp baseline.

## R8. Mức xanh/đỏ (SC-003, FR-007)

- **BUG-01/02/03 (còn tồn):** viết test, chạy trên mã hiện tại, lưu log đỏ vào `specs/017-i-ui-test-xcode/evidence/`, rồi sửa.
- **BUG-04/05/06 (đã sửa ở `123d28a`):** để chứng minh test **có thể** đỏ, dựng bản app từ commit trước (`94fb75b`) trong một worktree riêng và chạy test trên bản đó; thấy đỏ, rồi chạy trên bản hiện tại thấy xanh. Chi phí: một lần build bản cũ (vài phút); đáng với BUG-05 nhất, vì nó từng lọt qua 2553 unit test.

## R9. Điều kiện chạy và an toàn

- UI test bấm thật nên cần máy mở khoá, màn hình sáng, không có người đụng chuột/bàn phím (spec Giả định). `scripts/ui-test.sh` in cảnh báo này trước khi chạy.
- Lần đầu Xcode có thể hỏi quyền Accessibility cho runner; spike đã chạy không bị hỏi, nhưng script phải phát hiện lỗi quyền và dừng với thông báo rõ (spec Trường hợp biên).
- Không chạy test song song (một con trỏ, một app): `-parallel-testing-enabled NO`.
- App tắt sạch sau mỗi test (`app.terminate()` trong `tearDown`), và script kiểm không còn tiến trình `BIPro` (trừ extension do hệ thống gọi).

## R10. Không phá build hiện có (US5)

- Thư mục `UITests/` nằm ngoài `Sources/` và `Tests/` nên SwiftPM bỏ qua. Cần chạy thật `swift build`, `swift test --no-parallel` và `build-app.sh` sau khi thêm để xác nhận (task kiểm).
- Thay đổi mã app chỉ gồm: `AppDefaults` (gom điểm đọc cài đặt), chế độ test (env), mã định danh, signpost, và sửa 3 lỗi. Không đổi thư mục `Sources/`.

## R11. Phủ "tất cả": sổ phủ và quét theo danh mục (mở rộng 2026-11-24)

- **Vấn đề:** 122 mã Ribbon (117 nút bấm được + 5 container; 19 khe workspace × tab), ~20 tổ hợp phím riêng, 40 loại visual và hàng chục khu vực chức năng. Viết tay từng ca không bền và không chứng minh được "đã đủ".
- **Quyết định:** hai lớp:
  1. **Sổ phủ** `docs/ui-test/COVERAGE.tsv` + lệnh `scripts/ui-coverage.sh check` (hợp đồng `contracts/coverage-ledger.md`). Mục trong sổ so với nguồn thật trong mã; thiếu mục thì kiểm trượt (SC-012).
  2. **Ca quét theo danh mục:** một thân test chung nhận danh sách mục từ sổ và chạy từng mục trong `XCTContext.runActivity`, nên một lỗi ở một lệnh không dừng cả lượt. Quét Ribbon, quét visual và quét phím tắt dùng chung bộ khung này.
- **Nguồn danh sách đáng tin:** `RibbonCatalog.allRegisteredSpecs()` đã có sẵn trong mã (`RibbonCatalog.swift`); một test Swift trong `swift test` xuất danh mục thành `build/ui-test/catalog.json` (tab, workspace, `RibbonCommandID`, `Availability`, khoá lý do vô hiệu). Không đọc mã bằng regex cho Ribbon/visual. Riêng phím tắt không có danh mục trong mã nên lấy bằng `grep` `keyboardShortcut`/`onKeyPress` rồi so với sổ.
- **Hiệu ứng mong đợi phải do người viết ghi** (cột `expect`): một nút "chạy được" nghĩa là gì không suy ra tự động được. Ba loại đủ cho phần lớn lệnh: mở một hộp/pane có mã định danh, đổi một trạng thái đọc được (ví dụ `Undo` bật lên), hoặc xuất hiện nội dung. Lệnh nào không có hiệu ứng thấy được thì ghi `exempt` kèm lý do, nằm dưới trần 10%.
- **Giữ ca độc lập:** mỗi lệnh chạy sau một bước "về trạng thái chuẩn" (đóng hộp bằng Esc, hoàn tác, hoặc khởi động lại app sạch sau lệnh phá trạng thái). Nhóm lệnh phá (Refresh với nguồn lỗi, Close & Apply, xoá) chạy cuối nhóm trên bản sao.
- **Thời gian:** ước 117 nút × ~2–3 s + 40 visual × ~4 s + phím + luồng ≈ 10–20 phút; đặt ngân sách SC-011 (khói < 5 phút, đủ < 45 phút).

## R12. Thành phần phụ thuộc môi trường

- **Hộp mở/lưu tệp của hệ thống** chạy trong tiến trình riêng (đã gặp: `cliclick` không tới được). XCUITest thấy được hộp này như cửa sổ của app khác nhưng không ổn định; ưu tiên đường vòng: mở tệp bằng tham số dòng lệnh; lưu bằng đường dẫn điền vào ô tên và `⇧⌘G`. Nếu không đáng tin thì ghi `exempt` với cách kiểm tay.
- **PostgreSQL** cần máy chủ cục bộ: ca có điều kiện tiên quyết, bỏ qua có thông báo nếu không có (đã có `scripts/f2-samples/pg_seed.sh`).
- **Quick Look** (`.appex`) chạy trong tiến trình hệ thống: kiểm gián tiếp bằng `qlmanage -p`/`-t` nếu ổn định, không thì `exempt`.
- **Tệp mẫu nguồn dữ liệu** (CSV, Excel, JSON, SQLite, Parquet) lấy từ `build/f-out/samples/`; sao vào thư mục chạy trước mỗi ca.

## Kết luận

Không còn mục `NEEDS CLARIFICATION`. Rủi ro còn mở cần chứng minh sớm (Đợt 1): R6 (kéo thả sinh đủ sự kiện), R3 (cô lập đầy đủ, kể cả danh sách Recent của hệ thống) và R11 (quét Ribbon đủ ổn định để chạy 117 nút liền mạch).

## R13. Runner UI test chạy trong sandbox (phát hiện khi cài đặt, 2026-11-24)

- **Đo được** (`ProbeTests` tạm, đã xoá): runner `local.bipro.uitests.xctrunner` có thư mục nhà là container
  (`~/Library/Containers/local.bipro.uitests.xctrunner/Data`). **Ghi được** chỉ vào `NSTemporaryDirectory()`;
  **không ghi được** vào `/private/tmp`, `build/` của repo hay `~/Library/Preferences` (lỗi 513). **Đọc được** repo,
  `~/Downloads/bipro-golden/` và `~/Library/Preferences/local.bipro.app.plist` khi dùng đường dẫn nhà thật
  (`getpwuid`), không dùng `homeDirectoryForCurrentUser`.
- **Hệ quả thiết kế:**
  1. Thư mục làm việc của ca (bản sao fixture, ảnh chụp) nằm ở `NSTemporaryDirectory()/bipro-uitest/<runID>/`, không phải `build/ui-test/<runID>/`.
  2. Ảnh chụp lúc trượt: test in dòng `BIPRO_ARTIFACT <đường dẫn>`; `scripts/ui-test.sh` (không sandbox) chép về `build/ui-test/failures/<runID>/`. Ảnh cũng nằm trong `xcresult`.
  3. Mọi thao tác ghi vào repo (sổ phủ, evidence, `build/ui-test/`) do script làm, không do test.
  4. Ca đọc được plist thật nên có thể tự kiểm SC-007 trong test (T025) bằng đường dẫn nhà thật; script vẫn kiểm độc lập.
- App (không sandbox, mở bằng `XCUIApplication(url:)`) đọc được fixture trong thư mục tạm của runner: sẽ xác nhận ở T024.

## R14. Chữ của tooltip không đọc được bằng API XCUITest (phát hiện khi cài đặt, 2026-11-24)

- **Đo được:** rê chuột vào thẻ vô hiệu thì XCUITest thấy phần tử `HelpTag` (có khung, ví dụ 261×32) nhưng **không có `label`, `value`, `title` hay chữ con**: `debugDescription` chỉ có `HelpTag, {frame}, Disabled`. `XCUIElementAttributes` cũng không có thuộc tính "help".
- **Quyết định:** nhận dạng chữ trên ảnh chụp của `HelpTag` bằng framework **Vision** của Apple (`VNRecognizeTextRequest`, `en-US`, không sửa chính tả), so khớp mờ (bỏ khoảng trắng và dấu câu, không phân biệt hoa/thường). Không thêm thư viện ngoài (nguyên tắc III).
- **Hệ quả cho sổ phủ:** cột `expect=tooltip:<chuỗi tiếng Anh của disabledReason>` kiểm bằng so khớp mờ trên chữ nhận dạng; UI test chạy ở ngôn ngữ English. Tooltip dài có thể xuống dòng nên ghép các dòng nhận dạng bằng khoảng trắng.
- **Phương án đã loại:** đổi `accessibilityLabel` hoặc thêm `accessibilityHint` chỉ để test đọc được (đổi nội dung VoiceOver, trái FR-003).
