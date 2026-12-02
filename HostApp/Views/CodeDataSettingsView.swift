//
//  CodeDataSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct CodeDataSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        Form {
            Section(L("Source Code")) {
                Toggle(L("Show Line Numbers"), isOn: $model.codePreviewSettings.showsLineNumbers)
                Toggle(L("Wrap Long Lines"), isOn: $model.codePreviewSettings.wrapsLines)

                LabeledContent(L("Font Size")) {
                    HStack(spacing: 10) {
                        Slider(value: $model.codePreviewSettings.fontSize, in: 10...22, step: 1)
                            .labelsHidden()
                            .frame(width: 180)
                        Text("\(Int(model.codePreviewSettings.fontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .trailing)
                    }
                }

                Picker(L("Tab Width"), selection: $model.codePreviewSettings.tabWidth) {
                    ForEach([2, 4, 8], id: \.self) { width in
                        Text("\(width) spaces").tag(width)
                    }
                }
            }

            Section(L("Ignored Code Extensions")) {
                IgnoreExtensionsEditorView(group: .code, placeholder: "e.g. log, txt")
            }

            Section(L("Structured Data")) {
                Toggle(L("Treat First TSV Row as Header"), isOn: $model.dataPreviewSettings.csvFirstRowIsHeader)

                let expandDepthTitle = String(format: L("Default JSON / Plist Expand Depth: %d"), model.dataPreviewSettings.jsonDefaultExpandDepth)
                LabeledContent(expandDepthTitle) {
                    Stepper(expandDepthTitle, value: $model.dataPreviewSettings.jsonDefaultExpandDepth, in: 0...6)
                        .labelsHidden()
                }
            }

            Section(L("Ignored Data Extensions")) {
                IgnoreExtensionsEditorView(group: .data, placeholder: "e.g. plist, db")
            }
        }
        .formStyle(.grouped)
    }
}
