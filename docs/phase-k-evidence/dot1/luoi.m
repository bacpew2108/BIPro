let
    Source = #table(
        type table [ID = Int64.Type, Label = nullable text, Qty = nullable number, Day = nullable date, Input = nullable text],
        {
            {1, "Alpha", 0, #date(2025, 1, 1), "1.23456"},
            {2, "alphabet", 1.5, #date(2025, 1, 2), "12.5%"},
            {3, "beta", -2, #date(2025, 2, 1), "13:04:05"},
            {4, "", null, null, "2025-01-02T13:04:05+07:00"},
            {5, null, 1.5, #date(2024, 12, 31), "1.02:03:04"},
            {6, " ", 3, #date(2025, 1, 1), "QQ=="},
            {7, error "bad label", error "bad qty", error "bad day", "oops"},
            {8, "Alpha", 1.5, #date(2025, 1, 2), null}
        }),
    Staged = Table.ReorderColumns(Source, {"ID", "Label", "Qty", "Day", "Input"})
in
    Staged
