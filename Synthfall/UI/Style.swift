import SwiftUI

extension Font {
    static func wide(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

/// Lettering with an airbrushed horizon line, like the badge on a sports car.
struct ChromeText: View {
    var text: String
    var size: CGFloat

    var body: some View {
        Text(text)
            .font(.wide(size, .black).italic())
            .foregroundStyle(LinearGradient(stops: [
                .init(color: Color(red: 0.20, green: 0.22, blue: 0.75), location: 0.12),
                .init(color: Color(red: 0.45, green: 0.85, blue: 1), location: 0.38),
                .init(color: .white, location: 0.51),
                .init(color: Color(red: 0.16, green: 0.03, blue: 0.32), location: 0.53),
                .init(color: Color(red: 1, green: 0.25, blue: 0.7), location: 0.70),
                .init(color: Color(red: 1, green: 0.88, blue: 0.75), location: 0.90),
            ], startPoint: .top, endPoint: .bottom))
            .shadow(color: .white.opacity(0.7), radius: 0.6)
            .shadow(color: .neonPink.opacity(0.85), radius: size * 0.2)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }
}

struct NeonButton: ButtonStyle {
    var color: Color = .neonPink
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.wide(17))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(filled ? Color(red: 0.08, green: 0, blue: 0.12) : .white)
            .background {
                let shape = RoundedRectangle(cornerRadius: 14)
                if filled {
                    shape.fill(LinearGradient(colors: [.neonGold, color], startPoint: .top, endPoint: .bottom))
                } else {
                    shape.fill(.black.opacity(0.45))
                    shape.strokeBorder(color, lineWidth: 1.5)
                }
            }
            .shadow(color: color.opacity(filled ? 0.7 : 0.4), radius: 14)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Dark glass that keeps text legible over the scenery.
struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 14) { content }
            .padding(24)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.05, green: 0.015, blue: 0.12).opacity(0.86)))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(
                LinearGradient(colors: [.neonCyan.opacity(0.8), .neonPink.opacity(0.8)], startPoint: .top, endPoint: .bottom)))
            .shadow(color: .neonPink.opacity(0.35), radius: 30)
            .padding(24)
    }
}
