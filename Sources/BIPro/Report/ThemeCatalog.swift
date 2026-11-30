import Foundation
import PBIXKit
import SwiftUI

/// Chủ đề chuẩn Power BI JSON (nhúng 100% ngoại tuyến, lưu vào `RegisteredResources/<fileName>`).
struct ThemePreset: Identifiable, Hashable, Sendable {
    let id: String
    let fileName: String
    let titleVI: String
    let titleEN: String
    let swatches: [String]
    let background: String
    let foreground: String
    let tableAccent: String
    let good: String
    let neutral: String
    let bad: String

    @MainActor
    var localizedTitle: String { bi(titleVI, titleEN) }

    var jsonData: Data {
        let obj: [String: Any] = [
            "name": id,
            "dataColors": swatches,
            "background": background,
            "foreground": foreground,
            "tableAccent": tableAccent,
            "good": good,
            "neutral": neutral,
            "bad": bad,
        ]
        return (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data()
    }
}

/// Một chủ đề cục bộ do người dùng lưu trong `~/Library/Application Support/BIPro/Themes/`.
struct LocalSavedTheme: Identifiable, Hashable, Sendable {
    let id: String
    let fileName: String
    let displayName: String
    let url: URL
    let swatches: [String]
    let background: String
    let foreground: String
    let data: Data
}

/// Kho lưu trữ chủ đề cục bộ ("My Themes") — không dùng mạng, lưu tệp `.json` chuẩn Power BI.
enum LocalThemeStore {
    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("BIPro/Themes", isDirectory: true)
    }

    static func list(in directory: URL = defaultDirectory) -> [LocalSavedTheme] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            .compactMap { url -> LocalSavedTheme? in
                guard let data = try? Data(contentsOf: url),
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    return nil
                }
                let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let display = (name?.isEmpty == false ? name! : url.deletingPathExtension().lastPathComponent)
                let swatches = (obj["dataColors"] as? [String]) ?? ThemeCatalog.presets[0].swatches
                let bg = (obj["background"] as? String) ?? "#FFFFFF"
                let fg = (obj["foreground"] as? String) ?? "#252423"
                return LocalSavedTheme(
                    id: url.lastPathComponent,
                    fileName: url.lastPathComponent,
                    displayName: display,
                    url: url,
                    swatches: swatches,
                    background: bg,
                    foreground: fg,
                    data: data
                )
            }
    }

    @discardableResult
    static func save(name: String, data: Data, in directory: URL = defaultDirectory) throws -> LocalSavedTheme {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safe = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let stem = safe.isEmpty ? "CustomTheme" : (safe.hasSuffix(".json") ? String(safe.dropLast(5)) : safe)
        let fileName = "\(stem).json"
        let url = directory.appendingPathComponent(fileName)
        try data.write(to: url, options: .atomic)
        if let found = list(in: directory).first(where: { $0.fileName == fileName }) {
            return found
        }
        return LocalSavedTheme(
            id: fileName, fileName: fileName, displayName: stem, url: url,
            swatches: ThemeCatalog.presets[0].swatches, background: "#FFFFFF", foreground: "#252423", data: data
        )
    }

    static func delete(fileName: String, in directory: URL = defaultDirectory) throws {
        let url = directory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}

