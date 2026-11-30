//
//  GeneralSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    private var appVersionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Preview Plus \(short) (\(build))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L("General"))
                .font(.title2.bold())

            Form {
                LabeledContent(columnLabel("Max File Preview Size")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Picker(columnLabel("Max File Preview Size"), selection: $model.limits.maxTextPreviewBytes) {
                            ForEach(PreviewLimitsSetting.textBytePresets, id: \.self) { bytes in
                                Text(formattedBytes(bytes)).tag(bytes)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 180)
                        SettingsCaption(L("Files larger than this cap read only the leading bytes with FileHandle to stay well within Quick Look memory limits."))
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Row Limits")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Stepper(value: $model.limits.maxDataTableRows, in: 100...10_000, step: 100) {
                            Text(String(format: L("CSV / TSV / JSONL Max Rows: %d"), model.limits.maxDataTableRows))
                        }

                        Stepper(value: $model.limits.maxSQLitePreviewRows, in: 50...5_000, step: 50) {
                            Text(String(format: L("SQLite Max Rows per Table: %d"), model.limits.maxSQLitePreviewRows))
                        }
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Reset")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Button(L("Reset All Preferences"), role: .destructive) {
                            model.resetAllSettings()
                        }
                        SettingsCaption(L("Closing this window terminates Preview Plus completely so zero background memory is used."))
                    }
                }
            }
            .formStyle(.columns)

            Divider()

            HStack {
                Text(appVersionText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Zero-Bloat Quick Look Architecture")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func formattedBytes(_ bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .binary
        return formatter.string(fromByteCount: Int64(bytes))
    }
}
