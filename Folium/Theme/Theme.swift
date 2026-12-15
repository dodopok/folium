import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum Theme {
    static let bg = Color(hex: 0x1A1410)
    static let panel = Color(hex: 0x261E18)
    static let line = Color(hex: 0x3F3229)
    static let cream = Color(hex: 0xF6ECDD)
    static let muted = Color(hex: 0xCDBBA4)
    static let amber = Color(hex: 0xF4B860)
    static let sage = Color(hex: 0x8FB79B)
    static let clay = Color(hex: 0xE7936F)
    static let wood = Color(hex: 0x120D0A)
    static let album = Color(hex: 0xF6E7B4)
    static let albumInk = Color(hex: 0x3A2A12)

    /// Cores das lombadas tipográficas, para quando ainda não há foto.
    static let spinePalette: [Color] = [
        Color(hex: 0x7A3B2E), Color(hex: 0x2F4F4A), Color(hex: 0x8C6A3B), Color(hex: 0x3D3A5C),
        Color(hex: 0x5B2C3F), Color(hex: 0x4B5D3A), Color(hex: 0x9A5A3C), Color(hex: 0x2C4763),
        Color(hex: 0x6B4E71), Color(hex: 0xB08D57), Color(hex: 0x374B3C), Color(hex: 0x7B2D26),
    ]

    static func title(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Fundo da noite aconchegante, respirando devagar.
struct CozyBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let dx = Float(sin(t / 7) * 0.12)
            let dy = Float(cos(t / 9) * 0.10)
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + dx, 0.45 + dy], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1],
                ],
                colors: [
                    Color(hex: 0x1A1410), Color(hex: 0x241A13), Color(hex: 0x1A1410),
                    Color(hex: 0x1F1712), Color(hex: 0x33241A), Color(hex: 0x1C1511),
                    Color(hex: 0x15100D), Color(hex: 0x1D1612), Color(hex: 0x15100D),
                ]
            )
        }
        .ignoresSafeArea()
    }
}

struct CozyCard: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
    }
}

extension View {
    func cozyCard(padding: CGFloat = 16) -> some View { modifier(CozyCard(padding: padding)) }

    /// Fundo padrão de uma tela.
    func cozyScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background { CozyBackground() }
            .foregroundStyle(Theme.cream)
    }
}

/// Botão principal, em cápsula, que afunda ao toque.
struct CozyButtonStyle: ButtonStyle {
    var filled = true
    var wide = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(16, .bold))
            .foregroundStyle(filled ? Theme.bg : Theme.cream)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(filled ? Theme.amber : Theme.line, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Só a microinteração de afundar, sem mudar o visual.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.94
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

struct Chip: View {
    var text: String
    var symbol: String?
    var selected = false

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
            Text(text).font(Theme.text(14, .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .foregroundStyle(selected ? Theme.bg : Theme.cream)
        .background(selected ? Theme.amber : Theme.panel, in: Capsule())
        .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.line, lineWidth: 1))
    }
}

struct LeafChip: View {
    var leaves: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "leaf.fill")
                .foregroundStyle(Theme.sage)
                .symbolEffect(.bounce, value: leaves)
            Text("\(leaves)")
                .font(Theme.text(16, .bold))
                .contentTransition(.numericText(value: Double(leaves)))
                .animation(.snappy, value: leaves)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.panel, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
        .accessibilityLabel("\(leaves) folhas")
    }
}

struct SectionTitle: View {
    var text: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(Theme.title(20))
            Spacer()
            if let detail {
                Text(detail).font(Theme.text(13)).foregroundStyle(Theme.muted)
            }
        }
    }
}
