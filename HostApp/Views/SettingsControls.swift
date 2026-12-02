//
//  SettingsControls.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

func L(_ key: String.LocalizationValue) -> String {
    String(localized: key)
}

func L(_ key: String, default defaultValue: String) -> String {
    Bundle.main.localizedString(forKey: key, value: defaultValue, table: nil)
}

struct SettingsBoxDescription: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum SettingsIconRole {
    case system
    case feature

    func baseColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .system:
            return Color(nsColor: .systemGray)
        case .feature:
            return Color(nsColor: .systemBlue)
        }
    }
}

struct SettingsIconBadge: View {
    enum Size {
        case sidebar
        case small
        case row
        case hero

        var boxSize: CGFloat {
            switch self {
            case .sidebar: return 22
            case .small: return 24
            case .row: return 26
            case .hero: return 38
            }
        }

        var cornerRadius: CGFloat {
            boxSize * 0.26
        }

        var shadowRadius: CGFloat {
            self == .hero ? 2 : 1
        }
    }

    private struct OpticalMetrics {
        let extentFactor: CGFloat
        let offsetXFactor: CGFloat
        let offsetYFactor: CGFloat
        let weight: Font.Weight

        static let `default` = OpticalMetrics(
            extentFactor: 0.68,
            offsetXFactor: 0,
            offsetYFactor: 0,
            weight: .medium
        )

        static func forSymbol(_ name: String) -> OpticalMetrics {
            switch name {
            case "puzzlepiece.extension.fill":
                return OpticalMetrics(extentFactor: 0.69, offsetXFactor: 0.045, offsetYFactor: 0, weight: .medium)
            case "gearshape.fill":
                return OpticalMetrics(extentFactor: 0.66, offsetXFactor: 0.015, offsetYFactor: 0, weight: .medium)
            case "folder.fill":
                return OpticalMetrics(extentFactor: 0.68, offsetXFactor: 0.015, offsetYFactor: -0.020, weight: .medium)
            case "doc.richtext.fill":
                return OpticalMetrics(extentFactor: 0.67, offsetXFactor: 0, offsetYFactor: 0, weight: .medium)
            case "chevron.left.forwardslash.chevron.right":
                return OpticalMetrics(extentFactor: 0.74, offsetXFactor: 0.005, offsetYFactor: 0, weight: .semibold)
            case "doc.zipper":
                return OpticalMetrics(extentFactor: 0.67, offsetXFactor: 0, offsetYFactor: 0, weight: .medium)
            case "curlybraces":
                return OpticalMetrics(extentFactor: 0.66, offsetXFactor: 0.008, offsetYFactor: 0, weight: .semibold)
            case "tablecells.fill":
                return OpticalMetrics(extentFactor: 0.69, offsetXFactor: 0.020, offsetYFactor: 0, weight: .medium)
            case "cylinder.split.1x2.fill":
                return OpticalMetrics(extentFactor: 0.66, offsetXFactor: 0.020, offsetYFactor: -0.020, weight: .medium)
            default:
                return .default
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    let systemName: String
    let role: SettingsIconRole
    var size: Size = .row

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
        let color = role.baseColor(for: colorScheme)
        let metrics = OpticalMetrics.forSymbol(systemName)
        let glyphExtent = size.boxSize * metrics.extentFactor

        ZStack {
            shape
                .fill(color.gradient)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(0.32),
                                .white.opacity(0.06),
                                .black.opacity(0.10)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
                )
                .shadow(color: .black.opacity(0.12), radius: size.shadowRadius, x: 0, y: 0.5)

            Image(systemName: systemName)
                .resizable()
                .scaledToFit()
                .fontWeight(metrics.weight)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.14), radius: 0.5, x: 0, y: 0.5)
                .frame(width: glyphExtent, height: glyphExtent)
                .offset(
                    x: size.boxSize * metrics.offsetXFactor,
                    y: size.boxSize * metrics.offsetYFactor
                )
        }
        .frame(width: size.boxSize, height: size.boxSize)
        .accessibilityHidden(true)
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

struct SettingsSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var display: (Double) -> String = { "\(Int($0.rounded()))%" }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Group {
                    if let step {
                        Slider(value: $value, in: range, step: step)
                    } else {
                        Slider(value: $value, in: range)
                    }
                }
                .labelsHidden()
                .frame(width: 180)

                Text(display(value))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 48, alignment: .trailing)
            }
        }
    }
}
