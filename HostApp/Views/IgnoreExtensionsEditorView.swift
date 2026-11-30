//
//  IgnoreExtensionsEditorView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct IgnoreExtensionsEditorView: View {
    let group: PreviewExtensionGroup
    let placeholder: String

    @Bindable private var model = SettingsModel.shared
    @State private var draftExtension = ""

    private var ignoredList: [String] {
        model.ignoredExtensions.extensions(for: group)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField(placeholder, text: $draftExtension)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .onSubmit(addDraft)

                Button(L("Add")) {
                    addDraft()
                }
                .disabled(IgnoredExtensionsSetting.normalize(draftExtension).isEmpty)
            }

            if !ignoredList.isEmpty {
                FlowTagsLayout(spacing: 6) {
                    ForEach(ignoredList, id: \.self) { ext in
                        HStack(spacing: 4) {
                            Text(".\(ext)")
                                .font(.system(size: 11, design: .monospaced))
                            Button {
                                model.ignoredExtensions.remove(ext, from: group)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                        )
                    }
                }
            }

            SettingsCaption(L("Ignored extensions return control to macOS's built-in default preview (not third-party Quick Look apps). To hand an entire category to another app, turn off its extension in System Settings."))
        }
    }

    private func addDraft() {
        let tokens = draftExtension
            .split(whereSeparator: { $0 == "," || $0.isWhitespace })
            .map(String.init)
        for token in tokens {
            model.ignoredExtensions.add(token, to: group)
        }
        draftExtension = ""
    }
}

private struct FlowTagsLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 420
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
