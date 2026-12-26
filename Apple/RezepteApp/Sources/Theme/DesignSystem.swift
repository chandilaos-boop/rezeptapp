import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Warmes, editoriales Kochbuch-Designsystem – abgestimmt auf `styles/main.css`
/// mit automatischer Hell-/Dunkelmodus-Anpassung für macOS, iOS und iPadOS.
enum RezepteTheme {
    static let canvas = dynamicColor(light: 0xFAF8F4, dark: 0x1A1816)
    static let sidebar = dynamicColor(light: 0xF2EFE9, dark: 0x221F1C)
    static let surface = dynamicColor(light: 0xFFFFFF, dark: 0x2B2724)
    static let surfaceAlt = dynamicColor(light: 0xF6F3ED, dark: 0x332E2A)
    static let hover = dynamicColor(light: 0xECE7DF, dark: 0x3B3530)

    static let borderSubtle = dynamicColor(light: 0xE5E0D8, dark: 0x3E3833)
    static let borderStrong = dynamicColor(light: 0xD2CBC0, dark: 0x524B44)

    static let inkPrimary = dynamicColor(light: 0x1C1917, dark: 0xF5F1EB)
    static let inkSecondary = dynamicColor(light: 0x5C554F, dark: 0xBEB6AC)
    static let inkMuted = dynamicColor(light: 0x8A8178, dark: 0x91887E)

    static let accent = Color(hex: 0xB8432A)
    static let accentSoft = dynamicColor(light: 0xF9ECE8, dark: 0x3F221C)
    static let accentBorder = dynamicColor(light: 0xEBC8BE, dark: 0x6A382D)

    static let sage = dynamicColor(light: 0x386649, dark: 0x6BB585)
    static let sageSoft = dynamicColor(light: 0xEAF2EC, dark: 0x1D3326)
    static let sageBorder = dynamicColor(light: 0xC3DBC9, dark: 0x31543E)

    static let amber = Color(hex: 0xB8741E)
    static let amberSoft = dynamicColor(light: 0xFBF1E1, dark: 0x3D2D16)

    static let danger = Color(hex: 0xB33126)
    static let dangerSoft = dynamicColor(light: 0xFBE9E7, dark: 0x3D1E1C)

    static func serifFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    private static func dynamicColor(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
        #else
        return Color(hex: light)
        #endif
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

#if canImport(UIKit)
private extension UIColor {
    convenience init(hex: UInt32) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
#elseif canImport(AppKit)
private extension NSColor {
    convenience init(hex: UInt32) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
#endif

struct EditorialCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RezepteTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
            )
    }
}

extension View {
    func editorialCard(padding: CGFloat = 16, cornerRadius: CGFloat = 14) -> some View {
        modifier(EditorialCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}
