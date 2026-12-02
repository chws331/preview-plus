//
//  ThemePresetCard.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

struct ThemePresetCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let preset: ThemePreset
    let isSelected: Bool
    let action: () -> Void

    static let height: CGFloat = 70
    private static let cornerRadius: CGFloat = 14

    var body: some View {
        let activePalette = (colorScheme == .dark ? preset.darkPalette : nil) ?? preset.palette
        let page = Self.color(hex: activePalette.pageBackground)
        let text = Self.color(hex: activePalette.text)

        Button(action: action) {
            VStack(spacing: 4) {
                Text(verbatim: "Aa")
                    .font(preset.font.font(size: 24))
                    .fontWeight(preset.boldText ? .heavy : .semibold)
                    .foregroundStyle(text)
                Text(L("theme_\(preset.name)", default: preset.name))
                    .font(.system(size: 11))
                    .foregroundStyle(text.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: Self.height)
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .fill(page)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L("theme_\(preset.name)", default: preset.name)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private static let resolved: [String: Color] = {
        let hexes = ThemePreset.builtIn.flatMap { preset -> [String] in
            let palettes = [preset.palette, preset.darkPalette].compactMap { $0 }
            return palettes.flatMap { [$0.pageBackground, $0.text] }
        }
        return Dictionary(
            hexes.map { ($0, parse(hex: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
    }()

    private static func color(hex: String) -> Color {
        resolved[hex] ?? parse(hex: hex)
    }

    private static func parse(hex: String) -> Color {
        guard let nsColor = ThemeColorsSetting.color(fromHex: hex) else {
            return .primary
        }
        return Color(nsColor: nsColor)
    }
}
