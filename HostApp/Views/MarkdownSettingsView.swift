//
//  MarkdownSettingsView.swift
//  PreviewPlus
//
//  Markdown rendering and layout settings.
//

import PreviewCore
import SwiftUI

struct MarkdownSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        Form {
            Section {
                Picker(L("Reading Font"), selection: $model.documentFont) {
                    ForEach(DocumentFontSetting.allCases, id: \.self) { font in
                        Text(font.title)
                            .font(font.font(size: 13))
                            .tag(font)
                    }
                }

                Picker(L("Text Alignment"), selection: $model.textAlignment) {
                    ForEach(TextAlignmentSetting.allCases, id: \.self) { alignment in
                        Text(alignment.title).tag(alignment)
                    }
                }
            }

            Section(L("Paragraphs")) {
                Toggle(isOn: $model.strictLineBreaks) {
                    Text(L("Strict Line Breaks"))
                    Text(L("Strict Line Breaks merges single source newlines into continuous prose paragraphs per CommonMark."))
                }

                Toggle(L("Bold Body Text"), isOn: $model.readerLayout.boldText)
            }

            Section(L("Spacing & Margins")) {
                Toggle(L("Customize Layout"), isOn: $model.readerLayout.isCustomized)

                Group {
                    SettingsSliderRow(
                        title: L("Line Spacing"),
                        value: $model.readerLayout.lineSpacing,
                        range: ReaderLayoutSetting.lineSpacingRange,
                        step: 0.05
                    ) {
                        String(format: "%.2f", $0)
                    }
                    SettingsSliderRow(
                        title: L("Character Spacing"),
                        value: $model.readerLayout.characterSpacingPercent,
                        range: ReaderLayoutSetting.characterSpacingRange,
                        step: 1
                    )
                    SettingsSliderRow(
                        title: L("Word Spacing"),
                        value: $model.readerLayout.wordSpacingPercent,
                        range: ReaderLayoutSetting.wordSpacingRange,
                        step: 1
                    )
                    SettingsSliderRow(
                        title: L("Margins"),
                        value: $model.readerLayout.marginsPercent,
                        range: ReaderLayoutSetting.marginsRange,
                        step: 1
                    )
                }
                .disabled(!model.readerLayout.isCustomized)
            }

            Section(L("Ignored Extensions")) {
                IgnoreExtensionsEditorView(group: .markdown, placeholder: L("e.g. mdx, mdtxt"))
            }
        }
        .formStyle(.grouped)
    }
}
