# Báo cáo W0 — Phase K Đợt 1

## Trạng thái

| Việc | Kết quả |
|---|---|
| Quan sát K0 và K2 | Đã ghi trên Desktop 2.160.1151.0. Có công thức và tên bước, dữ liệu lưới, menu, hộp thoại, 83 kết quả probe, minh chứng Load more và tác vụ chưa quan sát. [QUAN-SAT.md](../phase-k-evidence/dot1/QUAN-SAT.md) |
| Hợp đồng Swift Đợt 1 | Đã thêm kiểu, case và stub. Mọi switch với kết quả lệnh mới biên dịch. |
| Hợp đồng Swift Đợt 2–4 | Đã ghi chữ ký, kiểu dữ liệu, giá trị mặc định, lỗi và quy ước gọi. [Đợt 2](../phase-k-contracts/dot-2.md), [Đợt 3](../phase-k-contracts/dot-3.md), [Đợt 4](../phase-k-contracts/dot-4.md) |
| Kiểm thử stub | Ba ca mới qua. Kiểm lý do khoá hiện hành, không phát sinh bước, không đổi bản nháp/lịch sử và xác nhận chèn/Undo của lệnh cũ. |
| Cổng build và test | Build qua. Cổng test đầy đủ còn vướng một kỳ vọng đã lỗi tại HEAD. |

## Thay đổi hợp đồng theo quan sát

- `FilterClause` nhận cột và And/Or tùy dòng vì Advanced Filter Rows cho chọn riêng từng dòng. Hai trường tùy chọn giữ cách gọi dùng cột và phép nối mặc định cho Basic.
- `StepCommandOutcome.needsNavigationConfirmation` và `perform(_:confirmInsert:confirmNavigation:)` để vai B phân biệt hộp Navigation Step. Continue thay đoạn sau bước đang chọn. Add as New Query sao chép các bước tới vị trí chọn và điều hướng trong bản sao.
- `StepFactory` trả mảng rỗng cho bốn lệnh mới. `perform` từ chối khi mảng rỗng trước khi xác nhận chèn và ghi lịch sử. `stepEditability` dùng cùng lý do khoá với lệnh sửa hiện có và xử lý trường hợp không có bước. `addQueryFromDrillDown` trả lý do “chưa cài”, `distinctValues` trả nil.
- Phần còn lại dùng hợp đồng đã ghi, gồm bỏ giá trị với chuỗi bất đẳng thức nối `and`, Remove Empty so với null và chuỗi rỗng, và Load more khi còn hàng ngoài preview. [PHASE_K_TASKS.md](../PHASE_K_TASKS.md#hợp-đồng-w0)

## Tệp thay đổi

- Hợp đồng engine và state ở `Sources/MEngine/StepFactory.swift`, `Sources/BIPro/Query/QueryEditorState.swift` và `Sources/BIPro/Query/QueryEditorState+PhaseK.swift`.
- Switch đầy đủ ở `Sources/BIPro/Query/Editor/QueryEditorWindow.swift` và bốn hộp thoại `AppendDialog.swift`, `CustomColumnDialog.swift`, `GroupByDialog.swift`, `MergeDialog.swift` trong `Sources/BIPro/Query/Editor/Dialogs/`.
- Test mới `Tests/BIProTests/PhaseK/Engine/PhaseKRoundOneContractTests.swift`. Chưa sửa test cũ.
- Tài liệu điều chỉnh `docs/PHASE_K_TASKS.md`, ba hợp đồng trong `docs/phase-k-contracts/`, ảnh và truy vấn mẫu trong `docs/phase-k-evidence/dot1/`.

## Kiểm thử

| Lệnh | Dòng kết quả |
|---|---|
| `swift build` | `Build complete! (38.35s)`, exit 0. Lần ở sandbox bị chặn ghi cache Clang, lần chạy ngoài sandbox qua. Có cảnh báo cũ về fixture chưa khai báo và mã ngoài phần W0. |
| `swift test --filter PhaseKRoundOneContractTests` trước khi thêm API | Exit 1 tại bước biên dịch test mới. Ba ca mới sau khi thêm API qua trong lượt đầy đủ. |
| `swift test --no-parallel` | `Test run with 2664 tests in 446 suites failed after 189.566 seconds with 1 issue.` Exit 1. Log ghi 135 ca skipped theo điều kiện của bộ test thường. |
| `swift test --skip-build --no-parallel --filter PhaseKRoundOneContractTests` | `Test run with 3 tests in 1 suite passed after 0.014 seconds.` Exit 0. |
| `swift test --no-parallel --filter sourceTypeDefaultsToNilAndSurvivesPrefix` | `Test run with 1 test in 1 suite failed after 0.006 seconds with 1 issue.` Exit 1, cùng lỗi kỳ vọng. |
| `git diff --check` | Exit 0. |

Lỗi duy nhất là `TableDataTests.sourceTypeDefaultsToNilAndSurvivesPrefix`. Dòng 33 kỳ vọng `MSourceType.allCases` có bảy phần tử, trong khi enum có tám, gồm `.date`. Chênh lệch này có ở HEAD `0b816ea`. Hai tệp sản xuất và test liên quan không có diff của W0. Đã xin duyệt cập nhật kỳ vọng của ca cũ theo quy tắc trong `docs/tasks/k-common.md`. [Kỳ vọng test](../../Tests/ColumnStoreTests/TableDataTests.swift#L33), [MSourceType](../../Sources/ColumnStore/TableData.swift#L10)

Cập nhật khi review (2026-11-28): người dùng đã duyệt. Lead thêm `date` vào kỳ vọng của ca trên và sửa K2-B02 theo quan sát menu ô lỗi.

## Điểm cần đối chiếu và bàn giao

- Mục `[SUY ĐOÁN]` còn lại gồm thao tác UI của từng toán tử chưa bấm, tình huống đặc biệt của Applied Steps và một số trạng thái menu. Các hành vi riêng của BI Pro như giữ nguyên byte M khi lưu và hoàn tác khi nguồn thiếu vẫn cần ca của vai A và B theo task. [CHECKLIST.md](../phase-k-evidence/dot1/CHECKLIST.md)
- Hai báo cáo thử đã đóng và bỏ thay đổi, ảnh bằng chứng đã cắt. Không tạo tệp thử trên Windows, commit, push hay tải dữ liệu từ mạng.
