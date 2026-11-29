let
    Source = #table(
        type table [ID = Int64.Type, T = nullable time, D = nullable duration, B = nullable binary, C = nullable binary, S = nullable text],
        {
            {1, #time(13, 0, 0), #duration(0, -2, -30, 0), Binary.FromText("YWI="), Binary.FromText("YWI="), "beta"},
            {2, #time(14, 30, 15.5), #duration(0, 1, 0, 0), Binary.FromText("Y2Q="), null, "Alpha"},
            {3, #time(0, 0, 0), #duration(-2, -3, -4, -5), null, null, "a_b"},
            {4, null, null, null, null, "aa"},
            {5, #time(13, 0, 0), #duration(0, 0, 0, -5), null, null, "AB"},
            {6, #time(9, 15, 0), null, null, null, "[x]"},
            {7, null, null, null, null, "~"},
            {8, null, null, null, null, "é"},
            {9, null, null, null, null, "E"},
            {10, null, null, null, null, "f"},
            {11, null, null, null, null, "_a"},
            {12, null, null, null, null, "Zz"}
        }),
    Kept = Table.SelectRows(Source, each [ID] > 0)
in
    Kept
