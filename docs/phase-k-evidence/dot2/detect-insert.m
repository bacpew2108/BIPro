let
    Source = #table(
        {"Digits", "DecimalText", "DateText", "BoolText", "Mixed", "Empty", "NumberValue", "Bad", "JSON", "XML"},
        {{"001", "12.5", "12/31/2024", "true", "1", null, 1, 2, "{""a"":1}", "<r><a>1</a><a>2</a></r>"},
         {"002", "-3.25", "1/1/2025", "false", "two", null, 2, error "upstream", "[1,null]", "<r/>"},
         {null, null, null, null, null, null, 3, 4, null, null},
         {"004", "0", "2/29/2024", "true", "3.5", null, null, null, "broken", "<unclosed>"}}),
    #"Changed Type" = Table.TransformColumnTypes(Source,{{"DateText", type date}}),
    #"Kept First Rows" = Table.FirstN(#"Changed Type", 4)
in
    #"Kept First Rows"
