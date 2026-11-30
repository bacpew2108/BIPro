let
    Source = #table(
        type table [A = nullable text, B = nullable text, N = nullable number, Q = nullable number,
                    D = nullable date, T = nullable time, Span = nullable duration, Z = nullable datetimezone],
        {{"a,b,c", "X", 2.5, 2, #date(2024, 12, 31), #time(23, 59, 58.125), #duration(1, 2, 3, 4.5), #datetimezone(2024, 12, 31, 23, 30, 0, -5, -30)},
         {null, "Y", -2.5, 0, #date(2025, 1, 1), #time(0, 0, 0), -#duration(1, 2, 3, 4.5), #datetimezone(2025, 1, 1, 0, 30, 0, 7, 0)},
         {"", null, 0, null, null, null, null, null},
         {"""x,y"",z", "", null, 3, #date(2024, 2, 29), #time(12, 30, 0), #duration(0, 0, 0, 0), null},
         {error "upstream", "Z", error "upstream", 4, error "upstream", error "upstream", error "upstream", error "upstream"}}),
    #"Grouped Rows" = Table.Group(Source, {"B"}, {{"Count", each _, type table [A=nullable text, B=nullable text, N=nullable number, Q=nullable number, D=nullable date, T=nullable time, Span=nullable duration, Z=nullable datetimezone]}}),
    #"Expanded Count" = Table.ExpandTableColumn(#"Grouped Rows", "Count", {"A", "B", "N", "Q", "D", "T", "Span", "Z"}, {"Count.A", "Count.B", "Count.N", "Count.Q", "Count.D", "Count.T", "Count.Span", "Count.Z"})
in
    #"Expanded Count"
