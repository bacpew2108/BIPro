let
    Source = #table(
        type table [ID = Int64.Type, T = nullable time, D = nullable duration, Z = nullable datetimezone, B = nullable binary, S = nullable text],
        {
            {1, #time(13, 0, 0), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0), Binary.FromText("YWI="), "beta"},
            {2, #time(14, 30, 15.5), #duration(0, 1, 0, 0), #datetimezone(2025, 2, 2, 3, 4, 5, -5, -30), Binary.FromText("Y2Q="), "Alpha"},
            {3, #time(0, 0, 0), #duration(-2, -3, -4, -5), #datetimezone(2024, 12, 31, 23, 59, 59, 0, 0), null, "alpha"},
            {4, null, null, null, null, ""},
            {5, error "bad", error "bad", error "bad", error "bad", "_x"},
            {6, #time(13, 0, 0), #duration(0, 0, 0, 0.5), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0), Binary.FromText("YWI="), "Beta"},
            {7, null, null, null, null, "10"},
            {8, null, null, null, null, "9"},
            {9, null, null, null, null, "Ánh"},
            {10, null, null, null, null, " lead"},
            {11, null, null, null, null, "Zed"}
        }),
    Kept = Table.SelectRows(Source, each true),
    Sorted = Table.Sort(Kept, {{"ID", Order.Ascending}})
in
    Sorted
