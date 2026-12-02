//
//  PreviewPlusApp.swift
//  PreviewPlus
//

import SwiftUI

@main
struct PreviewPlusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Preview Plus", id: "main") {
            SettingsRootView()
                .frame(minWidth: 740, minHeight: 520)
        }
        .defaultSize(width: 820, height: 580)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .sidebar) {}
        }
    }
}
