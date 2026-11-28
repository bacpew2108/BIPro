# Phase K: prompt và cách chạy

Người dùng tự chạy và trò chuyện với Codex, Antigravity. Đổi số đợt `1` thành `2`, `3`, `4` cho các đợt sau (cả trong prompt, tên nhánh và tên báo cáo). Chạy lệnh ở thư mục gốc repo.

## Chuẩn bị mỗi đợt

Worktree lấy từ commit, nên tài liệu Phase K và kết quả đợt trước phải được commit vào `main` trước.

```bash
git worktree add ../PowerBINative-k1-w0 -b k1-w0 main
```

Sau khi W0 được review, commit và ghép vào `main`:

```bash
git worktree add ../PowerBINative-k1-a -b k1-codex main
git worktree add ../PowerBINative-k1-b -b k1-agy main
```

Chép fixture ngoài git vào từng worktree (thiếu thì test golden tự bỏ qua). Làm cho `-w0`, `-a`, `-b`:

```bash
mkdir -p ../PowerBINative-k1-a/build/f-out
cp -R build/f-out/samples ../PowerBINative-k1-a/build/f-out/
rsync -a --include='*/' --include='*.pbix' --exclude='*' docs/ ../PowerBINative-k1-a/docs/
```

## Mở agent

Vào thư mục worktree, mở `codex` hoặc `agy`, dán prompt. Khi agent xin chạy `prlctl`, `cliclick` hay `swift` ngoài sandbox thì duyệt. Bật máy ảo "Windows 11" và mở sẵn Power BI Desktop trước khi chạy W0. Lúc agent đang bấm chuột trong máy ảo, không dùng chuột và bàn phím.

## Prompt 1: Codex, quan sát và hợp đồng (chạy một mình, trước)

```text
Bạn là worker W0 của Phase K, đợt 1, repo BI Pro. Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu, rồi toàn bộ mục "Đợt 1" trong docs/PHASE_K_TASKS.md.

Việc 1, quan sát: tôi cho phép bạn điều khiển máy ảo theo docs/tasks/k-vm.md. Quan sát trên Power BI Desktop mọi hành vi mà task đợt 1 của vai A và B cần: tên bước, mã M nguyên văn, giá trị và lỗi từng ô, menu chuột phải, hộp thoại. Ghi docs/phase-k-evidence/dot1/QUAN-SAT.md, đủ để hai worker kia viết code mà không phải đoán. Chỗ không quan sát được ghi [SUY ĐOÁN].

Việc 2, hợp đồng: thêm kiểu, case enum, chữ ký hàm và stub theo mục "Hợp đồng W0", để hai worker làm song song trên đó. Quan sát cho thấy hợp đồng sai hoặc thiếu thì sửa theo quan sát, cập nhật docs/PHASE_K_TASKS.md và ghi lý do. Không cài hành vi mới, không đổi hành vi hiện có. Stub không được fatalError: lệnh mới trả mảng bước rỗng hoặc thông báo "chưa cài", hàm trả giá trị như ghi trong chú thích. Xử lý mọi switch bị thiếu case để cả repo biên dịch. Đợt 2–4: tự chốt chữ ký Swift cụ thể cho mọi mục trong Hợp đồng và ghi vào docs/phase-k-contracts/dot-<N>.md.

Được sửa mọi tệp cần để biên dịch. Thêm test giữ hành vi cũ của stub. Xong khi swift build và swift test --no-parallel qua. Báo cáo ở docs/tasks/k1-w0-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

## Prompt 2: Codex, vai A (engine và trạng thái)

```text
Bạn là worker A của Phase K, đợt 1, repo BI Pro: engine Power Query M, trạng thái Query Editor và ghi PBIX. Một worker khác (B) đang làm giao diện song song trong worktree khác.

Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu. Làm toàn bộ task trong docs/PHASE_K_TASKS.md, mục "Đợt 1 → A (Codex)", theo thứ tự ID. Chỉ sửa tệp có owner A trong docs/phase-k-ownership.tsv. Không sửa Sources/BIPro/Query/Editor/**, UITests/** hay docs/STATE.md. Giữ nguyên chữ ký hợp đồng W0.

Viết test đỏ trước rồi mới cài. Dựa trên quan sát của W0; cần quan sát thêm thì xin tôi lượt máy ảo rồi làm theo docs/tasks/k-vm.md. An toàn dữ liệu là ưu tiên: không có đường nào làm mất dữ liệu đã lưu trong PBIX khi nguồn thiếu hoặc truy vấn lỗi.

Xong khi đạt mọi mục "Xong việc" của k-common.md, gồm golden nặng. Báo cáo ở docs/tasks/k1-a-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

## Prompt 3: Antigravity, vai B (giao diện)

```text
Bạn là worker B của Phase K, đợt 1, repo BI Pro: giao diện Power Query Editor. Một worker khác (A) đang làm engine M và trạng thái editor song song trong worktree khác, nên hàm hợp đồng trong worktree của bạn vẫn là stub.

Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu. Làm toàn bộ task trong docs/PHASE_K_TASKS.md, mục "Đợt 1 → B (Antigravity)", theo thứ tự ID. Chỉ sửa tệp có owner B trong docs/phase-k-ownership.tsv. Không sửa Sources/MEngine/**, QueryEditorState*.swift hay docs/STATE.md. Giữ nguyên chữ ký hợp đồng W0; không cài thay phần của A.

Tách logic menu, chọn cột và hộp thoại thành model test được, viết test đỏ trước. Chỉ thêm nút hay mục menu có chức năng thật; chưa làm được thì vô hiệu kèm lý do. Viết ca XCUITest nhưng không chạy. Dựa trên quan sát của W0; cần quan sát thêm thì xin tôi lượt máy ảo rồi làm theo docs/tasks/k-vm.md.

Xong khi đạt mọi mục "Xong việc" của k-common.md, gồm ảnh PNG bạn tự mở xem. Báo cáo ở docs/tasks/k1-b-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

## Sau khi cả hai xong

Mở Claude Code ở repo chính và gõ: "Review đợt 1 Phase K: worktree k1-a và k1-b theo cổng ghép trong docs/PHASE_K_TASKS.md".
