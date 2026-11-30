//
//  MarkdownSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct MarkdownSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L("Markdown"))
                .font(.title2.bold())

            Form {
                LabeledContent(columnLabel("Reading Font")) {
                    Picker(columnLabel("Reading Font"), selection: $model.documentFont) {
                        ForEach(DocumentFontSetting.allCases, id: \.self) { font in
                            Text(font.title)
                                .font(font.font(size: 13))
                                .tag(font)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Text Alignment")) {
                    Picker(columnLabel("Text Alignment"), selection: $model.textAlignment) {
                        ForEach(TextAlignmentSetting.allCases, id: \.self) { alignment in
                            Text(alignment.title).tag(alignment)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Paragraphs")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(L("Strict Line Breaks"), isOn: $model.strictLineBreaks)
                        Toggle(L("Bold Body Text"), isOn: $model.readerLayout.boldText)
                        SettingsCaption(L("Strict Line Breaks merges single source newlines into continuous prose paragraphs per CommonMark."))
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Spacing & Margins")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(L("Customize Layout"), isOn: $model.readerLayout.isCustomized)

                        Group {
                            slider(L("Line Spacing"), value: $model.readerLayout.lineSpacing,
                                   range: ReaderLayoutSetting.lineSpacingRange) {
                                String(format: "%.2f", $0)
                            }
                            slider(L("Character Spacing"), value: $model.readerLayout.characterSpacingPercent,
                                   range: ReaderLayoutSetting.characterSpacingRange)
                            slider(L("Word Spacing"), value: $model.readerLayout.wordSpacingPercent,
                                   range: ReaderLayoutSetting.wordSpacingRange)
                            slider(L("Margins"), value: $model.readerLayout.marginsPercent,
                                   range: ReaderLayoutSetting.marginsRange)
                        }
                        .disabled(!model.readerLayout.isCustomized)
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Ignored Extensions")) {
                    IgnoreExtensionsEditorView(group: .markdown, placeholder: "e.g. mdx, mdtxt")
                }
            }
            .formStyle(.columns)
        }
    }

    private func slider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        display: @escaping (Double) -> String = { "\(Int($0))%" }
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
                .frame(width: 120, alignment: .leading)
            Slider(value: value, in: range)
                .frame(width: 180)
            Text(display(value.wrappedValue))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
    }
}
