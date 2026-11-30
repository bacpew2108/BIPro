import Foundation

extension RibbonCatalog {
    /// Tab **Home** ở Model view (Phase L: gỡ Q&A, Sensitivity, Share đám mây).
    static let modelHome = RibbonTabSpec(
        id: .home,
        title: RibbonTabID.home.title,
        contextual: false,
        groups: [
            reportHome.groups[1], // Data
            reportHome.groups[2], // Queries
            reportModeling.groups[0], // Relationships
            RibbonGroupSpec(
                id: "calculations",
                title: Bilingual(vi: "Tính toán", en: "Calculations"),
                items: [
                    reportModeling.groups[1].items[1], // newMeasure
                    reportModeling.groups[1].items[3], // newColumn
                    reportModeling.groups[1].items[4], // newTable
                    RibbonItemSpec(
                        id: .calculationGroup,
                        title: Bilingual(vi: "Nhóm tính toán", en: "Calculation group"),
                        symbol: "square.stack.3d.down.right",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel },
                            disabledReason: Bilingual(
                                vi: "File không có mô hình dữ liệu để tạo Calculation group",
                                en: "File has no data model to create calculation groups"
                            )
                        )
                    ),
                ]
            ),
            reportModeling.groups[3], // Parameters
            reportModeling.groups[4], // Security
        ]
    )

    /// Tab **Home** ở DAX query view (Phase L: mở Find, Replace, Command palette, Cut/Copy/Paste; gỡ Copilot).
    static let daxHome = RibbonTabSpec(
        id: .home,
        title: RibbonTabID.home.title,
        contextual: false,
        groups: [
            RibbonGroupSpec(
                id: "clipboard",
                title: Bilingual(vi: "Bảng nhớ tạm", en: "Clipboard"),
                items: [
                    RibbonItemSpec(
                        id: .paste,
                        title: Bilingual(vi: "Dán", en: "Paste"),
                        symbol: "doc.on.clipboard",
                        tint: .warning,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .clipboardStack,
                        title: Bilingual(vi: "Bảng nhớ tạm", en: "Clipboard"),
                        symbol: "scissors",
                        kind: .smallStack([
                            RibbonItemSpec(
                                id: .cut,
                                title: Bilingual(vi: "Cắt", en: "Cut"),
                                symbol: "scissors",
                                tint: .neutral,
                                kind: .large,
                                availability: .when(
                                    { $0.hasActiveDAXQuery },
                                    disabledReason: Bilingual(
                                        vi: "Chưa mở tab truy vấn DAX",
                                        en: "No active DAX query tab"
                                    )
                                )
                            ),
                            RibbonItemSpec(
                                id: .copy,
                                title: Bilingual(vi: "Sao chép", en: "Copy"),
                                symbol: "doc.on.doc",
                                tint: .brand,
                                kind: .large,
                                availability: .when(
                                    { $0.hasActiveDAXQuery },
                                    disabledReason: Bilingual(
                                        vi: "Chưa mở tab truy vấn DAX",
                                        en: "No active DAX query tab"
                                    )
                                )
                            ),
                        ]),
                        availability: .always
                    ),
                ]
            ),
            RibbonGroupSpec(
                id: "editing",
                title: Bilingual(vi: "Chỉnh sửa", en: "Editing"),
                items: [
                    RibbonItemSpec(
                        id: .daxFormat,
                        title: Bilingual(vi: "Định dạng", en: "Format"),
                        symbol: "text.alignleft",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .comment,
                        title: Bilingual(vi: "Chú thích", en: "Comment"),
                        symbol: "text.quote",
                        tint: .brand,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .uncomment,
                        title: Bilingual(vi: "Bỏ chú thích", en: "Uncomment"),
                        symbol: "text.badge.minus",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .find,
                        title: Bilingual(vi: "Tìm kiếm", en: "Find"),
                        symbol: "magnifyingglass",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .replace,
                        title: Bilingual(vi: "Thay thế", en: "Replace"),
                        symbol: "arrow.left.arrow.right.square",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasActiveDAXQuery },
                            disabledReason: Bilingual(
                                vi: "Chưa mở tab truy vấn DAX",
                                en: "No active DAX query tab"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .commandPalette,
                        title: Bilingual(vi: "Bảng lệnh", en: "Command palette"),
                        symbol: "command.square",
                        tint: .brand,
                        kind: .large,
                        availability: .always
                    ),
                ]
            ),
        ]
    )

    /// Tab **Home** ở TMDL view (Phase L: mở đầy đủ Cut, Copy, Paste, Format, Find, Replace, Command palette).
    static let tmdlHome = RibbonTabSpec(
        id: .home,
        title: RibbonTabID.home.title,
        contextual: false,
        groups: [
            RibbonGroupSpec(
                id: "clipboard",
                title: Bilingual(vi: "Bảng nhớ tạm", en: "Clipboard"),
                items: [
                    RibbonItemSpec(
                        id: .paste,
                        title: Bilingual(vi: "Dán", en: "Paste"),
                        symbol: "doc.on.clipboard",
                        tint: .warning,
                        kind: .large,
                        availability: .when(
                            { $0.hasTMDLDocument },
                            disabledReason: Bilingual(
                                vi: "Chọn một tài liệu TMDL để dán",
                                en: "Select a TMDL document to paste"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .clipboardStack,
                        title: Bilingual(vi: "Bảng nhớ tạm", en: "Clipboard"),
                        symbol: "scissors",
                        kind: .smallStack([
                            RibbonItemSpec(
                                id: .cut,
                                title: Bilingual(vi: "Cắt", en: "Cut"),
                                symbol: "scissors",
                                tint: .neutral,
                                kind: .large,
                                availability: .when(
                                    { $0.hasTMDLDocument },
                                    disabledReason: Bilingual(
                                        vi: "Chọn một tài liệu TMDL để cắt",
                                        en: "Select a TMDL document to cut"
                                    )
                                )
                            ),
                            RibbonItemSpec(
                                id: .copy,
                                title: Bilingual(vi: "Sao chép", en: "Copy"),
                                symbol: "doc.on.doc",
                                tint: .brand,
                                kind: .large,
                                availability: .when(
                                    { $0.hasTMDLDocument },
                                    disabledReason: Bilingual(
                                        vi: "Chọn một tài liệu TMDL để sao chép",
                                        en: "Select a TMDL document to copy"
                                    )
                                )
                            ),
                        ]),
                        availability: .always
                    ),
                ]
            ),
            RibbonGroupSpec(
                id: "editing",
                title: Bilingual(vi: "Chỉnh sửa", en: "Editing"),
                items: [
                    RibbonItemSpec(
                        id: .tmdlFormat,
                        title: Bilingual(vi: "Định dạng", en: "Format"),
                        symbol: "text.alignleft",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasTMDLDocument },
                            disabledReason: Bilingual(
                                vi: "Chọn một tài liệu TMDL để định dạng",
                                en: "Select a TMDL document to format"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .find,
                        title: Bilingual(vi: "Tìm kiếm", en: "Find"),
                        symbol: "magnifyingglass",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasTMDLDocument },
                            disabledReason: Bilingual(
                                vi: "Chọn một tài liệu TMDL để tìm kiếm",
                                en: "Select a TMDL document to find text"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .replace,
                        title: Bilingual(vi: "Thay thế", en: "Replace"),
                        symbol: "arrow.left.arrow.right.square",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.hasTMDLDocument },
                            disabledReason: Bilingual(
                                vi: "Chọn một tài liệu TMDL để thay thế",
                                en: "Select a TMDL document to replace text"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .commandPalette,
                        title: Bilingual(vi: "Bảng lệnh", en: "Command palette"),
                        symbol: "command.square",
                        tint: .brand,
                        kind: .large,
                        availability: .always
                    ),
                ]
            ),
        ]
    )
}
