//
//  CodeSettingsView.swift
//  PreviewPlus
//
//  Source Code Quick Look settings.
//

import PreviewCore
import SwiftUI

struct CodeSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        Form {
            Section(L("Source Code")) {
                Toggle(L("Show Line Numbers"), isOn: $model.codePreviewSettings.showsLineNumbers)
                Toggle(L("Wrap Long Lines"), isOn: $model.codePreviewSettings.wrapsLines)

                SettingsSliderRow(
                    title: L("Font Size"),
                    value: $model.codePreviewSettings.fontSize,
                    range: 10...24,
                    step: 1
                ) {
                    "\(Int($0.rounded())) pt"
                }

                Picker(L("Tab Width"), selection: $model.codePreviewSettings.tabWidth) {
                    ForEach([2, 4, 8], id: \.self) { width in
                        Text(String.localizedStringWithFormat(L("%d spaces"), width)).tag(width)
                    }
                }
            }

            Section(L("Ignored Extensions")) {
                IgnoreExtensionsEditorView(group: .code, placeholder: L("e.g. log, diff"))
            }
        }
        .formStyle(.grouped)
    }
}
