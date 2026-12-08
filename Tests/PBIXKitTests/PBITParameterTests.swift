import Foundation
import Testing
@testable import PBIXKit

/// T047, T048, T054 (specs/022, QUAN-SAT §3): tham số Power Query của mẫu `.pbit` do Desktop 2.160 lưu.
@Suite("Phase P2 — Tham số .pbit")
struct PBITParameterTests {
    private func dot4() throws -> PBITPackage {
        _ = try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT)
        return try PBITReader.read(pbitURL: PhaseP2Fixtures.dot4PBIT)
    }

    @Test("dot4: thứ tự, kiểu, danh sách, mặc định lấy từ DefaultValue; không có mặc định thì nil, không phải \"null\"")
    func readsDesktopParameters() throws {
        let params = try dot4().parameters
        #expect(params.map(\.name) == ["pMinAmount", "pRegion"])

        let min = params[0]
        #expect(min.type == .number)
        #expect(min.defaultValue == "100")
        #expect(min.allowedValues == ["50", "100", "200"])
        #expect(min.isRequired)
        #expect(min.description == "Minimum order threshold")

        let region = params[1]
        #expect(region.type == .text)
        #expect(region.defaultValue == nil)
        #expect(region.allowedValues == nil)
        #expect(region.isRequired)
        #expect(region.description == "Target region filter")
    }

    @Test("Bản ghi meta: văn bản có ngoặc kép, ngày, logic, danh sách văn bản")
    func parsesMetaRecord() throws {
        let spec = try #require(PBITParameterSpec.parse(
            name: "p", description: nil,
            expression: #""a ""b"" c" meta [IsParameterQuery=true, List={"x, y", "z"}, DefaultValue="a ""b"" c", Type="Text", IsParameterQueryRequired=false]"#))
        #expect(spec.type == .text)
        #expect(spec.allowedValues == ["x, y", "z"])
        #expect(spec.defaultValue == #"a "b" c"#)
        #expect(!spec.isRequired)

        let date = try #require(PBITParameterSpec.parse(
            name: "d", description: nil, expression: "#date(2026, 1, 5) meta [IsParameterQuery=true, DefaultValue=#date(2026, 1, 5), Type=\"Date\", IsParameterQueryRequired=true]"))
        #expect(date.type == .date)
        #expect(date.defaultValue == "2026-01-05")

        let flag = try #require(PBITParameterSpec.parse(
            name: "f", description: nil, expression: "true meta [IsParameterQuery=true, Type=\"Logical\", IsParameterQueryRequired=true]"))
        #expect(flag.type == .logical)
        // Không có DefaultValue: dùng giá trị hiện tại khi nó không phải null (mẫu do BI Pro cũ xuất) `[SUY ĐOÁN]`.
        #expect(flag.defaultValue == "true")

        #expect(PBITParameterSpec.parse(name: "q", description: nil, expression: "let x = 1 in x") == nil)
    }

    @Test("Tiêm giá trị: literal đúng kiểu, giữ nguyên phần meta")
    func injectsTypedLiterals() throws {
        let pkg = try dot4()
        let out = try PBITParameterInjector.inject(values: ["pMinAmount": "200", "pRegion": #"North "A""#],
                                                   specs: pkg.parameters, into: pkg.dataModelSchemaJSON)
        let expressions = try Self.expressions(out)
        #expect(expressions["pMinAmount"] == #"200 meta [IsParameterQuery=true, List={50, 100, 200}, DefaultValue=100, Type="Number", IsParameterQueryRequired=true]"#)
        #expect(expressions["pRegion"] == #""North ""A""" meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=true]"#)

        #expect(PBITParameterInjector.literal("1.5", type: .number) == "1.5")
        #expect(PBITParameterInjector.literal("2026-12-07", type: .date) == "#date(2026, 12, 7)")
        #expect(PBITParameterInjector.literal("2026-12-07 08:05:09", type: .dateTime) == "#datetime(2026, 12, 7, 8, 5, 9)")
        #expect(PBITParameterInjector.literal("TRUE", type: .logical) == "true")
        #expect(PBITParameterInjector.literal("abc", type: .number) == nil)
        #expect(PBITParameterInjector.literal("2026-13-01", type: .date) == nil)
    }

    @Test("Ngày giờ: hiện mặc định không thừa ngoặc, tiêm lại giữ giây; giờ sai bị từ chối thay vì bỏ phần lỗi")
    func dateTimeRoundTrip() throws {
        let spec = try #require(PBITParameterSpec.parse(name: "p", description: nil,
            expression: #"#datetime(2024, 1, 1, 12, 30, 45) meta [IsParameterQuery=true, Type="DateTime", IsParameterQueryRequired=true]"#))
        #expect(spec.defaultValue == "2024-01-01 12:30:45")
        #expect(PBITParameterInjector.literal(spec.defaultValue!, type: .dateTime) == "#datetime(2024, 1, 1, 12, 30, 45)")
        #expect(PBITParameterInjector.literal("2024-01-01 12:ab:30", type: .dateTime) == nil)
        #expect(PBITParameterInjector.literal("12:30:4x", type: .time) == nil)
        #expect(PBITParameterInjector.literal("2024-01-x1", type: .date) == nil)
    }

    @Test("DateTimeZone: mặc định hiện kèm múi giờ, Load không sửa vẫn hợp lệ và tiêm #datetimezone")
    func dateTimeZoneRoundTrip() throws {
        let spec = try #require(PBITParameterSpec.parse(name: "p", description: nil,
            expression: #"#datetimezone(2024, 1, 1, 0, 0, 0, 7, 0) meta [IsParameterQuery=true, Type="DateTimeZone", IsParameterQueryRequired=true]"#))
        #expect(spec.defaultValue == "2024-01-01 00:00:00 +07:00")
        #expect(PBITParameterInjector.literal(spec.defaultValue!, type: .dateTimeZone) == "#datetimezone(2024, 1, 1, 0, 0, 0, 7, 0)")
        #expect(PBITParameterInjector.literal("2024-06-30 23:15:00 -05:30", type: .dateTimeZone) == "#datetimezone(2024, 6, 30, 23, 15, 0, -5, -30)")
        #expect(PBITParameterInjector.literal("2024-06-30 23:15:00", type: .dateTimeZone) == "#datetimezone(2024, 6, 30, 23, 15, 0, 0, 0)")
    }

    @Test("Bắt buộc mà trống, hoặc sai kiểu: lỗi chỉ đúng tên tham số")
    func rejectsMissingOrInvalidValues() throws {
        let pkg = try dot4()
        #expect(throws: PBITParameterError.missing("pRegion")) {
            try PBITParameterInjector.inject(values: ["pMinAmount": "100", "pRegion": "  "], specs: pkg.parameters, into: pkg.dataModelSchemaJSON)
        }
        #expect(throws: PBITParameterError.invalid("pMinAmount", type: .number)) {
            try PBITParameterInjector.inject(values: ["pMinAmount": "nhiều", "pRegion": "North"], specs: pkg.parameters, into: pkg.dataModelSchemaJSON)
        }
    }

    static func expressions(_ schema: Data) throws -> [String: String] {
        let text = schema.count > 1 && schema[1] == 0 ? String(data: schema, encoding: .utf16LittleEndian) ?? "" : String(decoding: schema, as: UTF8.self)
        let root = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        let model = try #require(root["model"] as? [String: Any])
        var out: [String: String] = [:]
        for e in model["expressions"] as? [[String: Any]] ?? [] {
            let value = (e["expression"] as? String) ?? (e["expression"] as? [String])?.joined(separator: "\n")
            out[e["name"] as? String ?? ""] = value
        }
        return out
    }
}
