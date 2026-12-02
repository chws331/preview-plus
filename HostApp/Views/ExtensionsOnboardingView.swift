//
//  ExtensionsOnboardingView.swift
//  PreviewPlus
//

import AppKit
import PreviewCore
import SwiftUI

private struct ExtensionModuleCardInfo: Identifiable {
    let id: String
    let title: String
    let iconName: String
    let formats: String
}

struct ExtensionsOnboardingView: View {
    @Bindable private var sampleController = SamplePreviewController.shared
    @FocusState private var isSampleListFocused: Bool

    private let modules: [ExtensionModuleCardInfo] = [
        ExtensionModuleCardInfo(
            id: "archive",
            title: L("Folders & Archives"),
            iconName: "folder.fill",
            formats: "\(PreviewPreferencesStore.localizedCore("Folder", comment: "Folder kind fallback")), ZIP, RAR, 7z, TAR, IPA, APK, JAR, PKG, ISO, DEB"
        ),
        ExtensionModuleCardInfo(
            id: "markdown",
            title: L("Markdown"),
            iconName: "doc.richtext.fill",
            formats: "MD, MDX, Mermaid (.mmd), Jupyter (.ipynb), KaTeX Math"
        ),
        ExtensionModuleCardInfo(
            id: "code",
            title: L("Source Code"),
            iconName: "chevron.left.forwardslash.chevron.right",
            formats: "Swift, TS, Python, Go, Rust, Vue/Svelte, Zig, YAML, TOML, SRT/VTT"
        ),
        ExtensionModuleCardInfo(
            id: "data",
            title: L("Structured Data"),
            iconName: "tablecells.fill",
            formats: "JSON, HAR, JSONL, Plist, TSV/PSV, SQLite, GeoPackage, MobileProvision"
        ),
    ]

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    SettingsIconBadge(
                        systemName: "puzzlepiece.extension.fill",
                        role: .system,
                        size: .hero
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("Quick Look Extensions"))
                            .font(.headline)
                        Text(L("Preview Plus works inside Finder when you press Space. Enable or disable individual format extensions in macOS System Settings, and fine-tune styles or ignored extensions in the sidebar."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 2)

                LabeledContent {
                    Button {
                        openQuickLookExtensionsSettings()
                    } label: {
                        Label(L("Open Login Items & Extensions…"), systemImage: "arrow.up.forward.app")
                    }
                    .buttonStyle(.borderedProminent)
                } label: {
                    Text(L("System Settings → Login Items & Extensions → Quick Look"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                ForEach(modules) { mod in
                    HStack(spacing: 12) {
                        SettingsIconBadge(
                            systemName: mod.iconName,
                            role: .feature,
                            size: .row
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(mod.title)
                                .font(.body.weight(.medium))
                            Text(mod.formats)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section(L("Spacebar Sample Tester")) {
                LabeledContent {
                    Button {
                        sampleController.togglePreviewForSelected()
                    } label: {
                        Label(L("Preview (Space)"), systemImage: "eye")
                    }
                } label: {
                    Text(L("Select a bundled sample and press Space (or click Preview) to test Quick Look immediately."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 4) {
                    ForEach(SamplePreviewItem.all) { item in
                        let isSelected = sampleController.selectedID == item.id
                        HStack(spacing: 10) {
                            SettingsIconBadge(
                                systemName: item.iconName,
                                role: .system,
                                size: .small
                            )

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
                            .accessibilityLabel(L("Reveal in Finder"))
                            .help(L("Reveal in Finder"))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .onTapGesture {
                            sampleController.select(item)
                            isSampleListFocused = true
                        }
                    }
                }
                .focusable()
                .focused($isSampleListFocused)
                .focusEffectDisabled()
                .onKeyPress(.space) {
                    sampleController.togglePreviewForSelected()
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    sampleController.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    sampleController.moveSelection(by: 1)
                    return .handled
                }
            }
        }
        .formStyle(.grouped)
    }

    private func openQuickLookExtensionsSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
