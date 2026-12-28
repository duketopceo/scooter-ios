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
    static let tile: CGFloat = 16
}

enum ScooterPalette {
    static let good = Color.green
    static let warning = Color.orange
    static let critical = Color.red
    static let info = Color.blue
    static let accent = Color(red: 0.24, green: 0.95, blue: 0.72)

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

/// Dark graphite and soft mist backdrops give the glass surfaces something to refract.
struct ScooterBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    private var baseColors: [Color] {
        if colorScheme == .dark {
            return [
                Color(red: 0.035, green: 0.050, blue: 0.064),
                Color(red: 0.035, green: 0.090, blue: 0.098),
                Color(red: 0.025, green: 0.035, blue: 0.058),
            ]
        }
        return [
            Color(red: 0.945, green: 0.970, blue: 0.968),
            Color(red: 0.925, green: 0.950, blue: 0.980),
            Color(red: 0.975, green: 0.972, blue: 0.950),
        ]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: baseColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(
                colors: [ScooterPalette.accent.opacity(colorScheme == .dark ? 0.24 : 0.22), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 430
            )
            RadialGradient(
                colors: [ScooterPalette.info.opacity(colorScheme == .dark ? 0.20 : 0.16), .clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }
}

private struct ScooterGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color?

    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            content.glassEffect(
                tint.map { Glass.regular.tint($0.opacity(0.14)) } ?? .regular,
                in: shape
            )
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background((tint ?? Color.clear).opacity(0.10), in: shape)
                .overlay(
                    shape.strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.60),
                        lineWidth: 0.8
                    )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08),
                    radius: 14,
                    y: 6
                )
        }
    }
}

private struct ScooterGlassPillModifier: ViewModifier {
    let tint: Color?
    let prominent: Bool

    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            let glass: Glass = {
                var value = Glass.regular
                if let tint {
                    value = value.tint(tint.opacity(prominent ? 0.82 : 0.14))
                }
                return value.interactive()
            }()
            content.glassEffect(glass, in: Capsule())
        } else if prominent, let tint {
            content
                .background(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.78)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Capsule()
                )
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.34), lineWidth: 0.8))
                .shadow(color: tint.opacity(0.28), radius: 10, y: 5)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .background((tint ?? Color.clear).opacity(0.10), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.18 : 0.62),
                        lineWidth: 0.8
                    )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.08),
                    radius: 10,
                    y: 4
                )
        }
    }
}

extension View {
    /// Liquid Glass on iOS 26, with a matching frosted material fallback on earlier versions.
    func scooterGlass(cornerRadius: CGFloat = ScooterRadius.lg, tint: Color? = nil) -> some View {
        modifier(ScooterGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func scooterGlassPill(tint: Color? = nil, prominent: Bool = false) -> some View {
        modifier(ScooterGlassPillModifier(tint: tint, prominent: prominent))
    }
}

struct ScooterGlassButtonStyle: ButtonStyle {
    var tint: Color = ScooterPalette.accent
    var foreground: Color = .primary
    var prominent = false
    var compact = false
    var expands = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, compact ? ScooterSpacing.md : ScooterSpacing.lg)
            .padding(.vertical, compact ? ScooterSpacing.xs + ScooterSpacing.xxs : ScooterSpacing.sm)
            .frame(maxWidth: expands ? .infinity : nil, minHeight: compact ? 38 : 46)
            .scooterGlassPill(tint: tint, prominent: prominent)
            .opacity(configuration.isPressed ? 0.80 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
