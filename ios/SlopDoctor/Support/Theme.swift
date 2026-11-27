import SwiftUI
import UIKit

/// The web app's look (src/app.css): black ink on white, inverted in dark mode, 2pt rules,
/// square corners, heavy uppercase labels, and primary colours only where they mean a status.
enum Theme {
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(hex: 0x111111) : UIColor(hex: 0xFFFFFF)
    })
    static let ink = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(hex: 0xF5F5F2) : UIColor(hex: 0x000000)
    })
    /// Empty photo slots.
    static let blank = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(hex: 0x2A2A2A) : UIColor(hex: 0xE9E9E9)
    })
    static let red = Color(uiColor: UIColor(hex: 0xFF4136))
    static let yellow = Color(uiColor: UIColor(hex: 0xFFC72C))
    static let green = Color(uiColor: UIColor(hex: 0x2ECC40))

    static let rule: CGFloat = 2
    static let gutter: CGFloat = 20

    static func color(for status: CaseStatus) -> Color {
        switch status {
        case .spotted: red
        case .treating: yellow
        case .cured: green
        case .unknown: blank
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Text styles

extension View {
    /// Small bold uppercase caption: field labels and metadata (`.label` on the web).
    func capsLabel() -> some View {
        font(.caption.weight(.bold)).textCase(.uppercase)
    }

    /// Page heading (`h1`).
    func pageHeading() -> some View {
        font(.title2.weight(.black)).textCase(.uppercase)
    }

    /// Section heading (`h2`).
    func sectionHeading() -> some View {
        font(.subheadline.weight(.black)).textCase(.uppercase)
    }

    /// A 2pt square border in the ink colour.
    func inkBorder() -> some View {
        overlay(Rectangle().strokeBorder(Theme.ink, lineWidth: Theme.rule))
    }

    /// Text inputs: bordered, square, at least 44pt tall.
    func inkField() -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Theme.background)
            .inkBorder()
    }
}

/// A horizontal 2pt rule.
struct Rule: View {
    var body: some View {
        Theme.ink.frame(height: Theme.rule).accessibilityHidden(true)
    }
}

/// A vertical 2pt rule.
struct VRule: View {
    var body: some View {
        Theme.ink.frame(width: Theme.rule).accessibilityHidden(true)
    }
}

// MARK: - Buttons

struct InkButtonStyle: ButtonStyle {
    enum Variant: Sendable {
        case solid, ghost, danger
    }

    var variant: Variant = .solid

    func makeBody(configuration: Configuration) -> some View {
        InkButtonBody(configuration: configuration, variant: variant)
    }
}

private struct InkButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let variant: InkButtonStyle.Variant
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.caption.weight(.bold))
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 36)
            .foregroundStyle(foreground)
            .background(background)
            .inkBorder()
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }

    private var pressed: Bool { configuration.isPressed }

    private var foreground: Color {
        switch variant {
        case .solid: pressed ? Theme.ink : Theme.background
        case .ghost: pressed ? Theme.background : Theme.ink
        case .danger: pressed ? Color.black : Theme.ink
        }
    }

    private var background: Color {
        switch variant {
        case .solid: pressed ? Theme.background : Theme.ink
        case .ghost: pressed ? Theme.ink : Theme.background
        case .danger: pressed ? Theme.red : Theme.background
        }
    }
}

extension ButtonStyle where Self == InkButtonStyle {
    static var ink: InkButtonStyle { InkButtonStyle(variant: .solid) }
    static var inkGhost: InkButtonStyle { InkButtonStyle(variant: .ghost) }
    static var inkDanger: InkButtonStyle { InkButtonStyle(variant: .danger) }
}

/// Small underlined uppercase text button, for Edit/Delete in the treatment log.
struct TextLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.bold))
            .textCase(.uppercase)
            .underline()
            .foregroundStyle(Theme.ink)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
    }
}

// MARK: - Status marks

/// Circle (spotted), triangle (in treatment) or square (cured), drawn on the web's 28-unit grid.
struct StatusShape: Shape {
    let status: CaseStatus

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 28
        let originX = rect.midX - 14 * unit
        let originY = rect.midY - 14 * unit
        var path = Path()
        switch status {
        case .treating:
            path.move(to: CGPoint(x: originX + 14 * unit, y: originY + 3 * unit))
            path.addLine(to: CGPoint(x: originX + 26 * unit, y: originY + 24.5 * unit))
            path.addLine(to: CGPoint(x: originX + 2 * unit, y: originY + 24.5 * unit))
            path.closeSubpath()
        case .cured:
            path.addRect(CGRect(x: originX + 3.5 * unit, y: originY + 3.5 * unit, width: 21 * unit, height: 21 * unit))
        case .spotted, .unknown:
            path.addEllipse(in: CGRect(x: originX + 3 * unit, y: originY + 3 * unit, width: 22 * unit, height: 22 * unit))
        }
        return path
    }
}

/// The status shape in its colour with an outline. Decorative: pair it with a text label.
struct StatusMark: View {
    let status: CaseStatus
    var size: CGFloat = 14
    var outline: Color = Theme.ink

    var body: some View {
        StatusShape(status: status)
            .fill(Theme.color(for: status))
            .overlay(
                StatusShape(status: status)
                    .stroke(outline, style: StrokeStyle(lineWidth: max(1.5, 2.5 * size / 28), lineJoin: .miter))
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Black text on a colour: status badges and the Fixed / Didn't work tags.
struct Badge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold))
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(Color.black)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(color)
    }
}

struct StatusBadge: View {
    let status: CaseStatus

    var body: some View {
        Badge(text: status.label, color: Theme.color(for: status))
            .accessibilityLabel("Status: \(status.label)")
    }
}

/// A server or validation message: bold black on red.
struct ErrorText: View {
    let message: String

    var body: some View {
        Text(verbatim: message)
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.black)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.red)
    }
}

/// The red cross from the web header.
struct CrossShape: Shape {
    func path(in rect: CGRect) -> Path {
        // M8.5 0h7v8.5H24v7h-8.5V24h-7v-8.5H0v-7h8.5z on a 24-unit grid
        let unit = min(rect.width, rect.height) / 24
        let x = rect.midX - 12 * unit
        let y = rect.midY - 12 * unit
        let points: [(CGFloat, CGFloat)] = [
            (8.5, 0), (15.5, 0), (15.5, 8.5), (24, 8.5), (24, 15.5), (15.5, 15.5),
            (15.5, 24), (8.5, 24), (8.5, 15.5), (0, 15.5), (0, 8.5), (8.5, 8.5),
        ]
        var path = Path()
        path.addLines(points.map { CGPoint(x: x + $0.0 * unit, y: y + $0.1 * unit) })
        path.closeSubpath()
        return path
    }
}

struct BrandMark: View {
    var body: some View {
        HStack(spacing: 8) {
            CrossShape()
                .fill(Theme.red)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text("Slop Doctor")
                .font(.headline.weight(.black))
                .textCase(.uppercase)
                .lineLimit(1)
                .foregroundStyle(Theme.ink)
        }
        // Toolbars compress their items; the name should never be cut to "S…".
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
