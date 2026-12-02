//
//  PreviewPreferencesTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
import Testing

@Suite("Preview Preferences & Settings")
struct PreviewPreferencesTests {
    private func withTempDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suite = "PreviewPlusTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    @Test("AppearanceMode resolves light and dark schemes")
    func appearanceModeResolution() {
        withTempDefaults { defaults in
            #expect(AppearanceMode.read(from: defaults) == .automatic)

            AppearanceMode.write(.dark, to: defaults)
            #expect(AppearanceMode.read(from: defaults) == .dark)
            #expect(AppearanceMode.dark.resolvedColorScheme(systemIsDark: false) == .dark)
            #expect(AppearanceMode.light.resolvedColorScheme(systemIsDark: true) == .light)
            #expect(AppearanceMode.automatic.resolvedColorScheme(systemIsDark: true) == .dark)
            #expect(AppearanceMode.automatic.resolvedColorScheme(systemIsDark: false) == .light)
        }
    }

    @Test("FolderPreviewSettings round-trips through UserDefaults")
    func folderPreviewSettingsRoundTrip() {
        withTempDefaults { defaults in
            var settings = FolderPreviewSettings()
            settings.setColumn(.dimensions, visible: true)
            settings.showsHiddenFiles = true
            settings.sortField = .size
            settings.sortAscending = false
            FolderPreviewSettings.write(settings, to: defaults)

            let decoded = FolderPreviewSettings.read(from: defaults)
            #expect(decoded == settings)
            #expect(decoded.isColumnVisible(.dimensions))
        }
    }

    @Test("ThemeColorsSetting and ThemePreset round-trip and clear saved looks")
    func themeColorsAndPresets() {
        withTempDefaults { defaults in
            var colors = ThemeColorsSetting()
            colors.setHex("#112233", .windowBackground, .dark)
            colors.setHex("#AABBCC", .linkColor, .light)
            ThemeColorsSetting.write(colors, to: defaults)

            let loaded = ThemeColorsSetting.read(from: defaults)
            #expect(loaded.hexValue(.windowBackground, .dark) == "#112233")
            #expect(loaded.hexValue(.linkColor, .light) == "#AABBCC")
            #expect(loaded.markdownThemeOverrides?.darkPageBackground == "#112233")
            #expect(loaded.markdownThemeOverrides?.lightLink == "#AABBCC")

            let calm = ThemePreset.builtIn.first { $0.name == "Calm" }!
            calm.recordApplied(in: defaults)
            #expect(ThemePreset.applied(in: defaults).name == "Calm")
            #expect(calm.requiredAppearance == .light)

            let customLook = ThemePreset.SavedLook(
                colors: loaded,
                font: .georgia,
                layout: ReaderLayoutSetting(boldText: true),
                appearance: .light
            )
            calm.save(customLook, in: defaults)
            #expect(calm.restoredLook(in: defaults).layout.boldText == true)

            ThemePreset.clearAllSavedLooks(in: defaults)
            #expect(ThemePreset.applied(in: defaults).name == ThemePreset.defaultPreset.name)
            #expect(calm.restoredLook(in: defaults).layout.boldText == false)
        }
    }

    @Test("IgnoredExtensionsSetting normalizes, isolates groups, and throws CocoaError.featureUnsupported")
    func ignoredExtensionsBehavior() throws {
        try withTempDefaults { defaults in
            var ignored = IgnoredExtensionsSetting()
            ignored.add(".LOG", to: .code)
            ignored.add("tar.gz", to: .archiveFolder)
            IgnoredExtensionsSetting.write(ignored, to: defaults)

            let loaded = IgnoredExtensionsSetting.read(from: defaults)
            #expect(loaded.isIgnored(extension: "log", in: .code))
            #expect(!loaded.isIgnored(extension: "log", in: .markdown))
            #expect(loaded.isIgnored(url: URL(fileURLWithPath: "/tmp/archive.tar.gz"), in: .archiveFolder))

            let logURL = URL(fileURLWithPath: "/tmp/app.log")
            #expect(throws: CocoaError(.featureUnsupported)) {
                try IgnoredExtensionsSetting.guardNotIgnored(url: logURL, group: .code, defaults: defaults)
            }
            try IgnoredExtensionsSetting.guardNotIgnored(url: URL(fileURLWithPath: "/tmp/main.swift"), group: .code, defaults: defaults)
        }
    }

    @Test("Limits, Code, Data, and ExternalLinkPolicy persist safely and reset cleanly")
    func limitsCodeDataAndLinks() {
        withTempDefaults { defaults in
            let limits = PreviewLimitsSetting(maxTextPreviewBytes: 1024 * 1024, maxDataTableRows: 2500, maxSQLitePreviewRows: 750)
            PreviewLimitsSetting.write(limits, to: defaults)
            #expect(PreviewLimitsSetting.read(from: defaults) == limits)

            let code = CodePreviewSettings(showsLineNumbers: false, wrapsLines: true, fontSize: 15, tabWidth: 2)
            CodePreviewSettings.write(code, to: defaults)
            #expect(CodePreviewSettings.read(from: defaults) == code)

            let data = DataPreviewSettings(csvFirstRowIsHeader: false, jsonDefaultExpandDepth: 4)
            DataPreviewSettings.write(data, to: defaults)
            #expect(DataPreviewSettings.read(from: defaults) == data)

            #expect(ExternalLinkPolicy.decision(for: URL(string: "https://example.com")!, defaults: defaults) == .open)
            #expect(ExternalLinkPolicy.decision(for: URL(string: "javascript:alert(1)")!, defaults: defaults) == .blocked)
            let custom = URL(string: "myapp://open/item")!
            #expect(ExternalLinkPolicy.decision(for: custom, defaults: defaults) == .confirm)
            ExternalLinkPolicy.remember(custom, defaults: defaults)
            #expect(ExternalLinkPolicy.decision(for: custom, defaults: defaults) == .open)
            ExternalLinkPolicy.reset(defaults: defaults)
            #expect(ExternalLinkPolicy.decision(for: custom, defaults: defaults) == .confirm)
        }
    }

    @Test("PreviewPreferencesStore provides coreBundle localization")
    func coreBundleLocalization() {
        let localized = PreviewPreferencesStore.localizedCore("FOLDER")
        #expect(!localized.isEmpty)
    }
}
