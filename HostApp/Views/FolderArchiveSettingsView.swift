//
//  FolderArchiveSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct FolderArchiveSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        Form {
            Section(L("Columns")) {
                Toggle(L("Size"), isOn: columnBinding(.size))
                Toggle(L("Date Modified"), isOn: columnBinding(.dateModified))
                Toggle(L("Kind"), isOn: columnBinding(.kind))
                Toggle(L("Dimensions"), isOn: columnBinding(.dimensions))
                SettingsBoxDescription(L("Name is always shown. You can also right-click the column header inside Quick Look."))
            }

            Section(L("Options")) {
                Toggle(L("Show Hidden Files"), isOn: $model.folderPreviewSettings.showsHiddenFiles)
                Toggle(L("Show Icon Previews"), isOn: $model.folderPreviewSettings.showsThumbnails)
                Toggle(L("Calculate Folder Sizes"), isOn: $model.folderPreviewSettings.calculatesFolderSizes)
                SettingsBoxDescription(L("Applies to folders and archives (ZIP, RAR, 7z, TAR, IPA, APK, PKG, ISO, DEB, etc.) in Finder Quick Look."))
            }

            Section(L("Ignored Extensions")) {
                IgnoreExtensionsEditorView(group: .archiveFolder, placeholder: L("e.g. xz, tar.bz2"))
            }
        }
        .formStyle(.grouped)
    }

    private func columnBinding(_ column: FolderPreviewColumn) -> Binding<Bool> {
        Binding(
            get: { model.folderPreviewSettings.isColumnVisible(column) },
            set: { isVisible in
                model.folderPreviewSettings.setColumn(column, visible: isVisible)
            }
        )
    }
}
