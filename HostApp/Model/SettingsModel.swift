//
//  SettingsModel.swift
//  PreviewPlus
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
            saveCurrentLookToAppliedPreset()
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
            saveCurrentLookToAppliedPreset()
        }
    }

    var readerLayout: ReaderLayoutSetting {
        didSet {
            guard !isSyncing, readerLayout != oldValue else { return }
            ReaderLayoutSetting.current = readerLayout
            saveCurrentLookToAppliedPreset()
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

    var themeColors: ThemeColorsSetting {
        didSet {
            guard !isSyncing, themeColors != oldValue else { return }
            ThemeColorsSetting.current = themeColors
            saveCurrentLookToAppliedPreset()
        }
    }

    var selectedPreset: ThemePreset {
        didSet {
            guard !isSyncing, selectedPreset != oldValue else { return }
            selectedPreset.recordApplied()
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

    private var isSyncing = false

    private init() {
        self.appearance = AppearanceMode.current
        self.folderPreviewSettings = FolderPreviewSettings.current
        self.documentFont = DocumentFontSetting.current
        self.readerLayout = ReaderLayoutSetting.current
        self.strictLineBreaks = StrictLineBreaksSetting.current
        self.textAlignment = TextAlignmentSetting.current
        self.themeColors = ThemeColorsSetting.current
        self.selectedPreset = ThemePreset.applied()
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
        themeColors = ThemeColorsSetting.current
        selectedPreset = ThemePreset.applied()
        codePreviewSettings = CodePreviewSettings.current
        dataPreviewSettings = DataPreviewSettings.current
        ignoredExtensions = IgnoredExtensionsSetting.current
        limits = PreviewLimitsSetting.current
        NSApp.appearance = appearance.preferredNSAppearance
    }

    var currentLook: ThemePreset.SavedLook {
        ThemePreset.SavedLook(
            colors: themeColors,
            font: documentFont,
            layout: readerLayout,
            appearance: appearance
        )
    }

    var appliedPresetDefaultLook: ThemePreset.SavedLook {
        ThemePreset.SavedLook(
            colors: selectedPreset.setting,
            font: selectedPreset.font,
            layout: ReaderLayoutSetting(boldText: selectedPreset.boldText),
            appearance: selectedPreset.requiredAppearance ?? .automatic
        )
    }

    func applyPreset(_ preset: ThemePreset) {
        let look = preset.restoredLook()
        isSyncing = true
        selectedPreset = preset
        themeColors = look.colors
        documentFont = look.font
        readerLayout = look.layout
        appearance = look.appearance
        isSyncing = false

        preset.recordApplied()
        ThemeColorsSetting.current = look.colors
        DocumentFontSetting.current = look.font
        ReaderLayoutSetting.current = look.layout
        AppearanceMode.current = look.appearance
        NSApp.appearance = look.appearance.preferredNSAppearance
    }

    func setThemeColor(_ color: NSColor, slot: ThemeColorSlot, scheme: ThemeColorScheme) {
        var updated = themeColors
        updated.setColor(color, slot, scheme)
        themeColors = updated
    }

    func resetCurrentPreset() {
        let defaultsLook = appliedPresetDefaultLook
        isSyncing = true
        themeColors = defaultsLook.colors
        documentFont = defaultsLook.font
        readerLayout = defaultsLook.layout
        appearance = defaultsLook.appearance
        isSyncing = false

        ThemeColorsSetting.current = defaultsLook.colors
        DocumentFontSetting.current = defaultsLook.font
        ReaderLayoutSetting.current = defaultsLook.layout
        AppearanceMode.current = defaultsLook.appearance
        selectedPreset.save(defaultsLook)
        NSApp.appearance = defaultsLook.appearance.preferredNSAppearance
    }

    func resetAllSettings() {
        isSyncing = true
        appearance = .automatic
        folderPreviewSettings = FolderPreviewSettings()
        documentFont = .system
        readerLayout = ReaderLayoutSetting()
        strictLineBreaks = false
        textAlignment = .automatic
        selectedPreset = ThemePreset.defaultPreset
        themeColors = ThemeColorsSetting()
        codePreviewSettings = CodePreviewSettings()
        dataPreviewSettings = DataPreviewSettings()
        ignoredExtensions = IgnoredExtensionsSetting()
        limits = PreviewLimitsSetting()
        isSyncing = false

        ThemePreset.clearAllSavedLooks()
        ExternalLinkPolicy.reset(defaults: PreviewPreferencesStore.storageDefaults())

        AppearanceMode.current = appearance
        FolderPreviewSettings.current = folderPreviewSettings
        DocumentFontSetting.current = documentFont
        ReaderLayoutSetting.current = readerLayout
        StrictLineBreaksSetting.current = strictLineBreaks
        TextAlignmentSetting.current = textAlignment
        selectedPreset.recordApplied()
        ThemeColorsSetting.current = themeColors
        CodePreviewSettings.current = codePreviewSettings
        DataPreviewSettings.current = dataPreviewSettings
        IgnoredExtensionsSetting.current = ignoredExtensions
        PreviewLimitsSetting.current = limits
        NSApp.appearance = nil
    }

    private func saveCurrentLookToAppliedPreset() {
        selectedPreset.save(currentLook)
    }
}
