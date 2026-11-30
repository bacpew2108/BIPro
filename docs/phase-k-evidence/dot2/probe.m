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
    Num = Run("number", {{"add2", each _ + 2}, {"subtract2", each _ - 2}, {"multiply2", each _ * 2},
        {"divide0", each _ / 0}, {"integerDivide2", each Number.IntegerDivide(_, 2)}, {"integerDivide0", each Number.IntegerDivide(_, 0)},
        {"percentOf0", each _ / 0 * 100}, {"mod2", each Number.Mod(_, 2)}, {"mod0", each Number.Mod(_, 0)}, {"percent10", each _ * 0.1},
        {"abs", Number.Abs}, {"power3", each Number.Power(_, 3)}, {"sqrt", Number.Sqrt}, {"exp", Number.Exp},
        {"ln", Number.Ln}, {"log10", Number.Log10}, {"log2", each Number.Log(_, 2)}, {"factorial", Number.Factorial},
        {"sin", Number.Sin}, {"cos", Number.Cos}, {"tan", Number.Tan}, {"asin", Number.Asin}, {"acos", Number.Acos}, {"atan", Number.Atan},
        {"round0", each Number.Round(_, 0)}, {"up0", each Number.RoundUp(_, 0)}, {"down0", each Number.RoundDown(_, 0)},
        {"even", Number.IsEven}, {"odd", Number.IsOdd}, {"sign", Number.Sign}}, Values),
    Stats = Run("list", {{"sum", List.Sum}, {"min", List.Min}, {"max", List.Max}, {"median", List.Median},
        {"average", List.Average}, {"sampleSD", List.StandardDeviation}, {"count", List.Count},
        {"nonNullCount", List.NonNullCount}, {"distinctCount", each List.Count(List.Distinct(_))}, {"product", List.Product}}, ListValues),
    Dates = Run("date", {{"dateOnly", Date.From}, {"yearStart", Date.StartOfYear}, {"yearEnd", Date.EndOfYear},
        {"quarterStart", Date.StartOfQuarter}, {"quarterEnd", Date.EndOfQuarter}, {"weekOfYear", Date.WeekOfYear},
        {"weekOfMonth", Date.WeekOfMonth}, {"weekStart", Date.StartOfWeek}, {"weekEnd", Date.EndOfWeek},
        {"dayOfWeek", Date.DayOfWeek}, {"dayOfYear", Date.DayOfYear}, {"dayStart", Date.StartOfDay}, {"dayEnd", Date.EndOfDay}}, DateValues),
    Times = Run("time", {{"timeOnly", Time.From}, {"hour", Time.Hour}, {"minute", Time.Minute}, {"second", Time.Second}}, TimeValues),
    Spans = Run("duration", {{"days", Duration.Days}, {"hours", Duration.Hours}, {"minutes", Duration.Minutes},
        {"seconds", Duration.Seconds}, {"totalDays", Duration.TotalDays}, {"totalHours", Duration.TotalHours},
        {"totalMinutes", Duration.TotalMinutes}, {"totalSeconds", Duration.TotalSeconds}}, SpanValues),
    Texts = Run("text", {{"prefix", each "pre" & _}, {"suffix", each _ & "end"}, {"json", Json.Document},
        {"xmlTables", Xml.Tables}, {"xmlDocument", Xml.Document}, {"splitCSV", Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv)},
        {"splitNone", Splitter.SplitTextByDelimiter(",", QuoteStyle.None)},
        {"left", Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.Csv, false)},
        {"right", Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.Csv, true)}},
        {{"quoted", """x,y"",z,w"}, {"JSON", "{""a"":1}"}, {"XML", "<r><a>1</a><a>2</a></r>"},
         {"empty", ""}, {"null", null}, {"error", error "upstream"}}),
    Src = #table(type table [A=nullable text, B=nullable text], {{"a,b","x"}, {null,"y"}, {"",null}, {error "upstream","z"}}),
    Tables = Run("table", {{"transpose", Table.Transpose}, {"rows", Table.RowCount}, {"list", each _[A]},
        {"addMerged", each Table.AddColumn(_, "Merged", each Text.Combine({[A], [B]}, ","), type text)},
        {"splitColumns", each Table.SplitColumn(_, "A", Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv), {"A.1","A.2"})},
        {"splitRows", each Table.ExpandListColumn(Table.TransformColumns(_, {{"A", Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv)}}), "A")},
        {"expandedGroup", each Table.ExpandTableColumn(Table.Group(_, {"B"}, {{"Rows", each _}}), "Rows", {"A"}, {"A"})},
        {"mergeComma", each Table.CombineColumns(_, {"A","B"}, Combiner.CombineTextByDelimiter(",", QuoteStyle.None), "Merged")},
        {"index", each Table.AddIndexColumn(_, "Index", 5, -2, Int64.Type)},
        {"allRows", each Table.Group(_, {"B"}, {{"Rows", each _}})}}, {{"source", Src}, {"empty", Table.FirstN(Src, 0)}})
in
    #table(type table [Operation=text, Sample=text, Result=text], List.Combine({Num, Stats, Dates, Times, Spans, Texts, Tables}))
