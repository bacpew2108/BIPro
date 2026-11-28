## Goc (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}})
in
    Source

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_OrderId (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [Order Id] > 1)
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_2024 (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([2024] <> 10))
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_Dot (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [1.5] <> null and [1.5] <> "")
in
    #"Filtered Rows"

dòng: 2 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_USD (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([#"Amount (USD)"] = 100 or [#"Amount (USD)"] = 300))
in
    #"Filtered Rows"

dòng: 2 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_HaiCach (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [A  B] < 3)
in
    #"Filtered Rows"

dòng: 2 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_ChamCuoi (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([#"a."] <> 2))
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_AndOr (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [Order Id] >= 2 and [Order Id] <= 3 or [Lead Source] = "Phone")
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_Time (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([Clock] <> #time(13, 0, 0.125)))
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_TimeEq (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([Clock] = #time(6, 3, 51)))
in
    #"Filtered Rows"

dòng: 1 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_Duration (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([Span] <> #duration(0, -12, 0, 0)))
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_Zone (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each ([Zoned] <> #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)))
in
    #"Filtered Rows"

dòng: 3 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## F_Date (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filtered Rows" = Table.SelectRows(Source, each [Day] > #date(2025, 1, 1))
in
    #"Filtered Rows"

dòng: 2 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## T_FillDown (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Filled Down" = Table.FillDown(Source,{"Clock", "Span", "Zoned"})
in
    #"Filled Down"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## T_Doi (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Changed Type" = Table.TransformColumnTypes(Source,{{"Clock", type datetime}, {"Span", type number}})
in
    #"Changed Type"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## T_Thay (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Replaced Value" = Table.ReplaceValue(Source,#time(6, 3, 51),#time(23, 59, 59),Replacer.ReplaceValue,{"Clock"})
in
    #"Replaced Value"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## T_Nhom (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Grouped Rows" = Table.Group(Source, {"Clock"}, {{"Count", each Table.RowCount(_), Int64.Type}})
in
    #"Grouped Rows"

dòng: 4 · kiểu: Clock=dateTime, Count=integer

## C_Chen (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Reversed Rows" = Table.ReverseRows(Source),
    #"Filtered Rows" = Table.SelectRows(#"Reversed Rows", each ([Lead Source] = "Web"))
in
    #"Filtered Rows"

dòng: 2 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string

## G_NhomDau (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Grouped Rows" = Table.Group(Source, {"Lead Source"}, {{"Tong", each List.Sum([#"Amount (USD)"]), type nullable number}, {"Nho nhat", each List.Min([#"a."])}})
in
    #"Grouped Rows"

dòng: 3 · kiểu: Lead Source=string, Tong=double, Nho nhat=double

## E_ChuDau (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Renamed Columns" = Table.RenameColumns(Source,{{"Lead Source", "Nguồn (A)."}}),
    #"Inserted Length" = Table.AddColumn(#"Renamed Columns", "Do dai", each Text.Length([#"Nguồn (A)."]), Int64.Type)
in
    #"Inserted Length"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Nguồn (A).=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string, Do dai=integer

## E_NgayDau (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Renamed Columns" = Table.RenameColumns(Source,{{"Day", "Ngày..mua"}}),
    #"Inserted Year" = Table.AddColumn(#"Renamed Columns", "Nam", each Date.Year([#"Ngày..mua"]), Int64.Type)
in
    #"Inserted Year"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Ngày..mua=dateTime, Clock=dateTime, Span=double, Zoned=string, Nam=integer

## C_CotTuyY (nạp: true)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Added Custom" = Table.AddColumn(Source, "CC", each [#"a."] + [Order Id])
in
    #"Added Custom"

dòng: 4 · kiểu: Order Id=integer, 2024=integer, 1.5=string, Amount (USD)=integer, A  B=integer, a.=integer, Lead Source=string, Day=dateTime, Clock=dateTime, Span=double, Zoned=string, CC=double

## Loi_O (nạp: true)
let
    Source = #table(type table [ID = Int64.Type, Label = text], {{1, "a"}, {error "bad id", "b"}, {3, error "bad label"}})
in
    Source

dòng: 3 · kiểu: ID=integer, Label=string

## Lead Source (nạp: false)
let
    Source = #table(type table [#"Order Id" = Int64.Type, #"2024" = Int64.Type, #"1.5" = nullable text, #"Amount (USD)" = Int64.Type, #"A  B" = Int64.Type, #"a." = Int64.Type, #"Lead Source" = text, Day = date, Clock = nullable time, Span = nullable duration, Zoned = nullable datetimezone], {{1, 10, "x", 100, 1, 1, "Web", #date(2025, 1, 1), #time(6, 3, 51), #duration(1, 2, 3, 4), #datetimezone(2025, 1, 2, 3, 4, 5, 7, 0)}, {2, 20, "", 200, 2, 2, "Shop", #date(2025, 1, 2), #time(13, 0, 0.125), #duration(0, -12, 0, 0), #datetimezone(2025, 1, 2, 3, 4, 5, 0, 0)}, {3, 30, null, 300, 3, 3, "Web", #date(2025, 2, 1), null, #duration(0, 0, 0, 0.5), null}, {4, 40, "y", 400, 4, 4, "Phone", #date(2024, 12, 31), #time(23, 59, 59), null, #datetimezone(2025, 6, 7, 8, 9, 10, -5, -30)}}),
    #"Lead Source1" = Source{0}[Lead Source]
in
    #"Lead Source1"

