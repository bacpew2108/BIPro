// Phase P Hướng D (P4-01): Hộp thoại hỏi giá trị Power Query Parameters khi mở mẫu `.pbit` và bộ tiêm giá trị vào DataModelSchema.
import Foundation
import PBIXKit
import SwiftUI

public enum PBITParameterInjector {
    /// Tiêm giá trị tham số người dùng nhập vào các biểu thức `IsParameterQuery=true` trong `DataModelSchema` UTF-16LE JSON.
    public static func inject(values: [String: String], into schemaData: Data) -> Data {
        guard !values.isEmpty else { return schemaData }
        let utf8: Data
        let hadBOM: Bool
        if schemaData.count >= 2 && schemaData[0] == 0xFF && schemaData[1] == 0xFE,
           let s = String(data: schemaData.dropFirst(2), encoding: .utf16LittleEndian) {
            utf8 = Data(s.utf8)
            hadBOM = true
        } else if schemaData.count >= 2 && schemaData[1] == 0x00,
                  let s = String(data: schemaData, encoding: .utf16LittleEndian) {
            utf8 = Data(s.utf8)
            hadBOM = false
        } else {
            utf8 = schemaData
            hadBOM = false
        }

        guard var root = try? JSONSerialization.jsonObject(with: utf8) as? [String: Any],
              var model = root["model"] as? [String: Any],
              var expressions = model["expressions"] as? [[String: Any]] else {
            return schemaData
        }

        var changed = false
        for i in expressions.indices {
            guard let name = expressions[i]["name"] as? String,
                  let newValue = values[name] else { continue }
            let rawExpr: String
            if let s = expressions[i]["expression"] as? String {
                rawExpr = s
            } else if let arr = expressions[i]["expression"] as? [String] {
                rawExpr = arr.joined(separator: "\n")
            } else {
                continue
            }
            guard let metaRange = rawExpr.range(of: " meta ") else { continue }
            let metaSuffix = String(rawExpr[metaRange.lowerBound...])
            let literal: String
            if metaSuffix.contains("Type=\"Number\"") || metaSuffix.contains("Type = \"Number\""),
               Double(newValue.trimmingCharacters(in: .whitespaces)) != nil {
                literal = newValue.trimmingCharacters(in: .whitespaces)
            } else {
                let escaped = newValue.replacingOccurrences(of: "\"", with: "\"\"")
                literal = "\"\(escaped)\""
            }
            expressions[i]["expression"] = literal + metaSuffix
            changed = true
        }
        guard changed else { return schemaData }
        model["expressions"] = expressions
        root["model"] = model
        guard let outUTF8 = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) else {
            return schemaData
        }
        let str = String(decoding: outUTF8, as: UTF8.self)
        guard let encoded = str.data(using: .utf16LittleEndian) else { return outUTF8 }
        if hadBOM {
            var withBOM = Data([0xFF, 0xFE])
            withBOM.append(encoded)
            return withBOM
        }
        return encoded
    }
}

struct PBITParameterSheet: View {
    let templateName: String
    let parameters: [PBITParameterSpec]
    let onApply: ([String: String]) -> Void
    let onCancel: () -> Void

    @State private var values: [String: String]

    init(
        templateName: String,
        parameters: [PBITParameterSpec],
        onApply: @escaping ([String: String]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.templateName = templateName
        self.parameters = parameters
        self.onApply = onApply
        self.onCancel = onCancel
        var initial: [String: String] = [:]
        for p in parameters {
            initial[p.name] = p.defaultValue
        }
        _values = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bi("Nhập tham số mẫu — \(templateName)", "Template Parameters — \(templateName)"))
                    .font(DS.Typeface.headlineMedium)
                    .foregroundStyle(DS.Palette.label)
                Text(bi("Cung cấp giá trị cho các tham số Power Query trước khi tạo báo cáo từ tệp .pbit.",
                        "Provide values for the Power Query parameters before loading this .pbit template."))
                    .font(DS.Typeface.bodySmall)
                    .foregroundStyle(DS.Palette.secondaryLabel)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(parameters) { param in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(param.name)
                                .font(DS.Typeface.label)
                                .foregroundStyle(DS.Palette.label)
                            if let desc = param.description, !desc.isEmpty {
                                Text(desc)
                                    .font(DS.Typeface.labelSmall)
                                    .foregroundStyle(DS.Palette.secondaryLabel)
                            }
                            TextField(param.defaultValue, text: Binding(
                                get: { values[param.name] ?? param.defaultValue },
                                set: { values[param.name] = $0 }
                            ))
                            .textFieldStyle(.roundedBorder)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 280)

            HStack {
                Spacer()
                Button(bi("Huỷ", "Cancel")) { onCancel() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(bi("Tải mẫu", "Load")) { onApply(values) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .background(DS.Palette.canvas)
        .axContainerID(AXID.pbitParameterPrompt)
    }
}
