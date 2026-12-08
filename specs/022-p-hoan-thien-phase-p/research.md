# Research: Hoàn thiện Phase P (022)

Quan sát Power BI: `docs/phase-p-evidence/QUAN-SAT.md`. Mục dưới đây là các quyết định thiết kế rút từ quan sát đó và từ khảo sát code hiện có (2026-12-07).

## R1. Nạp mô hình khi mở `.pbip`

- **Decision:** Hai đường. (a) Có `<X>.SemanticModel/.pbi/cache.abf`: dùng nguyên byte làm `DataModel` của một `.pbix` dựng trong bộ nhớ (cache.abf có chữ ký "This backup was created using XPress9 compression." giống hệt `DataModel` trong `.pbix`, `DataModelStream.detect` đọc được), rồi áp TMDL của thư mục lên mô hình bằng đường `applyTMDL` có sẵn (`TMDLParser.edits(old:new:)`) để lấy thay đổi đã sửa ngoài. (b) Không có cache (trường hợp phổ biến khi lấy từ Git, vì `.gitignore` của Desktop loại `cache.abf`; cũng là `.pbip` do BI Pro ghi): dựng mô hình từ TMDL bằng `ModelBuilder` (R3) rồi nạp dữ liệu bằng truy vấn M.
- **Rationale:** Desktop coi TMDL là nguồn đúng, cache chỉ là dữ liệu. Dùng cache khi có cho mở nhanh và khớp số liệu Desktop đã lưu (SC-003).
- **Alternatives:** Luôn dựng lại từ TMDL (chậm, cần nguồn dữ liệu truy cập được, không khớp golden khi nguồn ở Windows); chỉ đọc cache (bỏ qua thay đổi TMDL ngoài — sai với quy trình Git).

## R2. Mở `.pbip` từ Finder/hộp Open

- **Decision:** Khai báo UTType `com.microsoft.powerbi.pbip` (đuôi `.pbip`, conforms `public.json`) trong `PBIXDocument.readableContentTypes` và Info.plist (`build-app.sh`). `PBIXDocument` giữ `enum Content { case pbix(Workspace), pbipManifest(Data) }`; closure của `DocumentGroup` có `file.fileURL`, nên dựng `Workspace` dự án ở đó qua `PBIPOpener`, rồi `DocumentState.attachPBIPProject(url:)`. Lỗi dựng → view báo lỗi trong cửa sổ, không mở nửa chừng.
- **Rationale:** `FileDocument.init` không có URL; closure thì có. Giữ một đường mở cho cả Finder, hộp Open, Recent.
- **Alternatives:** Ghi `.pbix` tạm rồi mở (cách cũ của `importPBIPProject`: mất TMDL, cửa sổ trỏ tệp tạm, ⌘S không biết dự án) — bỏ.

## R3. Dựng mô hình từ định nghĩa (`ModelBuilder`) — dùng chung cho `.pbit` Load và `.pbip` không cache

- **Decision:** Định nghĩa trung gian `ModelDefinition` (bảng: cột, kiểu, `sourceColumn`, định dạng, ẩn, cột tính toán; measure; phân vùng M hoặc DAX; quan hệ; biểu thức/tham số; annotation thời gian tự động) đọc từ TOM JSON (`DataModelSchema` của `.pbit`) và từ `TMDLModel` (`TMDLParser.parse`). `ModelBuilder` bắt đầu từ `NewDocument.blank()`, đánh giá các phân vùng M theo **thứ tự phụ thuộc** (bảng tham chiếu bảng khác hoặc tham số), với tham số đã tiêm giá trị, bằng `MEvaluator` + `SourceFunctions.bindings` (cùng môi trường `RefreshCoordinator` dùng, gồm cả Enter Data), rồi phát `ModelEdit` (`addTable` qua `TableLoader`, `updateColumn`, `addMeasure`, `addCalculatedColumn/Table`, `addRelationship`, `setQuery`) trong một lần `modelEditor.apply`. Bảng thời gian tự động (`LocalDateTable_*`, `DateTableTemplate_*`) không phát lại từ định nghĩa mà để `AutoDateTime` có sẵn tạo lại khi annotation `__PBI_TimeIntelligenceEnabled = 1`.
- **Rationale:** Tái dùng đường ghi T3 đã qua cổng Desktop (Phase F, K); một chỗ duy nhất biến định nghĩa thành mô hình.
- **Alternatives:** Ghi thẳng metadata SQLite + VertiPaq từ JSON (trùng lặp code ghi, rủi ro lệch); dùng `RefreshCoordinator` (cần metadata có sẵn, bỏ qua Enter Data, không theo thứ tự phụ thuộc).
- **Rủi ro:** nguồn không truy cập được từ Mac → bảng đó báo lỗi theo bảng (như làm mới), các bảng khác vẫn nạp; quan hệ tới bảng lỗi bị bỏ kèm cảnh báo.

## R4. Đọc tham số `.pbit`

