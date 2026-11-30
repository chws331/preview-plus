//
//  FolderArchiveSettingsView.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct FolderArchiveSettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L("Folders & Archives"))
                .font(.title2.bold())

            Form {
                LabeledContent(columnLabel("Columns")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(L("Size"), isOn: columnBinding(.size))
                        Toggle(L("Date Modified"), isOn: columnBinding(.dateModified))
                        Toggle(L("Kind"), isOn: columnBinding(.kind))
                        Toggle(L("Dimensions"), isOn: columnBinding(.dimensions))
                        SettingsCaption(L("Name is always shown. You can also right-click the column header inside Quick Look."))
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Options")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(L("Show Hidden Files"), isOn: $model.folderPreviewSettings.showsHiddenFiles)
                        Toggle(L("Show Icon Previews"), isOn: $model.folderPreviewSettings.showsThumbnails)
                        Toggle(L("Calculate Folder Sizes"), isOn: $model.folderPreviewSettings.calculatesFolderSizes)
                        SettingsCaption(L("Applies to folders and archives (ZIP, RAR, 7z, TAR, GZ, BZ2, XZ) in Finder Quick Look."))
                    }
                }
                .settingsGroupGap()

                LabeledContent(columnLabel("Ignored Extensions")) {
                    IgnoreExtensionsEditorView(group: .archiveFolder, placeholder: "e.g. xz, tar.bz2")
                }
            }
            .formStyle(.columns)
        }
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
