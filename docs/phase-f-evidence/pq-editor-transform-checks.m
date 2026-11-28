let
    Rows = #table(type table [ID=Int64.Type, Category=text, #"Duplicate Match.1"=text], {{1,"A","a"},{2,"B","b"},{3,"A","c"},{4,"C","d"},{5,"D","e"}}),
    WithBlankAndError = #table(type table [Cell=nullable text, Amount=nullable number, Flag=nullable logical], {{null,null,null},{"",null,null},{"",0,null},{"",null,false},{error "bad",null,null}}),
    Duplicates = Table.SelectRows(Table.Group(Rows, {"Category"}, {{"Count", each Table.RowCount(_), Int64.Type}}), each [Count] > 1),
    Code = #table({"Code","Code.1"}, {{"ab","kept"},{"ab3cd4ef5","kept"}}),
    Positions = Table.SplitColumn(#table({"Code"}, {{"ABC|12345"}}), "Code", Splitter.SplitTextByPositions({0,3,4}), {"Code.1","Code.2","Code.3"}),
    Digits = {"0".."9"},
    Lower = each Text.Lower(_) = _ and Text.Upper(_) <> _,
    Upper = each Text.Upper(_) = _ and Text.Lower(_) <> _,
    NonDigits = each not List.Contains(Digits, _),
    DigitParts = let
        SplitText = Splitter.SplitTextByCharacterTransition(NonDigits, Digits),
        SplitInput = Code[#"Code"],
        SplitWidth = List.Max({1} & List.Transform(List.Numbers(0, Table.RowCount(Code)), each try List.Count(SplitText(SplitInput{_})) otherwise 0)),
        ExistingColumns = Table.ColumnNames(Code),
        AvailableNames = List.Select(List.Transform(List.Numbers(1, SplitWidth + List.Count(ExistingColumns)), each "Code." & Text.From(_)), each not List.Contains(ExistingColumns, _)),
        SplitNames = List.Transform(List.Numbers(0, SplitWidth), each AvailableNames{_})
    in
        Table.SplitColumn(Code, "Code", SplitText, SplitNames),
    KeptDuplicates = let
        ExistingColumns = Table.ColumnNames(Rows),
        MatchColumn = List.First(List.Select(List.Transform(List.Numbers(1, List.Count(ExistingColumns) + 1), each "Duplicate Match." & Text.From(_)), each not List.Contains(ExistingColumns, _)))
    in
        Table.RemoveColumns(Table.NestedJoin(Rows, {"Category"}, Duplicates, {"Category"}, MatchColumn, JoinKind.Inner), {MatchColumn}),
    PivotInput = #table({"ID","Attribute","Value"}, {{1,"A",4},{1,"A",5},{1,"B",3},{2,"A",2}}),
    Pivoted = Table.Pivot(PivotInput, {"A","B"}, "Attribute", "Value", List.Sum),
    Unpivoted = Table.UnpivotOtherColumns(Pivoted, {"ID"}, "Attribute", "Value"),
    UnpivotedOnly = Table.Unpivot(Pivoted, {"A"}, "Attribute", "Value"),
    Checks = #table(type table [Test=text, Passed=logical], {
        {"Sort", Table.Sort(Rows, {{"ID", Order.Descending}})[ID] = {5,4,3,2,1}},
        {"Keep last", Table.LastN(Rows,2)[ID] = {4,5}},
        {"Keep range", Table.Range(Rows,2,2)[ID] = {3,4}},
        {"Keep duplicates", KeptDuplicates[ID] = {1,3} and List.Contains(Table.ColumnNames(KeptDuplicates), "Duplicate Match.1")},
        {"Keep errors", Table.RowCount(Table.SelectRowsWithErrors(WithBlankAndError, {"Cell"})) = 1},
        {"Remove last", Table.RemoveLastN(Rows,2)[ID] = {1,2,3}},
        {"Remove alternate", Table.AlternateRows(Rows,1,1,1)[ID] = {1,3,5}},
        {"Remove blank", Table.RowCount(Table.SelectRows(WithBlankAndError, (row) => List.Count(List.Select(Record.FieldNames(row), (field) => try (let value = Record.Field(row, field) in value <> null and value <> "") otherwise true)) > 0)) = 3},
        {"Remove errors", Table.RowCount(Table.RemoveRowsWithErrors(WithBlankAndError, {"Cell"})) = 4},
        {"Split by positions", Table.ToRows(Positions){0} = {"ABC","|","12345"}},
        {"Split non-digit to digit", try Table.ToRows(DigitParts){1} = {"ab","3cd","4ef","5","kept"} otherwise false},
        {"Split digit to non-digit", Splitter.SplitTextByCharacterTransition(Digits, NonDigits)("01AB2CD3") = {"01","AB2","CD3"}},
        {"Split lower to upper", Splitter.SplitTextByCharacterTransition(Lower, Upper)("đỏVàngXanh") = {"đỏ","Vàng","Xanh"}},
        {"Split upper to lower", Splitter.SplitTextByCharacterTransition(Upper, Lower)("AbCd") = {"A","bC","d"}},
        {"Pivot", Pivoted[A] = {9,2} and Pivoted[B] = {3,null}},
        {"Unpivot other/all", Table.RowCount(Unpivoted) = 3 and List.Sum(Unpivoted[Value]) = 14},
        {"Unpivot only", Table.RowCount(UnpivotedOnly) = 2 and List.Contains(Table.ColumnNames(UnpivotedOnly), "B")}
    })
in
    Checks