- **Decision:** Phân tích `meta [...]` của biểu thức thành bản ghi: `DefaultValue`, `List`, `Type`, `IsParameterQueryRequired`; giá trị hiện tại `null` không bao giờ dùng làm mặc định. Tiêm giá trị người dùng bằng cách thay phần trước ` meta ` bằng literal M đúng kiểu (văn bản có ngoặc kép và thoát `"`, số dạng invariant, ngày `#date(...)`, logic `true/false`).
- **Rationale:** Khớp hộp hỏi Desktop (QUAN-SAT §3.3); `PBITParameterInjector` hiện chỉ thay chuỗi.

## R5. Chạy JS custom visual thật

- **Decision:** Trang HTML cô lập: tạo `window.powerbi = { visuals: { plugins: {} }, extensibility: {...} }` **trước** khi chèn JS gói; sau JS: `plugin = powerbi.visuals.plugins[guid]`, `visual = plugin.create({ element, host })`, rồi `visual.update({ dataViews:[dv], viewport:{width,height}, type, operationKind: 0 })`; gọi lại `update` khi dữ liệu/kích thước đổi qua `evaluateJavaScript`. Host stub: `createSelectionManager` (select/clear/registerOnSelectCallback → message `biproSelect`), `createSelectionIdBuilder` (withCategory/withMeasure/createSelectionId mang chỉ số danh mục), `colorPalette.getColor` theo theme báo cáo, `tooltipService` (show/hide no-op), `eventService.renderingStarted/Finished/Failed`, `locale`, `persistProperties` (no-op `[SUY ĐOÁN]`), `fetchMoreData → false`, `displayWarningIcon`, `hostCapabilities.allowInteractions = true`. Lỗi JS (`window.onerror`) → message `biproError` → khung hiện thông báo.
- **Cô lập:** `WKWebsiteDataStore.nonPersistent()`, CSP `default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:`, cộng `WKContentRuleList` chặn mọi tải URL (http/https/file), `loadHTMLString(_, baseURL: nil)`. Thời gian chạy `update` quá 5 s → báo lỗi khung.
- **Rationale:** Đúng cơ chế đăng ký quan sát được (QUAN-SAT §1.4); chỉ API Apple (WebKit).
- **Alternatives:** Giữ `renderBIProVisual` (không chạy visual thật — bỏ).

## R6. `DataView` gửi cho visual

- **Decision:** `CustomVisualQueryAdapter` đọc `capabilities.dataViewMappings[0]`: `categorical` → dựng `queryState` chuẩn (`Category` từ `categories.for.in`/`bind.to`, `Y` từ `values.select[].bind.to` hoặc `values.for.in`) rồi chạy qua `VisualQuerySpecReader` với kiểu nội bộ dạng biểu đồ; `single` → kiểu card; `table` → kiểu bảng. Kết quả `DataView` của BI Pro được `PBIVizDataViewEncoder` chuyển thành JSON DataView Power BI: `metadata.columns[]` (`displayName`, `queryName`, `roles: {<tênVaiTrò>: true}`, `type`, `format`, `isMeasure`, `index`), `categorical.categories[{source, values, identity}]`/`values[{source, values}]`, `single.value`, `table.columns/rows`. Ánh xạ `matrix` → chưa hỗ trợ (thông báo trong khung).
- **Rationale:** Tái dùng toàn bộ DAX/truy vấn đã khớp golden; chỉ thêm lớp đổi tên vai trò và mã hoá JSON.

## R7. Lưu custom visual trong `.pbix`/`.pbip`

- **Decision:** `PBIVizEmbedding` (PBIXKit): ghi `Report/CustomVisuals/<guid>/package.json` (JSON gọn, khoá như Desktop) và `resources/<guid>.pbiviz.json` (byte gốc từ gói nhập); vá `report.json` thêm `resourcePackages` `{name: guid, type: "CustomVisual", items:[{name, path: "<guid>.pbiviz.json", type: "CustomVisualMetadata"}]}` bằng cách nối byte kiểu `PBIRResourcePatch` (giữ byte phần còn lại). `LayoutEditor` theo dõi gói đã nhập trong phiên và đưa vào `addedParts`. Đọc lại: `PBIVizEmbedding.packages(in:)` liệt kê gói nhúng → `Workspace.customVisuals[guid]`.
- **Visual mới:** `PBIRNewVisual` cho `visualType = guid`, `queryState` khoá theo tên vai trò, `sortDefinition` mặc định như Desktop khi có measure, kích thước 300×300.
- **Gỡ gói:** gói giữ lại khi xoá visual cuối (`[SUY ĐOÁN]`, kiểm ở cổng).

## R8. Theo dõi thay đổi ngoài

- **Decision:** Thay `DispatchSource` theo thư mục bằng **FSEvents** (`FSEventStreamCreate`, cờ `kFSEventStreamCreateFlagFileEvents | NoDefer`, độ trễ 1 s) trên thư mục gốc dự án, bỏ qua `.pbi/` và tệp ẩn. Chống báo nhầm khi tự lưu: sau mỗi lần BI Pro ghi, chụp dấu vân tay (đường dẫn → kích thước + mtime + SHA-256 nội dung nhỏ) các tệp quản lý; sự kiện chỉ bật banner khi dấu vân tay khác.
- **Rationale:** `DispatchSource` trên thư mục không bắt sửa nội dung tệp có sẵn trong thư mục con (`pages/<id>/page.json` — đúng ca đã thử trên Desktop); dừng/khởi động lại watcher quanh lần lưu có khe hở. FSEvents là API Apple (CoreServices).

