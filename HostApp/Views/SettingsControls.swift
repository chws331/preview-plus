//
//  SettingsControls.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

func L(_ key: String.LocalizationValue, default defaultValue: String? = nil) -> String {
    if let defaultValue {
        return NSLocalizedString(String(describing: key), value: defaultValue, comment: "")
    }
    return String(localized: key)
}

func columnLabel(_ key: String.LocalizationValue) -> String {
    String(localized: key)
}

struct SettingsCaption: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: 420, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func settingsGroupGap() -> some View {
        padding(.bottom, 12)
    }
}

extension AppearanceMode {
    var settingsTitle: String {
        switch self {
        case .automatic: return L("Automatic")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }
}

struct AppearanceOptionView: View {
    let title: String
    let mode: AppearanceMode
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                switch mode {
                case .automatic:
                    HStack(spacing: 0) {
                        thumbnail(isDark: false).frame(width: 40).clipped()
                        thumbnail(isDark: true).frame(width: 40).clipped()
                    }
                case .light:
                    thumbnail(isDark: false)
                case .dark:
                    thumbnail(isDark: true)
                }
            }
            .frame(width: 80, height: 52)
            .clipShape(.rect(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: isSelected ? 2.5 : 1)
            )

            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(isSelected ? .primary : .secondary)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func thumbnail(isDark: Bool) -> some View {
        let windowBackground = isDark ? Color(white: 0.15) : Color(white: 0.92)
        let pageBackground = isDark ? Color(white: 0.1) : Color.white
        let textColor = isDark ? Color(white: 0.30) : Color(white: 0.72)

        ZStack(alignment: .topLeading) {
            Rectangle().fill(windowBackground)
            VStack(alignment: .leading, spacing: 3) {
                RoundedRectangle(cornerRadius: 1.5).fill(textColor).frame(width: 44, height: 4)
                RoundedRectangle(cornerRadius: 1.5).fill(textColor.opacity(0.7)).frame(width: 56, height: 3)
                RoundedRectangle(cornerRadius: 1.5).fill(textColor.opacity(0.7)).frame(width: 36, height: 3)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(pageBackground)
            .clipShape(.rect(cornerRadius: 4))
            .padding(6)
        }
    }
}
