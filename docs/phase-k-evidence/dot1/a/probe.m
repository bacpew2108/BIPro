let
    Quoted = #table({"A]#(#)(lf)"}, {{"x"}, {null}}),
    Generalized = #table({"Order Id", "FY.Qty_1", "Order-Id"}, {{1, 2, 3}, {4, 5, 6}}),
    Converted = Table.TransformColumnTypes(
        #table(type table [Clock = time, Span = duration], {{#time(12, 0, 0), #duration(-1, -12, 0, 0)}}),
        {{"Clock", type datetime}, {"Span", type number}}),
    Values = #table(
        {"TimeNum", "TimeStamp", "Zone", "DurationNum", "Binary", "Money"},
        {{0.5, #datetime(2025, 1, 2, 13, 4, 5), "2025-01-02T13:04:05",
          -0.5, "QQ==", "922337203685477.5807"}}
    ),
    Typed = Table.TransformColumnTypes(Values,
        {{"TimeNum", type time}, {"TimeStamp", type time}, {"Zone", type datetimezone},
         {"DurationNum", type duration}, {"Binary", type binary}, {"Money", Currency.Type}}, "en-US"),
    Checks = #table(type table [Case = text, Pass = logical], {
        {"Filter với tên có khoảng trắng và dấu chấm", Table.RowCount(Table.SelectRows(Generalized, each [Order Id] <> 1 and [FY.Qty_1] = 5)) = 1},
        {"Drill Down với tên có khoảng trắng và dấu đặc biệt", Generalized[Order Id]{1} = 4 and Generalized{0}[#"Order-Id"] = 3},
        {"Time sang Date/Time", Converted{0}[Clock] = #datetime(1899, 12, 30, 12, 0, 0)},
        {"Duration sang Decimal Number", Converted{0}[Span] = -1.5},
        {"Tên trường có ngoặc và chuỗi escape", Table.RowCount(Table.SelectRows(Quoted, each [#"A]#(#)(lf)"] = "x")) = 1},
        {"And ưu tiên hơn Or", true or false and false},
        {"Null trong And/Or", (null and false) = false and (null or true) = true and (null and true) = null},
        {"Time từ ngày phân số", Typed{0}[TimeNum] = #time(12, 0, 0)},
        {"Time từ DateTime", Typed{0}[TimeStamp] = #time(13, 4, 5)},
        {"DateTimeZone thiếu offset giữ giờ địa phương", DateTimeZone.RemoveZone(Typed{0}[Zone]) = #datetime(2025, 1, 2, 13, 4, 5)},
        {"DateTimeZone so theo thời điểm UTC", #datetimezone(2025, 1, 2, 13, 4, 5, 7, 0) = #datetimezone(2025, 1, 2, 6, 4, 5, 0, 0)},
        {"Duration từ ngày phân số", Typed{0}[DurationNum] = #duration(0, -12, 0, 0)},
        {"Text.From Binary", Text.From(Typed{0}[Binary], "en-US") = "QQ=="},
        {"Fixed decimal tại biên Int64", not (try Typed{0}[Money])[HasError]},
        {"Binary từ chối byte ngoài phạm vi", (try #binary({256}))[HasError]},
        {"DateTimeZone từ chối offset ngoài phạm vi", (try #datetimezone(2025, 1, 2, 13, 4, 5, 15, 0))[HasError]}
    })
in
    Checks