## R9. Áp dụng thay đổi ngoài

- **Decision:** Tải lại **tại chỗ** trong cùng cửa sổ: dựng lại `Workspace` qua `PBIPOpener` rồi thay workspace của `DocumentState` (cùng cơ chế mở tài liệu mới nhưng giữ cửa sổ, trang đang xem nếu còn). Có thay đổi chưa lưu → hỏi "Bỏ thay đổi chưa lưu và áp dụng?". Banner theo Desktop: biểu tượng cảnh báo, "Các tệp của dự án vừa được thay đổi bên ngoài. Áp dụng để xem thay đổi mới nhất." / bản tiếng Anh nguyên văn Desktop, nút "Áp dụng thay đổi bên ngoài", nút ✕.

## R10. Ghi dự án theo cấu trúc Desktop

- **Decision:** `PBIPWriter` ghi: `.gitignore` (2 dòng như Desktop, không ghi đè nếu đã có), `<X>.pbip`/`definition.pbir`/`definition.pbism` không `$schema`, pbism `version: "4.2"`, `.platform` (giữ `logicalId` cũ, tạo UUID nếu chưa có), TMDL tách tệp từ `workspace.tmdlDocuments`, `CustomVisuals/`. Tệp không quản lý (`.pbi/*`, `diagramLayout.json`, `StaticResources/**` không đổi) giữ nguyên; tệp báo cáo bị xoá trong phiên (trang/visual xoá) thì xoá khỏi thư mục. Ghi từng tệp nguyên tử (tạm rồi đổi tên).
- **Không ghi `cache.abf`** (giả định spec); nếu thư mục đã có `cache.abf` cũ thì xoá khi mô hình đổi để Desktop không dùng dữ liệu lệch `[SUY ĐOÁN]`, kiểm ở cổng.
- **Đổi sau cổng T059 (2026-12-08):** ghi `cache.abf` = phần `DataModel` của bản làm việc mỗi lần lưu (thay cho xoá). Lý do: (1) Desktop 2.160 dùng thẳng `cache.abf` do BI Pro ghi khi cache khớp định nghĩa TMDL (T065: Desktop bỏ dữ liệu bảng nào lệch truy vấn hay tên; BI Pro giữ nguyên văn bản biểu thức và tên bảng ngày của TMDL nên khớp, kiểm trên Desktop 2026-12-08); (2) xoá cache làm BI Pro mở lại mất dữ liệu của nguồn không nạp lại được trên Mac (tệp Excel trên Windows). Cache luôn khớp mô hình đã lưu nên không lệch. Bảng 0 dòng lưu được từ T066. Giả định "không tạo cache.abf" của spec được thay bằng quyết định này.

## R11. Cổng thử

- Bộ sinh tệp: mở rộng `PhasePGateTests` (`BIPRO_P_GATE=1`) ghi `build/p-out/gate/`: `cv-bipro.pbix`, `pbip/` (mở golden Desktop, đổi tên trang, lưu), `pbip-nocache/`, `dot4-loaded.pbix` (Load 200/North), `Nhom6_work.pptx`, `CHECKLIST.md`.
- Golden SC-005: trên VM mở `dot4-desktop.pbit` với 200/North, Load, chạy `EVALUATE` từng bảng bằng `build/vm-tools/daxq.ps1` → `docs/phase-p-evidence/vm/dot4-golden/*.tsv`.
- Được điều khiển VM (2026-12-07); dọn thư mục VM sau buổi.

## R12. Mở `.pbit` và tài liệu chưa đặt tên

- **Decision:** `.pbit` mở qua `DocumentGroup` như `.pbix` (UTType `com.microsoft.powerbi.pbit`), `PBIXDocument.Content.pbitTemplate(Data)`. Cửa sổ của mẫu chỉ hiện hộp hỏi tham số. Load → `ModelBuilder` dựng `.pbix` → ghi vào thư mục tài liệu mới bằng `UntitledDocuments.create(data:)` (mở rộng hàm `create` đang ghi `NewDocument.blank()`) → `NSDocumentController.openDocument`, rồi đóng cửa sổ mẫu. Cancel → đóng cửa sổ mẫu.
- **Rationale:** `UntitledDocuments` đã có nghĩa "chưa đặt tên": lần lưu đầu luôn hỏi nơi lưu, không ghi vào bản tạm, bỏ bản tạm sau khi lưu (FR-018), và không vào Recent. Đường cũ (`openPBITPackage`) ghi `.pbix` vào thư mục tạm thường nên ⌘S ghi đè bản tạm.
- **Alternatives:** Mở `.pbit` bằng `NSOpenPanel` riêng ngoài `DocumentGroup` (mất Finder/Recent); dựng `Workspace` trong bộ nhớ không có tệp (mọi luồng lưu đang dựa trên `fileURL`).
