let
    Large = Table.FromColumns({List.Numbers(1, 1205)}, type table [ID = Int64.Type]),
    Input = #table(
        {"Fixed","Percent","Time","Zoned","Duration","Binary"},
        {
            {"1.23456", "12.5%", "13:04:05", "2025-01-02T13:04:05+07:00", "1.02:03:04", "QQ=="},
            {"-1.23455", "0.125", "2:45 PM", #datetimezone(2025, 1, 2, 13, 4, 5, -5, -30), "-1.02:03:04", #binary({65, 66})},
            {"oops", "oops", "oops", "oops", "oops", "oops"},
            {null, null, null, null, null, null},
            {error "upstream", error "upstream", error "upstream", error "upstream", error "upstream", error "upstream"}
        }
    ),
    #"Changed Type" = Table.TransformColumnTypes(
        Input, {{"Fixed", Currency.Type}, {"Percent", Percentage.Type}, {"Time", type time},
        {"Zoned", type datetimezone}, {"Duration", type duration}, {"Binary", type binary}}, "en-US"
    ),
    Show = (read as function) as text =>
        let
            result = try read()
        in
            if result[HasError] then result[Error][Reason] & ": " & result[Error][Message]
            else if result[Value] = null then "null"
            else if Value.Is(result[Value], type binary) then Binary.ToText(result[Value], BinaryEncoding.Hex)
            else Text.From(result[Value], "en-US"),
    Columns = Table.ColumnNames(Input),
    Conversions = List.Combine(List.Transform({0..4}, (i) =>
        List.Transform(Columns, (c) => {"Conversion", c, i + 1, Show(() => Record.Field(#"Changed Type"{i}, c))}))),
    Labels = {"Alpha", "alphabet", "", null, error "bad label"},
    Predicates = {
        {"Equals", (v) => v = "Alpha"}, {"Does Not Equal", (v) => v <> "Alpha"},
        {"Begins With", (v) => Text.StartsWith(v, "Al")}, {"Does Not Begin With", (v) => not Text.StartsWith(v, "Al")},
        {"Ends With", (v) => Text.EndsWith(v, "ha")}, {"Does Not End With", (v) => not Text.EndsWith(v, "ha")},
        {"Contains", (v) => Text.Contains(v, "pha")}, {"Does Not Contain", (v) => not Text.Contains(v, "pha")},
        {"Remove Empty", (v) => v <> null and v <> ""}
    },
    TextResults = List.Combine(List.Transform(Predicates, (p) =>
        List.Transform({0..4}, (i) => {"Text", p{0}, i + 1, Show(() => p{1}(Labels{i}))}))),
    Relative = {
        {"Number = 0", () => null = 0}, {"Number <> 0", () => null <> 0},
        {"Number > 0", () => null > 0}, {"Number >= 0", () => null >= 0},
        {"Number < 0", () => null < 0}, {"Number <= 0", () => null <= 0},
        {"Date = DateTime", () => #date(2025, 1, 1) = #datetime(2025, 1, 1, 0, 0, 0)},
        {"Date < DateTime", () => #date(2025, 1, 1) < #datetime(2025, 1, 1, 0, 0, 0)}
    },
    RelativeResults = List.Transform(Relative, (p) => {"Comparison", p{0}, 1, Show(p{1})}),
    Results = #table(type table [Family = text, Operation = text, InputIndex = Int64.Type, Result = text],
        Conversions & TextResults & RelativeResults)
in
    Results
