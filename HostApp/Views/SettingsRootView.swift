//
//  SettingsRootView.swift
//  PreviewPlus
//

import AppKit
import SwiftUI

private enum SettingsSidebarItem: String, CaseIterable, Identifiable {
    case extensions
    case general
    case theme
    case foldersArchives
    case markdown
    case codeData

    var id: String { rawValue }

    var title: String {
        switch self {
        case .extensions: return L("Extensions")
        case .foldersArchives: return L("Folders & Archives")
        case .markdown: return L("Markdown")
        case .codeData: return L("Code & Data")
        case .theme: return L("Theme")
        case .general: return L("General")
        }
    }

    var systemImage: String {
        switch self {
        case .extensions: return "puzzlepiece.extension.fill"
        case .foldersArchives: return "folder.fill"
        case .markdown: return "doc.richtext.fill"
        case .codeData: return "chevron.left.forwardslash.chevron.right"
        case .theme: return "paintpalette.fill"
        case .general: return "gearshape.fill"
        }
    }

    var iconRole: SettingsIconRole {
        switch self {
        case .extensions: return .system
        case .foldersArchives: return .feature
        case .markdown: return .feature
        case .codeData: return .feature
        case .theme: return .appearance
        case .general: return .system
        }
    }
}

private enum SettingsSidebarGroup: String, CaseIterable, Identifiable {
    case system
    case appearance
    case formats

    var id: String { rawValue }

    var items: [SettingsSidebarItem] {
        switch self {
        case .system: return [.extensions, .general]
        case .appearance: return [.theme]
        case .formats: return [.foldersArchives, .markdown, .codeData]
        }
    }
}

struct SettingsRootView: View {
    @State private var selection: SettingsSidebarItem = .extensions
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: $selection) {
                ForEach(SettingsSidebarGroup.allCases) { group in
                    Section {
                        ForEach(group.items) { section in
                            HStack(spacing: 8) {
                                SettingsIconBadge(
                                    systemName: section.systemImage,
                                    role: section.iconRole,
                                    size: .sidebar
                                )
                                Text(section.title)
                            }
                            .padding(.vertical, 1)
                            .tag(section)
                        }
                    }
                    .collapsible(false)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 205, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(selection.title)
                .toolbar {
                    if selection == .theme {
                        ToolbarItem(placement: .automatic) {
                            Button(L("Reset Theme")) {
                                model.resetCurrentPreset()
                            }
                            .disabled(model.currentLook == model.appliedPresetDefaultLook)
                        }
                    }
                }
        }
        .onAppear {
            model.refreshFromExternalSources()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshFromExternalSources()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .extensions:
            ExtensionsOnboardingView()
        case .foldersArchives:
            FolderArchiveSettingsView()
        case .markdown:
            MarkdownSettingsView()
        case .codeData:
            CodeDataSettingsView()
        case .theme:
            ThemeSettingsView()
        case .general:
            GeneralSettingsView()
        }
    }
}
