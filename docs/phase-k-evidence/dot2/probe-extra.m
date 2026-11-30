let
    // Each result is rendered inside Power Query, before conversion to model columns.
    Kind = (x) => if x = null then "null" else if x is number then "number"
        else if x is datetimezone then "datetimezone" else if x is datetime then "datetime"
        else if x is date then "date" else if x is time then "time"
        else if x is duration then "duration" else if x is logical then "logical"
        else if x is text then "text" else if x is list then "list"
        else if x is record then "record" else if x is table then "table" else "other",
    Render = (x) => if x = null then "null" else if x is table then "table(" & @Render(Table.ColumnNames(x)) & ") " & @Render(Table.ToRows(x))
        else if x is record then "record(" & @Render(Record.FieldNames(x)) & ") " & @Render(Record.ToList(x))
        else if x is list then "{" & Text.Combine(List.Transform(x, each @Safe(() => _)), ", ") & "}"
        else if x is text then "text:" & Text.FromBinary(Json.FromValue(x), TextEncoding.Utf8)
        else Kind(x) & ":" & Text.From(x, "en-US"),
    Safe = (f as function) => let r = try Render(f()) in
        if r[HasError] then r[Error][Reason] & ": " & r[Error][Message] else r[Value],
    Values = {{"+2.5", 2.5}, {"-2.5", -2.5}, {"zero", 0}, {"null", null}, {"error", error "upstream"}},
    ListValues = {{"mixed", {2, null, -2, 2}}, {"empty", {}}, {"one", {2}}, {"null", {null}}, {"error", {1, error "upstream"}}},
    DateValues = {{"sunday", #date(2023,1,1)}, {"yearEnd", #date(2024,12,31)}, {"leap", #date(2024,2,29)},
        {"zone", #datetimezone(2025,1,1,0,30,0,7,0)}, {"null", null}, {"error", error "upstream"}},
    TimeValues = {{"fraction", #time(23,59,58.125)}, {"datetime", #datetime(2025,1,1,0,30,1.5)}, {"null", null}, {"error", error "upstream"}},
    SpanValues = {{"positive", #duration(1,2,3,4.5)}, {"negative", -#duration(1,2,3,4.5)}, {"zero", #duration(0,0,0,0)}, {"null", null}, {"error", error "upstream"}},
    Run = (prefix, ops, samples) => List.Combine(List.Transform(ops, (op) => List.Transform(samples, (s) =>
        {prefix & "/" & op{0}, s{0}, Safe(() => op{1}(s{1}))}))),
    Cases = #table(type table [A=nullable text,B=text], {{"a,b,c","r1"},{null,"r2"},{"","r3"},{"""x,y"",z","r5"}}),
    SplitRows = Table.ExpandListColumn(Table.TransformColumns(Cases, {{"A",
        Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv),
        let itemType = (type nullable text) meta [Serialized.Text = true] in type {itemType}}}), "A"),
    SplitRowValues = List.Transform(Table.ToRecords(SplitRows), (r) => {"split/serialized-rows", r[B], Safe(() => r[A])}),
    TextOps = Run("text", {
        {"leftNoQuote", Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.None, false)},
        {"rightNoQuote", Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.None, true)},
        {"custom", Splitter.SplitTextByDelimiter("::", QuoteStyle.None)},
        {"quotedLineBreak", Splitter.SplitTextByDelimiter("#(lf)", QuoteStyle.Csv)}},
        {{"quoted", """x,y"",z,w"}, {"empty", ""}, {"null", null}, {"error", error "upstream"}, {"custom", "x::y::z"}, {"linebreak", "x#(lf)y"}}),
    DistinctCount = Run("list", {{"nonNullDistinct", each List.NonNullCount(List.Distinct(_))}}, ListValues),
    TimeOps = Run("time", {{"hourStart", Time.StartOfHour}, {"hourEnd", Time.EndOfHour}}, TimeValues),
    DatesExtra = Run("date", {{"daysInMonth", Date.DaysInMonth}}, DateValues),
    DurationExtra = Run("duration", {{"totalYears", each Duration.TotalDays(_) / 365}, {"multiply2", each _ * 2},
        {"divide2", each _ / 2}, {"divide0", each _ / 0}}, SpanValues)
in
    #table(type table [Operation=text, Sample=text, Result=text], List.Combine({SplitRowValues, TextOps, DistinctCount, TimeOps, DatesExtra, DurationExtra}))
