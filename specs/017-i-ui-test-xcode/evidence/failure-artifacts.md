# Báo cáo ca trượt (T026, SC-008), 2026-11-24

Chạy ca cố ý trượt: `TEST_RUNNER_BIPRO_UITEST_DELIBERATE_FAIL=1 zsh scripts/ui-test.sh --only DeliberateFailureTests` → mã thoát 1.

```
Ca trượt:
  - BIProUITests.DeliberateFailureTests testMissingElementReportsNameAndScreenshot
    lý do: ... Không tìm thấy phần tử `bipro.does.not.exist` sau 3 s. Mã bipro.* đang có:
           ["bipro.start.card.blank", "bipro.start.card.excel", "bipro.start.card.onelake", "bipro.start.card.other",
            "bipro.start.card.sample", "bipro.start.card.sql", "bipro.start.recent.list"]
Ảnh chụp lúc trượt (đã chép về build/ui-test/failures/<runID>/): failure--DeliberateFailureTests_testMissingElementReportsNameAndScreenshot.png
```

- Có tên phần tử không tìm thấy, danh sách mã đang có (giúp thấy ngay mã sai/chưa gắn), ảnh cửa sổ lúc trượt và `xcresult`.
- Runner là sandbox nên ảnh được in qua dòng `BIPRO_ARTIFACT` và script chép về `build/ui-test/failures/` (R13).
