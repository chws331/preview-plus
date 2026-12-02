//
//  SettingsRootView.swift
//  PreviewPlus
//
//  Root split-view navigation for Preview Plus settings.
//

import AppKit
import SwiftUI

private enum SettingsSidebarItem: String, CaseIterable, Identifiable {
    case extensions
    case general
    case foldersArchives
    case markdown
    case code
    case data

    var id: String { rawValue }

    var title: String {
        switch self {
        case .extensions: return L("Extensions")
        case .foldersArchives: return L("Folders & Archives")
        case .markdown: return L("Markdown")
        case .code: return L("Code")
        case .data: return L("Data")
        case .general: return L("General")
        }
    }

    var systemImage: String {
        switch self {
        case .extensions: return "puzzlepiece.extension.fill"
        case .foldersArchives: return "folder.fill"
        case .markdown: return "doc.richtext.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .data: return "tablecells.fill"
        case .general: return "gearshape.fill"
        }
    }

    var iconRole: SettingsIconRole {
        switch self {
        case .extensions, .general: return .system
        case .foldersArchives, .markdown, .code, .data: return .feature
        }
    }
}

private enum SettingsSidebarGroup: String, CaseIterable, Identifiable {
    case system
    case formats

    var id: String { rawValue }

    var items: [SettingsSidebarItem] {
        switch self {
        case .system: return [.extensions, .general]
        case .formats: return [.foldersArchives, .markdown, .code, .data]
        }
    }
}

struct SettingsRootView: View {
    @State private var selection: SettingsSidebarItem = .extensions
    private var model = SettingsModel.shared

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
        }
        .onAppear {
            model.refreshFromExternalSources()
        }
        .onChange(of: selection) { _, _ in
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
        case .code:
            CodeSettingsView()
        case .data:
            DataSettingsView()
        case .general:
            GeneralSettingsView()
        }
    }
}
