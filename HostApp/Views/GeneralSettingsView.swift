//
//  GeneralSettingsView.swift
//  PreviewPlus
//
//  General settings including Appearance Mode, limits, and reset.
//

import PreviewCore
import SwiftUI

struct GeneralSettingsView: View {
    @Bindable private var model = SettingsModel.shared
    @State private var showResetConfirmation = false

    private var appVersionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Preview Plus \(short) (\(build))"
    }

    private var textByteOptions: [Int] {
        var presets = PreviewLimitsSetting.textBytePresets
        if !presets.contains(model.limits.maxTextPreviewBytes) {
            presets.append(model.limits.maxTextPreviewBytes)
            presets.sort()
        }
        return presets
    }

    var body: some View {
        let resetDescription = L("This restores all Quick Look settings and approved link schemes to their defaults.")

        Form {
            Section {
                LabeledContent(L("Appearance")) {
                    HStack(spacing: 14) {
                        ForEach(AppearanceMode.allCases, id: \.self) { mode in
                            Button {
                                model.appearance = mode
                            } label: {
                                AppearanceOptionView(
                                    title: mode.settingsTitle,
                                    mode: mode,
                                    isSelected: model.appearance == mode
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.appearance == mode ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section {
                LabeledContent {
                    Picker(L("Max File Preview Size"), selection: $model.limits.maxTextPreviewBytes) {
                        ForEach(textByteOptions, id: \.self) { bytes in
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
                let dataRowsTitle = String.localizedStringWithFormat(L("Delimited / JSONL Max Rows: %d"), model.limits.maxDataTableRows)
                LabeledContent(dataRowsTitle) {
                    Stepper(dataRowsTitle, value: $model.limits.maxDataTableRows, in: 100...10_000, step: 100)
                        .labelsHidden()
                }

                let sqliteRowsTitle = String.localizedStringWithFormat(L("SQLite Max Rows per Table: %d"), model.limits.maxSQLitePreviewRows)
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
                        Text(resetDescription)
                    }
                } label: {
                    Text(L("Reset All Preferences"))
                    Text(resetDescription)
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
        PreviewFormatting.binaryByteFormatter.string(fromByteCount: Int64(bytes))
    }
}
