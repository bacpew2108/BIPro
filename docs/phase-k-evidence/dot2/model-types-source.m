let
    Source = #table(
        type table [ID = Int64.Type, T = nullable time, Span = nullable duration, Z = nullable datetimezone],
        {{1, #time(13, 0, 0.125), #duration(1, 2, 3, 4.5), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)},
         {2, #time(0, 0, 0), -#duration(0, 12, 0, 0), #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)},
         {3, #time(23, 59, 59), #duration(0, 0, 0, 0.5), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)},
         {4, null, null, null}})
in
    Source