enum ThemeCatalog {
    /// 16 chủ đề dựng sẵn đồng bộ với bộ chủ đề của Power BI Desktop (Phase L Đợt 2).
    static let presets: [ThemePreset] = [
        ThemePreset(
            id: "BIPro_Default", fileName: "BIPro_Default.json",
            titleVI: "Mặc định Power BI", titleEN: "Power BI Default",
            swatches: ["#118DFF", "#12239E", "#E66C37", "#6B007B", "#E044A7", "#744EC2", "#D9B300", "#D64550"],
            background: "#FFFFFF", foreground: "#252423", tableAccent: "#118DFF",
            good: "#1AAB40", neutral: "#D9B300", bad: "#D64554"
        ),
        ThemePreset(
            id: "BIPro_Executive", fileName: "BIPro_Executive.json",
            titleVI: "Điều hành (Executive)", titleEN: "Executive",
            swatches: ["#3B5998", "#2B947E", "#D97724", "#7D4E9F", "#C24641", "#5E7E9C", "#A0A832", "#4B5563"],
            background: "#FFFFFF", foreground: "#1F2937", tableAccent: "#3B5998",
            good: "#2B947E", neutral: "#D97724", bad: "#C24641"
        ),
        ThemePreset(
            id: "BIPro_CityPark", fileName: "BIPro_CityPark.json",
            titleVI: "Công viên xanh (City Park)", titleEN: "City Park",
            swatches: ["#2F6F4E", "#6CA965", "#E2B144", "#3E7CB1", "#D96B43", "#7F9C8D", "#9B6B9E", "#4A5568"],
            background: "#FAF9F5", foreground: "#1D2D24", tableAccent: "#2F6F4E",
            good: "#2F6F4E", neutral: "#E2B144", bad: "#D96B43"
        ),
        ThemePreset(
            id: "BIPro_Classic", fileName: "BIPro_Classic.json",
            titleVI: "Cổ điển (Classic)", titleEN: "Classic",
            swatches: ["#01B8AA", "#374649", "#FD625E", "#F2C80F", "#5F6B6D", "#8AD4EB", "#FE9666", "#A66999"],
            background: "#FFFFFF", foreground: "#252423", tableAccent: "#01B8AA",
            good: "#01B8AA", neutral: "#F2C80F", bad: "#FD625E"
        ),
        ThemePreset(
            id: "BIPro_HighContrast", fileName: "BIPro_HighContrast.json",
            titleVI: "Tương phản cao", titleEN: "High Contrast",
            swatches: ["#005FCC", "#D62728", "#008744", "#E67E00", "#7B1FA2", "#00838F", "#5D4037", "#111111"],
            background: "#FFFFFF", foreground: "#000000", tableAccent: "#005FCC",
            good: "#008744", neutral: "#E67E00", bad: "#D62728"
        ),
        ThemePreset(
            id: "BIPro_Native", fileName: "BIPro_Native.json",
            titleVI: "BI Pro macOS", titleEN: "BI Pro macOS",
            swatches: ["#0A84FF", "#30D158", "#FF9F0A", "#BF5AF2", "#FF453A", "#64D2FF", "#FFD60A", "#AC8E68"],
            background: "#FFFFFF", foreground: "#1C1C1E", tableAccent: "#0A84FF",
            good: "#30D158", neutral: "#FF9F0A", bad: "#FF453A"
        ),
        ThemePreset(
            id: "BIPro_Classroom", fileName: "BIPro_Classroom.json",
            titleVI: "Lớp học (Classroom)", titleEN: "Classroom",
            swatches: ["#3B5B92", "#C94C4C", "#5B8C5A", "#D9A441", "#7D5BA6", "#4A90A4", "#C97B63", "#5F6C7B"],
            background: "#FCFBF7", foreground: "#22262A", tableAccent: "#3B5B92",
            good: "#5B8C5A", neutral: "#D9A441", bad: "#C94C4C"
        ),
        ThemePreset(
            id: "BIPro_ColorblindSafe", fileName: "BIPro_ColorblindSafe.json",
            titleVI: "An toàn mù màu", titleEN: "Colorblind Safe",
            swatches: ["#0072B2", "#E69F00", "#009E73", "#CC79A7", "#56B4E9", "#D55E00", "#F0E442", "#4D4D4D"],
            background: "#FFFFFF", foreground: "#1A1A1A", tableAccent: "#0072B2",
            good: "#009E73", neutral: "#E69F00", bad: "#D55E00"
        ),
        ThemePreset(
            id: "BIPro_Electric", fileName: "BIPro_Electric.json",
            titleVI: "Năng lượng (Electric)", titleEN: "Electric",
            swatches: ["#00A8E8", "#FF006E", "#8338EC", "#FFBE0B", "#3A86FF", "#06D6A0", "#FB5607", "#118AB2"],
            background: "#FFFFFF", foreground: "#18181B", tableAccent: "#00A8E8",
            good: "#06D6A0", neutral: "#FFBE0B", bad: "#FF006E"
        ),
        ThemePreset(
            id: "BIPro_Solar", fileName: "BIPro_Solar.json",
            titleVI: "Mặt trời (Solar)", titleEN: "Solar",
            swatches: ["#D95F02", "#E6AB02", "#66A61E", "#1B9E77", "#7570B3", "#E7298A", "#A6761D", "#666666"],
            background: "#FFFDF7", foreground: "#2C261F", tableAccent: "#D95F02",
            good: "#66A61E", neutral: "#E6AB02", bad: "#D95F02"
        ),
        ThemePreset(
            id: "BIPro_Storm", fileName: "BIPro_Storm.json",
            titleVI: "Bão biển (Storm)", titleEN: "Storm",
            swatches: ["#2B4162", "#385F71", "#5E8C61", "#D7B377", "#8F754F", "#4A6FA5", "#6B7280", "#9CA3AF"],
            background: "#F5F7FA", foreground: "#1E293B", tableAccent: "#2B4162",
            good: "#5E8C61", neutral: "#D7B377", bad: "#B91C1C"
        ),
        ThemePreset(
            id: "BIPro_Temperature", fileName: "BIPro_Temperature.json",
            titleVI: "Nhiệt độ (Temperature)", titleEN: "Temperature",
            swatches: ["#2166AC", "#4393C3", "#92C5DE", "#F4A582", "#D6604D", "#B2182B", "#67A9CF", "#EF8A62"],
            background: "#FFFFFF", foreground: "#1F2933", tableAccent: "#2166AC",
            good: "#2166AC", neutral: "#F4A582", bad: "#B2182B"
        ),
        ThemePreset(
            id: "BIPro_Twilight", fileName: "BIPro_Twilight.json",
            titleVI: "Hoàng hôn (Twilight)", titleEN: "Twilight",
            swatches: ["#4A4E69", "#9A8C98", "#C9ADA7", "#6D597A", "#B56576", "#E56B6F", "#EAAC8B", "#355070"],
            background: "#FAF8FA", foreground: "#22223B", tableAccent: "#4A4E69",
            good: "#355070", neutral: "#EAAC8B", bad: "#E56B6F"
        ),
        ThemePreset(
            id: "BIPro_Frontier", fileName: "BIPro_Frontier.json",
            titleVI: "Biên giới (Frontier)", titleEN: "Frontier",
            swatches: ["#006D77", "#83C5BE", "#E29578", "#264653", "#2A9D8F", "#E9C46A", "#F4A261", "#E76F51"],
            background: "#FFFFFF", foreground: "#1D3557", tableAccent: "#006D77",
            good: "#2A9D8F", neutral: "#E9C46A", bad: "#E76F51"
        ),
        ThemePreset(
            id: "BIPro_Tidal", fileName: "BIPro_Tidal.json",
            titleVI: "Thuỷ triều (Tidal)", titleEN: "Tidal",
            swatches: ["#0077B6", "#00B4D8", "#48CAE4", "#023E8A", "#90E0EF", "#0096C7", "#5E60CE", "#64DFDF"],
            background: "#F7FBFF", foreground: "#03045E", tableAccent: "#0077B6",
            good: "#00B4D8", neutral: "#90E0EF", bad: "#D90429"
        ),
        ThemePreset(
            id: "BIPro_Innovate", fileName: "BIPro_Innovate.json",
            titleVI: "Sáng tạo tối (Innovate)", titleEN: "Innovate",
            swatches: ["#38BDF8", "#34D399", "#FBBF24", "#A78BFA", "#FB7185", "#22D3EE", "#F97316", "#818CF8"],
            background: "#1E222A", foreground: "#F3F4F6", tableAccent: "#38BDF8",
            good: "#34D399", neutral: "#FBBF24", bad: "#FB7185"
        ),
    ]

    /// Kiểm tra tệp JSON chủ đề Power BI có hợp lệ không (phải là JSON object chứa `name` hoặc `dataColors`).
    @MainActor
    static func validateThemeJSON(_ data: Data) -> String? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return bi("Tệp không phải JSON hợp lệ.", "File is not valid JSON.")
        }
        let hasColors = (obj["dataColors"] as? [String])?.isEmpty == false
        let hasName = (obj["name"] as? String)?.isEmpty == false
        guard hasColors || hasName else {
            return bi("Tệp JSON chủ đề cần có ít nhất 'name' hoặc 'dataColors'.", "Theme JSON must contain at least 'name' or 'dataColors'.")
        }
        return nil
    }
}
