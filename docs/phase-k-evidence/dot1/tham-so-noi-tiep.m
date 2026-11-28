let
    Source = #table(type table [ID = Int64.Type], {{1}, {2}, {3}, {4}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [ID] >= Qty)
in
    #"Filtered Rows"
