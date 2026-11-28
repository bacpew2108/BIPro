# Phase K: prompt và cách chạy

Đổi số đợt `1` thành `2`, `3`, `4` cho các đợt sau (cả trong prompt, tên nhánh và tên báo cáo). Chạy mọi lệnh ở thư mục gốc repo. Lệnh `codex exec` lấy prompt từ clipboard: sao chép khối prompt rồi mới chạy.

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

## Prompt 1: Codex, hợp đồng (chạy một mình, trước)

```text
Bạn là worker W0 (hợp đồng) của Phase K, đợt 1, repo BI Pro. Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu, rồi mục "Đợt 1 → Hợp đồng W0" trong docs/PHASE_K_TASKS.md.

Việc của bạn: chỉ thêm kiểu, case enum, chữ ký hàm và stub đúng như mục Hợp đồng, để hai worker khác làm song song trên đó. Không cài hành vi mới, không đổi hành vi hiện có. Stub không được fatalError: lệnh mới trả mảng bước rỗng hoặc thông báo "chưa cài", hàm trả giá trị như ghi trong chú thích. Xử lý mọi switch bị thiếu case để cả repo biên dịch. Đợt 2–4: tự chốt chữ ký Swift cụ thể cho mọi mục trong Hợp đồng và ghi vào docs/phase-k-contracts/dot-<N>.md, đủ để A và B làm mà không phải hỏi nhau.

Được sửa mọi tệp cần để biên dịch. Thêm test giữ hành vi cũ của stub. Xong khi swift build và swift test --no-parallel qua. Báo cáo ở docs/tasks/k1-w0-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

```bash
codex exec --sandbox workspace-write -C ../PowerBINative-k1-w0 "$(pbpaste)"
```

## Prompt 2: Codex, vai A (engine và trạng thái)

```text
Bạn là worker A của Phase K, đợt 1, repo BI Pro: engine Power Query M, trạng thái Query Editor và ghi PBIX. Một worker khác (B) đang làm giao diện song song trong worktree khác.

Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu. Làm toàn bộ task trong docs/PHASE_K_TASKS.md, mục "Đợt 1 → A (Codex)", theo thứ tự ID. Chỉ sửa tệp có owner A trong docs/phase-k-ownership.tsv. Không sửa Sources/BIPro/Query/Editor/**, UITests/** hay docs/STATE.md. Giữ nguyên chữ ký hợp đồng W0.

Viết test đỏ trước rồi mới cài. Ghi quan sát và đánh dấu [SUY ĐOÁN] cùng probe theo k-common.md. An toàn dữ liệu là ưu tiên: không có đường nào làm mất dữ liệu đã lưu trong PBIX khi nguồn thiếu hoặc truy vấn lỗi.

Xong khi đạt mọi mục "Xong việc" của k-common.md, gồm golden nặng. Báo cáo ở docs/tasks/k1-a-report.md. Không commit, không push, không tải gì từ mạng. Tự làm đến hết danh sách, không dừng hỏi giữa chừng; chỗ vướng thì ghi vào báo cáo và làm task tiếp. Trả lời bằng tiếng Việt.
```

```bash
codex exec --sandbox workspace-write -C ../PowerBINative-k1-a "$(pbpaste)"
```

## Prompt 3: Antigravity, vai B (giao diện)

```text
Bạn là worker B của Phase K, đợt 1, repo BI Pro: giao diện Power Query Editor. Một worker khác (A) đang làm engine M và trạng thái editor song song trong worktree khác, nên hàm hợp đồng trong worktree của bạn vẫn là stub.

Đọc docs/tasks/k-common.md và mọi tài liệu nó yêu cầu. Làm toàn bộ task trong docs/PHASE_K_TASKS.md, mục "Đợt 1 → B (Antigravity)", theo thứ tự ID. Chỉ sửa tệp có owner B trong docs/phase-k-ownership.tsv. Không sửa Sources/MEngine/**, QueryEditorState*.swift hay docs/STATE.md. Giữ nguyên chữ ký hợp đồng W0; không cài thay phần của A.

Tách logic menu, chọn cột và hộp thoại thành model test được, viết test đỏ trước. Chỉ thêm nút hay mục menu có chức năng thật; chưa làm được thì vô hiệu kèm lý do. Viết ca XCUITest nhưng không chạy. Ghi quan sát và đánh dấu [SUY ĐOÁN] theo k-common.md.

Chạy từng lệnh riêng, chỉ dùng lệnh trong danh sách của k-common.md: một lệnh bị từ chối sẽ dừng cả phiên. Xong khi đạt mọi mục "Xong việc", gồm ảnh PNG bạn tự mở xem. Báo cáo ở docs/tasks/k1-b-report.md. Không commit, không push, không tải gì từ mạng. Trả lời bằng tiếng Việt.
```

```bash
orca terminal create --worktree id:<repo>::<đường dẫn worktree k1-b> --command 'agy -p "$(cat build/k1-b-prompt.txt)" --mode accept-edits --settings docs/tasks/k-agy-allow.json --output-format stream-json | tee build/k1-b-run.jsonl'
```

Lưu prompt 3 vào `build/k1-b-prompt.txt` trong worktree `-b` trước. Không dùng Orca thì chạy phần lệnh `agy …` ngay trong thư mục worktree đó.

## Sau khi cả hai xong

Mở Claude Code ở repo chính và gõ: "Review đợt 1 Phase K: worktree k1-a và k1-b theo cổng ghép trong docs/PHASE_K_TASKS.md".
