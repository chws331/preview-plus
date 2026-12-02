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

    @Test("AppearanceMode resolves schemes and removes default key when set to automatic")
    func appearanceModeResolution() {
        withTempDefaults { defaults in
            #expect(AppearanceMode.read(from: defaults) == .automatic)
            #expect(AppearanceMode.automatic.explicitColorScheme == nil)
            #expect(AppearanceMode.light.explicitColorScheme == .light)
            #expect(AppearanceMode.dark.explicitColorScheme == .dark)

            AppearanceMode.write(.dark, to: defaults)
            #expect(AppearanceMode.read(from: defaults) == .dark)
            #expect(defaults.string(forKey: AppearanceMode.defaultsKey) == AppearanceMode.dark.rawValue)

            AppearanceMode.write(.automatic, to: defaults)
            #expect(defaults.object(forKey: AppearanceMode.defaultsKey) == nil)
            #expect(AppearanceMode.dark.resolvedColorScheme(systemIsDark: false) == .dark)
            #expect(AppearanceMode.light.resolvedColorScheme(systemIsDark: true) == .light)
            #expect(AppearanceMode.automatic.resolvedColorScheme(systemIsDark: true) == .dark)
            #expect(AppearanceMode.automatic.resolvedColorScheme(systemIsDark: false) == .light)
        }
    }

    @Test("FolderPreviewSettings round-trips and removes default key on reset")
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

            FolderPreviewSettings.write(FolderPreviewSettings(), to: defaults)
            #expect(defaults.object(forKey: FolderPreviewSettings.defaultsKey) == nil)
        }
    }

    @Test("ReaderLayoutSetting clamps out-of-range values")
    func readerLayoutClamping() {
        let clamped = ReaderLayoutSetting(
            boldText: true,
            isCustomized: true,
            lineSpacing: 0.2,
            characterSpacingPercent: 100,
            wordSpacingPercent: -50,
            marginsPercent: 500
        )
        #expect(clamped.lineSpacing == 1.0)
        #expect(clamped.characterSpacingPercent == 12.0)
        #expect(clamped.wordSpacingPercent == -10.0)
        #expect(clamped.marginsPercent == 100.0)
        #expect(clamped.boldText == true)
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
