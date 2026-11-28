# Phase K: quy tắc chung cho worker

Bạn làm trong repo Swift **BI Pro** (ứng dụng macOS giống Power BI Desktop, Swift 6, SwiftUI), trong một git worktree riêng tách từ `main`. Người dùng chạy bạn ở chế độ tương tác.

## Đọc trước

1. `claude.md`, `.specify/memory/constitution.md`
2. `docs/PHASE_K_PQ_PLAN.md`, `docs/PHASE_K_TASKS.md` (đợt và vai của bạn)
3. `docs/phase-k-ownership.tsv`, `docs/tasks/k-vm.md`
4. `docs/phase-k-evidence/dot<N>/QUAN-SAT.md` (W0 ghi), `docs/phase-k-contracts/` (đợt 2–4)
5. `docs/phase-f-evidence/vm-f3/`, `vm-f4/`, `vm-f7/`, `vm-f8/`, `pq-editor-closeout.md` (quan sát Desktop đã có)

## Phạm vi

- Chỉ làm task thuộc đúng đợt và vai được giao. Chỉ sửa tệp thuộc vai của bạn trong bảng sở hữu.
- Cần đổi tệp của vai khác hoặc đổi chữ ký hợp đồng: không sửa; ghi vào báo cáo mục "Đề xuất cho lead" và làm tiếp phần còn lại.
- Chức năng của vai kia chưa có (stub) là bình thường: viết phần của mình theo hợp đồng và test ở mức model.
- Gặp quyết định chỉ người dùng chốt được thì hỏi; việc khác tự làm đến hết danh sách.

## Cấm

- Commit, push, đổi nhánh, tạo hay xoá worktree.
- Cài package, `pip install`, tải từ mạng, thêm thư viện ngoài.
- Chạy `scripts/ui-test.sh` hay `xcodebuild test` (lead chạy ở cổng ghép).
- Dịch ngược Power BI.
- Ghi vào `~/Downloads`; đọc hay in mật khẩu.
- Hard-code kết quả để test qua; sửa, tắt hay xoá test có sẵn cho qua. Ngoại lệ: hành vi đổi theo task thì sửa test và liệt kê từng cái trong báo cáo.

## Quan sát Power BI

Quan sát trước, viết code sau. Đọc quan sát của W0; thiếu điều bạn cần thì xin người dùng lượt máy ảo và quan sát theo `k-vm.md`, ghi vào `docs/phase-k-evidence/dot<N>/<a|b>/QUAN-SAT.md`. Chỉ điều không quan sát được mới chú thích `[SUY ĐOÁN]` trong mã (hàm M để `observed: false`) và gom thành probe trong cùng thư mục: truy vấn `.m` tự đủ dữ liệu trả cột TRUE/FALSE như `docs/phase-f-evidence/pq-editor-transform-checks.m`, kèm `CHECKLIST.md`.

## Cách làm

- Viết test đỏ trước, rồi cài cho xanh, từng task một.
- Test mới ở `Tests/BIProTests/PhaseK/Engine/` (A) hoặc `Tests/BIProTests/PhaseK/UI/` (B), `Tests/MEngineTests/` (A).
- Bám phong cách mã quanh đó. Chuỗi giao diện song ngữ bằng `bi()`/`biN()`; thông điệp engine bằng `lt(vi, en)`. Mã M sinh ra không phụ thuộc ngôn ngữ giao diện.
- Giao diện (B): chỗ bấm được dùng `.biHover`/`.biPlain` hoặc ghi `// biHover-exempt:`; nút vô hiệu không gắn `onHover`, có tooltip lý do; mỗi điều khiển mới có mã `bipro.*` (AXID); chạy được ở Dark Mode và hai ngôn ngữ; Ribbon không cuộn ngang. Nút Ribbon mới thêm dòng vào `docs/ui-test/COVERAGE.tsv`.
- Dữ liệu người dùng: lỗi thì giữ nguyên mô hình; không `try!`, không `fatalError`, không lập chỉ mục chưa kiểm biên.

## Lệnh build và test

- `swift build`
- `swift test --filter <tên>` khi đang làm; `swift test --no-parallel` trước khi bàn giao
- Golden nặng (vai A, hoặc khi đụng truy vấn): `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6|ORA|VIS|ExportCSVTests|ExportRenderTests|QuickLookSummaryTests|V11BDAXGoldenTests"`
- Sổ phủ (vai B): `python3 scripts/ui_coverage.py check`

Nếu sandbox chặn lệnh `swift`, xin duyệt chạy ngoài sandbox hoặc thêm `--disable-sandbox`. Test trượt vì sandbox, hoặc vì vai kia đang build cùng máy (ca đo giờ, `UserDefaults`): chạy riêng ca đó một lần, ghi vào báo cáo, không sửa test. Sập SIGBUS sau khi đổi struct dùng chung: build bằng `--scratch-path .build-sach`.

## Xong việc

1. `swift build` không lỗi, không cảnh báo mới từ tệp của bạn.
2. `swift test --no-parallel` qua; vai A thêm golden nặng giữ nguyên số khớp. Fixture ngoài git thiếu làm test tự bỏ qua thì ghi rõ.
3. Mỗi task có test theo cột "Xong khi".
4. Vai B: ảnh PNG giao diện mới ở `build/k-out/dot<N>/`, tự mở xem không trống, không lỗi (`ImageRenderer` không vẽ `ScrollView` và `NSViewRepresentable`: dùng cờ `scrollable: false`).
5. `git status` chỉ có tệp thuộc vai của bạn.
6. Báo cáo `docs/tasks/k<N>-<a|b|w0>-report.md`: bảng từng task (xong / chưa, lý do), tệp đã sửa, lệnh test đã chạy kèm dòng kết quả cuối, điểm `[SUY ĐOÁN]`, test cũ đã sửa, đề xuất cho lead, việc còn tồn.

Không bàn giao như đã xong khi còn mục chưa đạt: ghi rõ mục nào và vì sao.
