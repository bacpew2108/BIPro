import Foundation

extension RibbonCatalog {
    /// Tab **Modeling** ở Report view — đúng 7 nhóm theo `contracts/ribbon-catalog.md` và `rb_modeling-2x.png`.
    static let reportModeling = RibbonTabSpec(
        id: .modeling,
        title: RibbonTabID.modeling.title,
        contextual: false,
        groups: [
            // 1. Relationships
            RibbonGroupSpec(
                id: "relationships",
                title: Bilingual(vi: "Quan hệ", en: "Relationships"),
                items: [
                    RibbonItemSpec(
                        id: .manageRelationships,
                        title: Bilingual(vi: "Quản lý quan hệ", en: "Manage relationships"),
                        symbol: "point.3.connected.trianglepath.dotted",
                        tint: .brand,
                        kind: .large,
                        availability: .when(
                            { $0.hasModel },
                            disabledReason: Bilingual(
                                vi: "File không có mô hình dữ liệu",
                                en: "File has no data model"
                            )
                        )
                    ),
                ]
            ),

            // 2. Calculations
            RibbonGroupSpec(
                id: "calculations",
                title: Bilingual(vi: "Tính toán", en: "Calculations"),
                items: [
                    RibbonItemSpec(
                        id: .newVisualCalculation,
                        title: Bilingual(vi: "Phép tính visual mới", en: "New visual calculation"),
                        symbol: "function",
                        tint: .neutral,
                        kind: .large,
                        availability: .when(
                            { $0.canEditCanvasNow && $0.visualSelected },
                            disabledReason: Bilingual(
                                vi: "Chọn một visual ở chế độ Sửa để tạo phép tính visual",
                                en: "Select a visual in Edit mode to create a visual calculation"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .newMeasure,
                        title: Bilingual(vi: "Measure mới", en: "New measure"),
                        symbol: "function",
                        tint: .calculation,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel && $0.hasData },
                            disabledReason: Bilingual(
                                vi: "Cần mô hình có dữ liệu ở chế độ Sửa để tạo measure",
                                en: "Requires a data model in Edit mode to create a measure"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .quickMeasure,
                        title: Bilingual(vi: "Measure nhanh", en: "Quick measure"),
                        symbol: "bolt",
                        tint: .calculation,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel && $0.hasBaseMeasures },
                            disabledReason: Bilingual(
                                vi: "Cần ít nhất 1 measure gốc ở chế độ Sửa",
                                en: "Requires at least 1 base measure in Edit mode"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .newColumn,
                        title: Bilingual(vi: "Cột mới", en: "New column"),
                        symbol: "rectangle.split.3x1",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel && $0.tableSelected },
                            disabledReason: Bilingual(
                                vi: "Chọn một bảng ở chế độ Sửa để thêm cột tính toán",
                                en: "Select a table in Edit mode to add a calculated column"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .newTable,
                        title: Bilingual(vi: "Bảng mới", en: "New table"),
                        symbol: "tablecells.badge.ellipsis",
                        tint: .neutral,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel },
                            disabledReason: Bilingual(
                                vi: "Cần mô hình sửa được ở chế độ Sửa để tạo bảng mới",
                                en: "Requires an editable model in Edit mode to add a table"
                            )
                        )
                    ),
                ]
            ),

            // 3. Calendars
            RibbonGroupSpec(
                id: "calendars",
                title: Bilingual(vi: "Lịch", en: "Calendars"),
                items: [
                    RibbonItemSpec(
                        id: .markAsDateTable,
                        title: Bilingual(vi: "Đánh dấu bảng ngày", en: "Mark as date table"),
                        symbol: "calendar",
                        tint: .brand,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel && $0.tableSelected },
                            disabledReason: Bilingual(
                                vi: "Chọn một bảng ở chế độ Sửa để đánh dấu bảng ngày",
                                en: "Select a table in Edit mode to mark as date table"
                            )
                        )
                    ),
                ]
            ),

            // 4. Parameters (Phase L: đã gỡ Page refresh DirectQuery & Q&A đám mây)
            RibbonGroupSpec(
                id: "parameters",
                title: Bilingual(vi: "Tham số", en: "Parameters"),
                items: [
                    RibbonItemSpec(
                        id: .newParameter,
                        title: Bilingual(vi: "Tham số mới", en: "New parameter"),
                        symbol: "slider.horizontal.below.square.filled.and.square",
                        tint: .info,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel },
                            disabledReason: Bilingual(
                                vi: "File không có mô hình dữ liệu để tạo tham số",
                                en: "File has no data model to create parameters"
                            )
                        )
                    ),
                ]
            ),

            // 6. Security
            RibbonGroupSpec(
                id: "security",
                title: Bilingual(vi: "Bảo mật", en: "Security"),
                items: [
                    RibbonItemSpec(
                        id: .manageRoles,
                        title: Bilingual(vi: "Quản lý vai trò", en: "Manage roles"),
                        symbol: "person.badge.shield.checkmark",
                        tint: .security,
                        kind: .large,
                        availability: .when(
                            { $0.canEditModel },
                            disabledReason: Bilingual(
                                vi: "Cần mô hình sửa được ở chế độ Sửa để quản lý vai trò RLS",
                                en: "Requires an editable model in Edit mode to manage RLS roles"
                            )
                        )
                    ),
                    RibbonItemSpec(
                        id: .viewAs,
                        title: Bilingual(vi: "Xem dưới vai trò", en: "View as"),
                        symbol: "person.crop.circle.badge.checkmark",
                        tint: .security,
                        kind: .toggle,
                        availability: .when(
                            { $0.hasModel },
                            disabledReason: Bilingual(
                                vi: "File không có mô hình dữ liệu",
                                en: "File has no data model"
                            )
                        )
                    ),
                ]
            ),
        ]
    )
}
