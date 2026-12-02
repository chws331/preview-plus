//
//  GeneralSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable private var model = SettingsModel.shared
    @State private var showResetConfirmation = false

    private static let binaryByteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .binary
        return formatter
    }()

    private var appVersionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Preview Plus \(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    Picker(L("Max File Preview Size"), selection: $model.limits.maxTextPreviewBytes) {
                        ForEach(PreviewLimitsSetting.textBytePresets, id: \.self) { bytes in
                            Text(formattedBytes(bytes)).tag(bytes)
                        }
                    }
                    .labelsHidden()
                } label: {
                    Text(L("Max File Preview Size"))
                    Text(L("Files larger than this cap preview only the beginning to stay within Quick Look memory limits."))
                }
            }

            Section(L("Row Limits")) {
                let dataRowsTitle = String(format: L("TSV / JSONL Max Rows: %d"), model.limits.maxDataTableRows)
                LabeledContent(dataRowsTitle) {
                    Stepper(dataRowsTitle, value: $model.limits.maxDataTableRows, in: 100...10_000, step: 100)
                        .labelsHidden()
                }

                let sqliteRowsTitle = String(format: L("SQLite Max Rows per Table: %d"), model.limits.maxSQLitePreviewRows)
                LabeledContent(sqliteRowsTitle) {
                    Stepper(sqliteRowsTitle, value: $model.limits.maxSQLitePreviewRows, in: 50...5_000, step: 50)
                        .labelsHidden()
                }
            }

            Section(L("Reset")) {
                LabeledContent {
                    Button(L("Reset All Preferences"), role: .destructive) {
                        showResetConfirmation = true
                    }
                    .confirmationDialog(
                        L("Reset All Preferences?"),
                        isPresented: $showResetConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button(L("Reset All Preferences"), role: .destructive) {
                            model.resetAllSettings()
                        }
                        Button(L("Cancel"), role: .cancel) {}
                    } message: {
                        Text(L("This restores all Quick Look settings, theme customizations, and approved link schemes to their defaults."))
                    }
                } label: {
                    Text(L("Reset All Preferences"))
                    Text(L("This restores all Quick Look settings, theme customizations, and approved link schemes to their defaults."))
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 3) {
                    Text(appVersionText)
                        .font(.subheadline.weight(.medium))
                    Text(L("Closing this window terminates Preview Plus completely so zero background memory is used."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
    }

    private func formattedBytes(_ bytes: Int) -> String {
        Self.binaryByteFormatter.string(fromByteCount: Int64(bytes))
    }
}
