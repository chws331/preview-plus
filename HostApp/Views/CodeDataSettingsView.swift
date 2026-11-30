//
//  CodeDataSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct CodeDataSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L("Code & Data"))
                .font(.title2.bold())

            Form {
                LabeledContent(columnLabel("Source Code")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(L("Show Line Numbers"), isOn: $model.codePreviewSettings.showsLineNumbers)
                        Toggle(L("Wrap Long Lines"), isOn: $model.codePreviewSettings.wrapsLines)

                        HStack(spacing: 12) {
                            Text(L("Font Size"))
                            Slider(value: $model.codePreviewSettings.fontSize, in: 10...22, step: 1)
                                .frame(width: 160)
                            Text("\(Int(model.codePreviewSettings.fontSize)) pt")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        Picker(L("Tab Width"), selection: $model.codePreviewSettings.tabWidth) {
                            ForEach([2, 4, 8], id: \.self) { width in
                                Text("\(width) spaces").tag(width)
                            }
                        }
                        .frame(width: 220)
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Ignored Code Extensions")) {
                    IgnoreExtensionsEditorView(group: .code, placeholder: "e.g. log, txt")
                }
                .settingsGroupGap()

                Divider()
                    .padding(.vertical, 6)

                LabeledContent(columnLabel("Structured Data")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(L("Treat First CSV/TSV Row as Header"), isOn: $model.dataPreviewSettings.csvFirstRowIsHeader)

                        Stepper(value: $model.dataPreviewSettings.jsonDefaultExpandDepth, in: 0...6) {
                            Text(String(format: L("Default JSON / Plist Expand Depth: %d"), model.dataPreviewSettings.jsonDefaultExpandDepth))
                        }
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Ignored Data Extensions")) {
                    IgnoreExtensionsEditorView(group: .data, placeholder: "e.g. plist, db")
                }
            }
            .formStyle(.columns)
        }
    }
}
