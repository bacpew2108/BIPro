let
    Source = #table(type table [I = Int64.Type, N = number, M = Currency.Type, S = text], {{1, 1, 1, "a"}, {2, 2.5, 2, "b"}, {null, null, null, "c"}, {3, 3, 3, "a"}})
in
    Source
