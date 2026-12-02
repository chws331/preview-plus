//
//  DataSettingsView.swift
//  PreviewPlus
//
//  Structured Data Quick Look settings.
//

import PreviewCore
import SwiftUI

struct DataSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        Form {
            Section(L("Structured Data")) {
                Toggle(L("Treat First Delimited Row as Header"), isOn: $model.dataPreviewSettings.csvFirstRowIsHeader)

                let expandDepthTitle = String.localizedStringWithFormat(
                    L("Default JSON / Plist Expand Depth: %d"),
                    model.dataPreviewSettings.jsonDefaultExpandDepth
                )
                LabeledContent(expandDepthTitle) {
                    Stepper(expandDepthTitle, value: $model.dataPreviewSettings.jsonDefaultExpandDepth, in: 0...6)
                        .labelsHidden()
                }
            }

            Section(L("Ignored Extensions")) {
                IgnoreExtensionsEditorView(group: .data, placeholder: L("e.g. plist, db"))
            }
        }
        .formStyle(.grouped)
    }
}
