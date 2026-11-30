//
//  ExtensionsOnboardingView.swift
//  PreviewPlus
//

import AppKit
import SwiftUI

private struct ExtensionModuleCardInfo: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let engineBadge: String
    let iconName: String
    let formats: String
}

struct ExtensionsOnboardingView: View {
    @Bindable private var sampleController = SamplePreviewController.shared

    private let modules: [ExtensionModuleCardInfo] = [
        ExtensionModuleCardInfo(
            id: "archive",
            title: "ArchiveFolderQuickLook",
            subtitle: L("Folders & Archives"),
            engineBadge: "AppKit + libarchive",
            iconName: "folder.fill",
            formats: "Folder, ZIP, RAR, 7z, TAR, GZ, BZ2, XZ"
        ),
        ExtensionModuleCardInfo(
            id: "markdown",
            title: "MarkdownQuickLook",
            subtitle: L("Markdown"),
            engineBadge: "WKWebView (Isolated)",
            iconName: "doc.richtext",
            formats: "MD, Markdown, MDX, KaTeX, Mermaid"
        ),
        ExtensionModuleCardInfo(
            id: "code",
            title: "CodeQuickLook",
            subtitle: L("Source Code"),
            engineBadge: "AppKit NSTextView",
            iconName: "chevron.left.forwardslash.chevron.right",
            formats: "Swift, Python, JS/TS, Go, Rust, YAML, TOML, Dockerfile, Log"
        ),
        ExtensionModuleCardInfo(
            id: "data",
            title: "DataQuickLook",
            subtitle: L("Structured Data"),
            engineBadge: "AppKit + libsqlite3",
            iconName: "tablecells",
            formats: "JSON, JSONC, JSONL, Plist, CSV, TSV, SQLite"
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Quick Look Extensions"))
                    .font(.title2.bold())
                SettingsCaption(L("Preview Plus works inside Finder when you press Space. Enable or disable individual format extensions in macOS System Settings, and fine-tune styles or ignored extensions in the sidebar."))
            }

            HStack(spacing: 12) {
                Button {
                    openQuickLookExtensionsSettings()
                } label: {
                    Label(L("Open Login Items & Extensions…"), systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(.borderedProminent)

                Text(L("System Settings → Login Items & Extensions → Quick Look"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 8) {
                ForEach(modules) { mod in
                    HStack(spacing: 12) {
                        Image(systemName: mod.iconName)
                            .font(.system(size: 18))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text(mod.subtitle)
                                    .font(.headline)
                                Text(mod.engineBadge)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                    .foregroundStyle(Color.accentColor)
                            }
                            Text(mod.formats)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Spacebar Sample Tester"))
                            .font(.headline)
                        SettingsCaption(L("Select a bundled sample and press Space (or click Preview) to test Quick Look immediately."))
                    }
                    Spacer()
                    Button {
                        sampleController.togglePreviewForSelected()
                    } label: {
                        Label(L("Preview (Space)"), systemImage: "eye")
                    }
                }

                VStack(spacing: 4) {
                    ForEach(SamplePreviewItem.all) { item in
                        let isSelected = sampleController.selectedID == item.id
                        HStack(spacing: 10) {
                            Image(systemName: item.iconName)
                                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                .frame(width: 20)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                Text(item.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(item.badge)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))

                            Button(L("Preview")) {
                                sampleController.preview(item)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                sampleController.revealInFinder(item)
                            } label: {
                                Image(systemName: "folder")
                            }
                            .buttonStyle(.borderless)
                            .help(L("Reveal in Finder"))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            sampleController.selectedID = item.id
                        }
                    }
                }
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .onKeyPress(.space) {
                    sampleController.togglePreviewForSelected()
                    return .handled
                }
            }
        }
    }

    private func openQuickLookExtensionsSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
