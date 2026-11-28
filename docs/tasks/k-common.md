# Phase K: quy tắc chung cho worker

Bạn làm trong repo Swift **BI Pro** (ứng dụng macOS giống Power BI Desktop, Swift 6, SwiftUI), trong một git worktree riêng tách từ `main`.

## Đọc trước

1. `claude.md`, `.specify/memory/constitution.md`
2. `docs/PHASE_K_PQ_PLAN.md`, `docs/PHASE_K_TASKS.md` (đợt và vai của bạn)
3. `docs/phase-k-ownership.tsv`
4. `docs/phase-k-contracts/` (đợt 2–4)
5. `docs/phase-f-evidence/vm-f3/`, `vm-f4/`, `vm-f7/`, `vm-f8/`, `pq-editor-closeout.md` (quan sát Desktop đã có)

## Phạm vi

- Chỉ làm task thuộc đúng đợt và vai được giao. Chỉ sửa tệp thuộc vai của bạn trong bảng sở hữu.
- Cần đổi tệp của vai khác hoặc đổi chữ ký hợp đồng: không sửa; ghi vào báo cáo mục "Đề xuất cho lead" và làm tiếp phần còn lại.
- Chức năng của vai kia chưa có (stub) là bình thường: viết phần của mình theo hợp đồng và test ở mức model.

## Cấm

- Commit, push, đổi nhánh, tạo hay xoá worktree.
- Cài package, `pip install`, tải từ mạng, thêm thư viện ngoài.
- Chạy `scripts/ui-test.sh` hay `xcodebuild test` (chiếm chuột và bàn phím của người dùng).
- Điều khiển máy ảo Windows, dịch ngược Power BI.
- Ghi vào `~/Downloads`; đọc hay in mật khẩu.
- Hard-code kết quả để test qua; sửa, tắt hay xoá test có sẵn cho qua. Ngoại lệ: hành vi đổi theo task thì sửa test và liệt kê từng cái trong báo cáo.

## Quan sát Power BI

Trước khi viết code cho một nhóm task, ghi `docs/phase-k-evidence/dot<N>/<a|b>/QUAN-SAT.md`: điều đã có bằng chứng (dẫn tệp) và điều **[SUY ĐOÁN]**. Hàm, tên bước, mã M chưa có bằng chứng thì chú thích `[SUY ĐOÁN]` trong mã (hàm M để `observed: false`). Gom các điểm đó thành probe trong cùng thư mục: truy vấn `.m` tự đủ dữ liệu (`#table`) trả cột TRUE/FALSE như `docs/phase-f-evidence/pq-editor-transform-checks.m`, kèm `CHECKLIST.md` các bước người dùng bấm trên Desktop.

## Cách làm

- Viết test đỏ trước, rồi cài cho xanh, từng task một.
- Test mới ở `Tests/BIProTests/PhaseK/Engine/` (A) hoặc `Tests/BIProTests/PhaseK/UI/` (B), `Tests/MEngineTests/` (A).
- Bám phong cách mã quanh đó. Chuỗi giao diện song ngữ bằng `bi()`/`biN()`; thông điệp engine bằng `lt(vi, en)`. Mã M sinh ra không phụ thuộc ngôn ngữ giao diện.
- Giao diện (B): chỗ bấm được dùng `.biHover`/`.biPlain` hoặc ghi `// biHover-exempt:`; nút vô hiệu không gắn `onHover`, có tooltip lý do; mỗi điều khiển mới có mã `bipro.*` (AXID); chạy được ở Dark Mode và hai ngôn ngữ; Ribbon không cuộn ngang. Nút Ribbon mới thêm dòng vào `docs/ui-test/COVERAGE.tsv`.
- Dữ liệu người dùng: lỗi thì giữ nguyên mô hình; không `try!`, không `fatalError`, không lập chỉ mục chưa kiểm biên.

## Lệnh

Chạy từng lệnh riêng, không nối bằng `&&`, `;`, `|`; không dùng `cd`, `rm`, `cp`, `mkdir`. Tạo và sửa tệp bằng công cụ tệp của bạn.

- `swift build`
- `swift test --filter <tên>` khi đang làm; `swift test --no-parallel` trước khi bàn giao
- Golden nặng (vai A, hoặc khi đụng truy vấn): `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6|ORA|VIS|ExportCSVTests|ExportRenderTests|QuickLookSummaryTests|V11BDAXGoldenTests"`
- Sổ phủ (vai B): `python3 scripts/ui_coverage.py check`
- `git status`, `git diff`, `git log`, `git grep`, `ls`, `grep`, `wc`, `cmp`

Nếu sandbox chặn lệnh `swift`, thêm `--disable-sandbox`. Test trượt vì bị sandbox chặn, hoặc vì vai kia đang build cùng máy (ca đo giờ, `UserDefaults`): chạy riêng ca đó một lần, ghi vào báo cáo, không sửa test. Sập SIGBUS sau khi đổi struct dùng chung: build bằng `--scratch-path .build-sach`.

## Xong việc

1. `swift build` không lỗi, không cảnh báo mới từ tệp của bạn.
2. `swift test --no-parallel` qua; vai A thêm golden nặng giữ nguyên số khớp. Fixture ngoài git thiếu làm test tự bỏ qua thì ghi rõ.
3. Mỗi task có test theo cột "Xong khi".
4. Vai B: ảnh PNG giao diện mới ở `build/k-out/dot<N>/`, tự mở xem không trống, không lỗi (`ImageRenderer` không vẽ `ScrollView` và `NSViewRepresentable`: dùng cờ `scrollable: false`).
5. `git status` chỉ có tệp thuộc vai của bạn.
6. Báo cáo `docs/tasks/k<N>-<a|b|w0>-report.md`: bảng từng task (xong / chưa, lý do), tệp đã sửa, lệnh test đã chạy kèm dòng kết quả cuối, điểm `[SUY ĐOÁN]`, test cũ đã sửa, đề xuất cho lead, việc còn tồn.

Không bàn giao như đã xong khi còn mục chưa đạt: ghi rõ mục nào và vì sao.
