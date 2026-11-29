let
    Today = DateTime.Date(DateTime.LocalNow()),
    TodayText = Date.ToText(Today, [Format = "yyyy-MM-dd"]),
    Try = (name, g) => let r = try g() in {name, if r[HasError] then "error " & r[Error][Reason] & ": " & r[Error][Message] else if r[Value] = null then "null" else Text.From(r[Value], "en-US")},
    Edge = #datetimezone(2026, 3, 31, 23, 30, 0, -12, 0),
    Result = #table({"Case", "Result"}, {
        Try("date prev 24 hours", () => DateTime.IsInPreviousNHours(Today, 24)),
        Try("datetime midnight prev 24 hours", () => DateTime.IsInPreviousNHours(Today & #time(0, 0, 0), 24)),
        Try("today as text", () => Date.IsInCurrentDay(TodayText)),
        Try("number", () => Date.IsInCurrentDay(46000)),
        Try("time", () => Date.IsInCurrentDay(#time(1, 0, 0))),
        Try("month of text", () => Date.Month("2026-03-01")),
        Try("month edge zone", () => Date.Month(Edge)),
        Try("quarter edge zone", () => Date.QuarterOfYear(Edge)),
        Try("quarter null", () => Date.QuarterOfYear(null)),
        Try("N huge", () => Date.IsInNextNDays(Date.AddDays(Today, 1), 100000000)),
        Try("N whole decimal", () => Date.IsInNextNDays(Date.AddDays(Today, 1), 2.0)),
        Try("min of zones", () => DateTimeZone.ToText(List.Min({#datetimezone(2026, 1, 1, 5, 0, 0, 7, 0), #datetimezone(2026, 1, 1, 0, 0, 0, 0, 0), null}), [Format = "HH:mm zzz"])),
        Try("equal instants", () => #datetimezone(2026, 1, 1, 7, 0, 0, 7, 0) = #datetimezone(2026, 1, 1, 0, 0, 0, 0, 0)),
        Try("ytd tomorrow", () => Date.IsInYearToDate(Date.AddDays(Today, 1))),
        Try("culture", () => Culture.Current),
        Try("week day name", () => Date.DayOfWeek(Today))
    })
in
    Result
