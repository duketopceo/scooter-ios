import SwiftUI

/// Spacing scale on a 4-point grid. Use these instead of literal padding values.
enum ScooterSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
}

/// Corner radii shared by cards, badges and controls.
enum ScooterRadius {
    static let sm: CGFloat = 6
    static let md: CGFloat = 12
    static let lg: CGFloat = 20
}

enum ScooterPalette {
    static let good = Color.green
    static let warning = Color.orange
    static let critical = Color.red
    static let info = Color.blue

    /// Battery color thresholds: 60+ good, 20-59 warning, below 20 critical.
    static func battery(_ pct: Int) -> Color {
        if pct >= 60 { return good }
        if pct >= 20 { return warning }
        return critical
    }

    /// SF Symbol name reflecting the battery level, used for the battery icon.
    static func batterySymbol(_ pct: Int) -> String {
        switch pct {
        case ..<10: return "battery.0"
        case 10..<25: return "battery.25"
        case 25..<50: return "battery.50"
        case 50..<75: return "battery.75"
        case 75..<100: return "battery.75"
        default: return "battery.100"
        }
    }
}
