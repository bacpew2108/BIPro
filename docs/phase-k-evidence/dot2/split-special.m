let
    Source = #table(
        type table [A = nullable text, B = nullable text, DText = nullable text, TText = nullable text, JSON = nullable text, XML = nullable text],
        {{"{""amount"":2}", "<a><b>1</b><b>2</b></a>", "12/31/2024", "1:05:02 PM", "existing", "existing"},
         {"[1,null]", "<a/>", "1/1/2025", "00:00:00", null, null},
         {null, null, null, null, null, null},
         {"broken", "<a", "bad", "bad", null, null}}),
    #"Split Column by Delimiter" = Table.SplitColumn(Source, "A", Splitter.SplitTextByDelimiter("{#(tab)", QuoteStyle.None), {"A.1", "A.2"}),
    #"Changed Type" = Table.TransformColumnTypes(#"Split Column by Delimiter",{{"A.1", type text}, {"A.2", type text}})
in
    #"Changed Type"
