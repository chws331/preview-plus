//
//  DocumentFontSetting+Font.swift
//  PreviewPlus
//

import PreviewCore
import SwiftUI

extension DocumentFontSetting {
    func font(size: CGFloat) -> Font {
        switch self {
        case .system: .system(size: size)
        case .athelas: .custom("Athelas", size: size)
        case .avenirNext: .custom("Avenir Next", size: size)
        case .charter: .custom("Charter", size: size)
        case .georgia: .custom("Georgia", size: size)
        case .iowan: .custom("Iowan Old Style", size: size)
        case .newYork: .system(size: size, design: .serif)
        case .palatino: .custom("Palatino", size: size)
        case .rounded: .system(size: size, design: .rounded)
        case .seravek: .custom("Seravek", size: size)
        case .timesNewRoman: .custom("Times New Roman", size: size)
        case .monospace: .system(size: size, design: .monospaced)
        }
    }
}
