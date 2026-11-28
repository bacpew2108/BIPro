let
    Quoted = #table({"A]#(#)(lf)"}, {{"x"}, {null}}),
    Values = #table(
        {"TimeNum", "TimeStamp", "Zone", "DurationNum", "Binary", "Money"},
        {{0.5, #datetime(2025, 1, 2, 13, 4, 5), "2025-01-02T13:04:05",
          -0.5, "QQ==", "922337203685477.5807"}}
    ),
    Typed = Table.TransformColumnTypes(Values,
        {{"TimeNum", type time}, {"TimeStamp", type time}, {"Zone", type datetimezone},
         {"DurationNum", type duration}, {"Binary", type binary}, {"Money", Currency.Type}}, "en-US"),
    Checks = #table(type table [Case = text, Pass = logical], {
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
