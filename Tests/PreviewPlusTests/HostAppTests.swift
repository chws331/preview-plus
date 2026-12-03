//
//  HostAppTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
@testable import Preview_Plus
import Testing

@Suite("Host App Models & Bundled Samples")
struct HostAppTests {
    @Test("All 7 bundled sample items exist on disk")
    func bundledSamplesExist() throws {
        #expect(SamplePreviewItem.all.count == 7)
        for item in SamplePreviewItem.all {
            let url = try #require(item.url, "Missing bundle URL for sample \(item.id)")
            #expect(FileManager.default.fileExists(atPath: url.path), "Sample missing at \(url.path)")
        }
    }

    @Test("SamplePreviewController synchronizes selection from panel index and arrow navigation")
    @MainActor
    func sampleSelectionSync() {
        let controller = SamplePreviewController.shared
        let originalID = controller.selectedID
        defer {
            if let original = SamplePreviewItem.all.first(where: { $0.id == originalID }) {
                controller.select(original)
            }
        }

        controller.syncSelectionFromPanelIndex(3)
        #expect(controller.selectedID == SamplePreviewItem.all[3].id)

        controller.moveSelection(by: 1)
        #expect(controller.selectedID == SamplePreviewItem.all[4].id)

        controller.moveSelection(by: -2)
        #expect(controller.selectedID == SamplePreviewItem.all[2].id)

        // Out-of-range panel index is ignored safely
        controller.syncSelectionFromPanelIndex(999)
        #expect(controller.selectedID == SamplePreviewItem.all[2].id)
    }

    @Test("SettingsModel refreshes state cleanly from external storage")
    @MainActor
    func settingsModelRefresh() {
        let model = SettingsModel.shared
        let savedAppearance = AppearanceMode.current
        defer {
            AppearanceMode.current = savedAppearance
            model.refreshFromExternalSources()
        }

        AppearanceMode.current = .dark
        model.refreshFromExternalSources()
        #expect(model.appearance == .dark)

        AppearanceMode.current = .light
        model.refreshFromExternalSources()
        #expect(model.appearance == .light)
    }
}
