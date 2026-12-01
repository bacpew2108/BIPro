# Kế hoạch Kiến trúc: Phase P — BI Pro `0.5 Beta`

## Chiến lược Kỹ thuật (Zero External Dependencies)
1. **Tái sử dụng lõi `SQLFoldingEngine` (P1 → P2):**
   - `Sources/Connectors/Folding/SQLFoldingEngine.swift` biên dịch cả chuỗi bước Power Query (`[QueryStep]`) lẫn đặc tả truy vấn visual (`DirectQuerySpec`) sang SQL an toàn có trích dẫn định danh & literal theo 4 dialect (`postgres`, `mysql`, `sqlServer`, `sqlite`).
2. **An toàn tuyệt đối cho mã mở rộng (P1-03 & P3-01):**
   - OAuth2 token lưu duy nhất trong `CredentialVault.web` (macOS Keychain), không bao giờ ghi vào `.pbix`/`.pbit`/`.pbip` hay log.
   - Custom Visual `.pbiviz` chạy trong `WKWebView` với CSP `default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:;` và yêu cầu người dùng xác nhận tin cậy opt-in trước khi chạy JS.
3. **OOXML thuần Swift (P3-02):**
   - `PPTXExporter` tái sử dụng `PBIXKit.ZipWriter` và `ReportPageExporter.renderPNG(..., scale: .x2)` giống mô hình `XLSXExporter` đã kiểm chứng ở Phase O.
4. **Live Sync `.pbip` không phụ thuộc ngoài (P3-03):**
   - Dùng `DispatchSource.makeFileSystemObjectSource` với debounce 300ms theo dõi thư mục `definition/` của `.Report` và `.SemanticModel`.
5. **Tối ưu đa nhân Apple Silicon (P4-02):**
   - Dùng `DispatchQueue.concurrentPerform` / `TaskGroup` trên phân đoạn độc lập (`ColumnStore` / `DAXEngine` / `VertiPaqEncoder`) với ngưỡng kích hoạt ≥ 250.000 dòng để tránh chi phí điều phối trên bảng nhỏ.
