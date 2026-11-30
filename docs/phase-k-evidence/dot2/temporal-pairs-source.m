let
    Source = #table(
        type table [
            D = nullable date, D2 = nullable date, T = nullable time, T2 = nullable time,
            Span = nullable duration, Span2 = nullable duration, When = nullable datetime
        ],
        {{#date(2024,12,31), #date(2024,12,29), #time(23,59,59), #time(12,0,0), #duration(1,2,3,4), #duration(0,1,0,0), #datetime(2024,12,31,23,59,59)},
         {#date(2025,1,1), null, #time(0,0,0), #time(1,0,0), -#duration(1,2,3,4), #duration(0,0,0,0), #datetime(2025,1,1,0,0,0)},
         {null, #date(2024,1,1), null, null, null, #duration(1,0,0,0), null},
         {error "upstream", #date(2024,1,2), error "upstream", #time(12,0,0), error "upstream", #duration(0,0,0,1), error "upstream"}})
in
    Source
