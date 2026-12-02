//
//  MarkdownSettingsView.swift
//  PreviewPlus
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
                    sliderRow(
                        L("Line Spacing"),
                        value: $model.readerLayout.lineSpacing,
                        range: ReaderLayoutSetting.lineSpacingRange
                    ) {
                        String(format: "%.2f", $0)
                    }
                    sliderRow(
                        L("Character Spacing"),
                        value: $model.readerLayout.characterSpacingPercent,
                        range: ReaderLayoutSetting.characterSpacingRange
                    )
                    sliderRow(
                        L("Word Spacing"),
                        value: $model.readerLayout.wordSpacingPercent,
                        range: ReaderLayoutSetting.wordSpacingRange
                    )
                    sliderRow(
                        L("Margins"),
                        value: $model.readerLayout.marginsPercent,
                        range: ReaderLayoutSetting.marginsRange
                    )
                }
                .disabled(!model.readerLayout.isCustomized)
            }

            Section(L("Ignored Extensions")) {
                IgnoreExtensionsEditorView(group: .markdown, placeholder: "e.g. mdx, mdtxt")
            }
        }
        .formStyle(.grouped)
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        display: @escaping (Double) -> String = { "\(Int($0))%" }
    ) -> some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: value, in: range)
                    .labelsHidden()
                    .frame(width: 180)
                Text(display(value.wrappedValue))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .trailing)
            }
        }
    }
}
