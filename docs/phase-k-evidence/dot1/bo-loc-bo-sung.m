let
    Large = Table.FromColumns(
        {List.Numbers(1, 1205), List.Repeat({"Alpha"}, 1000) & List.Repeat({"beta"}, 205)},
        type table [ID = Int64.Type, Label = text]
    ),
    Source = #table(
        type table [ID = Int64.Type, Label = nullable text, Qty = nullable number, Day = nullable date],
        {
            {1, "Alpha", 0, #date(2025, 1, 1)},
            {2, "alphabet", 1.5, #date(2025, 1, 2)},
            {3, "beta", -2, #date(2025, 2, 1)},
            {4, "", null, null},
            {5, null, 1.5, #date(2024, 12, 31)},
            {6, " ", 3, #date(2025, 1, 1)},
            {7, "gamma", 0, #date(2025, 2, 1)},
            {8, "Delta", 1.5, #date(2025, 1, 2)},
            {9, "Echo", -1, #date(2025, 1, 5)}
        }
    )
in
    Source
