let
    Source = #table(
        {"Digits", "DecimalText", "DateText", "BoolText", "Mixed", "Empty", "NumberValue", "Bad", "JSON", "XML"},
        {{"001", "12.5", "12/31/2024", "true", "1", null, 1, 2, "{""a"":1}", "<r><a>1</a><a>2</a></r>"},
         {"002", "-3.25", "1/1/2025", "false", "two", null, 2, error "upstream", "[1,null]", "<r/>"},
         {null, null, null, null, null, null, 3, 4, null, null},
         {"004", "0", "2/29/2024", "true", "3.5", null, null, null, "broken", "<unclosed>"}}),
    #"Kept First Rows" = Table.FirstN(Source, 4),
    #"Changed Type" = Table.TransformColumnTypes(#"Kept First Rows",{{"Digits", Int64.Type}, {"DecimalText", type number}, {"DateText", type date}, {"BoolText", type logical}, {"Mixed", type text}, {"Empty", type any}, {"NumberValue", Int64.Type}}),
    #"Renamed Columns" = Table.RenameColumns(#"Changed Type",{{"Digits", "cqde"}})
in
    #"Renamed Columns"
