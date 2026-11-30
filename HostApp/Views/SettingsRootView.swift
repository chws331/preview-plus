//
//  SettingsRootView.swift
//  PreviewPlus
//

import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case extensions
    case foldersArchives
    case markdown
    case codeData
    case theme
    case general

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
        case .extensions: return "puzzlepiece.extension"
        case .foldersArchives: return "folder.badge.gearshape"
        case .markdown: return "doc.richtext"
        case .codeData: return "chevron.left.forwardslash.chevron.right"
        case .theme: return "paintpalette"
        case .general: return "gearshape"
        }
    }
}

struct SettingsRootView: View {
    @State private var selection: SettingsSection = .extensions
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.systemImage)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 205, max: 240)
        } detail: {
            ScrollView {
                detailView
                    .padding(24)
                    .frame(maxWidth: 640, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onAppear {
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
