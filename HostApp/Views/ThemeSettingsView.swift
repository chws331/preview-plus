//
//  ThemeSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct ThemeSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        let automatic = model.appearance == .automatic

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(L("Theme"))
                    .font(.title2.bold())
                Spacer()
                Button(L("Reset Theme")) {
                    model.resetCurrentPreset()
                }
                .disabled(model.currentLook == model.appliedPresetDefaultLook)
            }

            Form {
                LabeledContent(columnLabel("Appearance")) {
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
                        }
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Presets")) {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                        spacing: 10
                    ) {
                        ForEach(ThemePreset.builtIn) { preset in
                            ThemePresetCard(
                                preset: preset,
                                isSelected: model.selectedPreset == preset
                            ) {
                                model.applyPreset(preset)
                            }
                        }
                    }
                    .frame(maxWidth: 360)
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Colors")) {
                    VStack(alignment: .leading, spacing: 10) {
                        colorRow(L("Background"), slot: .windowBackground, automatic: automatic)
                        colorRow(L("Gutter / Code Block"), slot: .codeBlockBackground, automatic: automatic)
                        colorRow(L("Text"), slot: .textColor, automatic: automatic)
                        colorRow(L("Accent / Link"), slot: .linkColor, automatic: automatic)
                        SettingsCaption(L("Theme colors are shared across Markdown, Source Code, and Data Quick Look extensions."))
                    }
                }
            }
            .formStyle(.columns)
        }
    }

    private func colorRow(_ title: String, slot: ThemeColorSlot, automatic: Bool) -> some View {
        HStack(spacing: 14) {
            Text(title)
                .frame(width: 145, alignment: .leading)
            if automatic {
                colorWell(L("Light"), slot: slot, scheme: .light, showsLabel: true)
                colorWell(L("Dark"), slot: slot, scheme: .dark, showsLabel: true)
            } else {
                let scheme: ThemeColorScheme = model.appearance == .dark ? .dark : .light
                colorWell(scheme == .dark ? L("Dark") : L("Light"), slot: slot, scheme: scheme, showsLabel: false)
            }
        }
    }

    private func colorWell(_ label: String, slot: ThemeColorSlot, scheme: ThemeColorScheme, showsLabel: Bool) -> some View {
        HStack(spacing: 6) {
            if showsLabel {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ColorPicker(label, selection: Binding(
                get: {
                    Color(nsColor: model.themeColors.color(slot, scheme)
                        ?? ThemeColorsSetting.defaultColor(slot, scheme))
                },
                set: { model.setThemeColor(NSColor($0), slot: slot, scheme: scheme) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
    }
}
