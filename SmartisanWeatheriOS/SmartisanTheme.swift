import SwiftUI

enum SmartisanPalette {
    static func pageGradient(for theme: WeatherTheme, scheme: ColorScheme) -> [Color] {
        let light: (UInt, UInt)
        let dark: (UInt, UInt)
        switch theme {
        case .sunny, .cloud:
            light = (0xE8EEFC, 0xF6FAFF); dark = (0x22272E, 0x2B3442)
        case .rain:
            light = (0xE9ECF1, 0xF4F6FA); dark = (0x20252D, 0x28313C)
        case .snow:
            light = (0xE7EEFC, 0xF3FAFF); dark = (0x242A31, 0x303944)
        case .foggy:
            light = (0xEDEFF3, 0xF6F8FA); dark = (0x272B30, 0x30343A)
        case .haze:
            light = (0xEBEBED, 0xF6F6F7); dark = (0x26262B, 0x302F34)
        case .sandstorm:
            light = (0xF8F6F2, 0xFBF9F7); dark = (0x292722, 0x373129)
        }
        let pair = scheme == .dark ? dark : light
        return [Color(hex: pair.0), Color(hex: pair.1)]
    }

    static func primary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.82) : .black.opacity(0.60)
    }

    static func secondary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.60) : .black.opacity(0.45)
    }

    static func forecastText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white.opacity(0.68) : .black.opacity(0.48)
    }

    static func cardOverlay(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .black.opacity(0.42) : .clear
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x202226) : .white
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255,
            opacity: alpha
        )
    }
}

enum SmartisanMotion {
    static let content = Animation.easeInOut(duration: 0.20)
    static let unit = Animation.timingCurve(0.20, 0.85, 0.30, 1.10, duration: 0.30)
    static let temperature = Animation.timingCurve(0.18, 0.82, 0.22, 1.08, duration: 1.40)
    static let background = Animation.easeInOut(duration: 0.40).delay(0.10)
    static let pager = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.34)
    static let dragSwap = Animation.easeInOut(duration: 0.20)
    static let drop = Animation.easeOut(duration: 0.15)
    static let elasticRebound = Animation.timingCurve(0.16, 0.82, 0.22, 1, duration: 0.25)
}
