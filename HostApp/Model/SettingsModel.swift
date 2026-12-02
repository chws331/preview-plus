//
//  SettingsModel.swift
//  PreviewPlus
//
//  Shared settings model synchronized with App Group UserDefaults.
//

import AppKit
import Observation
import PreviewCore

@Observable
@MainActor
final class SettingsModel {
    static let shared = SettingsModel()

    var appearance: AppearanceMode {
        didSet {
            guard !isSyncing, appearance != oldValue else { return }
            AppearanceMode.current = appearance
            NSApp.appearance = appearance.preferredNSAppearance
        }
    }

    var folderPreviewSettings: FolderPreviewSettings {
        didSet {
            guard !isSyncing, folderPreviewSettings != oldValue else { return }
            FolderPreviewSettings.current = folderPreviewSettings
        }
    }

    var documentFont: DocumentFontSetting {
        didSet {
            guard !isSyncing, documentFont != oldValue else { return }
            DocumentFontSetting.current = documentFont
        }
    }

    var readerLayout: ReaderLayoutSetting {
        didSet {
            guard !isSyncing, readerLayout != oldValue else { return }
            ReaderLayoutSetting.current = readerLayout
        }
    }

    var strictLineBreaks: Bool {
        didSet {
            guard !isSyncing, strictLineBreaks != oldValue else { return }
            StrictLineBreaksSetting.current = strictLineBreaks
        }
    }

    var textAlignment: TextAlignmentSetting {
        didSet {
            guard !isSyncing, textAlignment != oldValue else { return }
            TextAlignmentSetting.current = textAlignment
        }
    }

    var codePreviewSettings: CodePreviewSettings {
        didSet {
            guard !isSyncing, codePreviewSettings != oldValue else { return }
            CodePreviewSettings.current = codePreviewSettings
        }
    }

    var dataPreviewSettings: DataPreviewSettings {
        didSet {
            guard !isSyncing, dataPreviewSettings != oldValue else { return }
            DataPreviewSettings.current = dataPreviewSettings
        }
    }

    var ignoredExtensions: IgnoredExtensionsSetting {
        didSet {
            guard !isSyncing, ignoredExtensions != oldValue else { return }
            IgnoredExtensionsSetting.current = ignoredExtensions
        }
    }

    var limits: PreviewLimitsSetting {
        didSet {
            guard !isSyncing, limits != oldValue else { return }
            PreviewLimitsSetting.current = limits
        }
    }

    @ObservationIgnored
    private var isSyncing = false

    private init() {
        self.appearance = AppearanceMode.current
        self.folderPreviewSettings = FolderPreviewSettings.current
        self.documentFont = DocumentFontSetting.current
        self.readerLayout = ReaderLayoutSetting.current
        self.strictLineBreaks = StrictLineBreaksSetting.current
        self.textAlignment = TextAlignmentSetting.current
        self.codePreviewSettings = CodePreviewSettings.current
        self.dataPreviewSettings = DataPreviewSettings.current
        self.ignoredExtensions = IgnoredExtensionsSetting.current
        self.limits = PreviewLimitsSetting.current
    }

    func refreshFromExternalSources() {
        isSyncing = true
        defer { isSyncing = false }

        appearance = AppearanceMode.current
        folderPreviewSettings = FolderPreviewSettings.current
        documentFont = DocumentFontSetting.current
        readerLayout = ReaderLayoutSetting.current
        strictLineBreaks = StrictLineBreaksSetting.current
        textAlignment = TextAlignmentSetting.current
        codePreviewSettings = CodePreviewSettings.current
        dataPreviewSettings = DataPreviewSettings.current
        ignoredExtensions = IgnoredExtensionsSetting.current
        limits = PreviewLimitsSetting.current
        NSApp.appearance = appearance.preferredNSAppearance
    }

    func resetAllSettings() {
        isSyncing = true
        appearance = .automatic
        folderPreviewSettings = FolderPreviewSettings()
        documentFont = .system
        readerLayout = ReaderLayoutSetting()
        strictLineBreaks = false
        textAlignment = .automatic
        codePreviewSettings = CodePreviewSettings()
        dataPreviewSettings = DataPreviewSettings()
        ignoredExtensions = IgnoredExtensionsSetting()
        limits = PreviewLimitsSetting()
        isSyncing = false

        ExternalLinkPolicy.reset(defaults: PreviewPreferencesStore.storageDefaults())

        AppearanceMode.current = appearance
        FolderPreviewSettings.current = folderPreviewSettings
        DocumentFontSetting.current = documentFont
        ReaderLayoutSetting.current = readerLayout
        StrictLineBreaksSetting.current = strictLineBreaks
        TextAlignmentSetting.current = textAlignment
        CodePreviewSettings.current = codePreviewSettings
        DataPreviewSettings.current = dataPreviewSettings
        IgnoredExtensionsSetting.current = ignoredExtensions
        PreviewLimitsSetting.current = limits
        NSApp.appearance = nil
    }
}
