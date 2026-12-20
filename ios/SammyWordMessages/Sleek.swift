import SwiftUI

/// Sleek: the samarei.com look, opt-in (Pixel stays the default). Saved per
/// device as "sw-theme" = "sleek" | "pixel", the same key the web app uses.
///
/// Nothing on a screen knows about it: the pixel kit's primitives
/// (`PixelText`, `PixelSprite`, `PixelBox`/`pixelBox`, `PixelButtonStyle`,
/// `PixelDisc`, `PixelSky` and `Pixel`'s colors and fonts) check `Look.sleek`
/// and draw these instead. The root views rebuild when the setting changes.
/// Chat bubbles (`ScoreImageRenderer`) keep the pixel art, since friends may
/// be on either look. Mirrors `src/sleek.css`.
///
/// Like samarei.com: a white page, black serif (New York) headings in
/// lowercase, small UI text in the system sans, white cards with a gray
/// hairline and 8pt corners and no shadows, tiny uppercase gray labels, and
/// Sam's green → teal → lavender gradient used sparingly (button borders and
/// labels, the game of the day, the word that matters).
enum Look {
    static let key = "sw-theme"
    static var sleek: Bool { UserDefaults.standard.string(forKey: key) == "sleek" }
}

enum Clean {
    static let text = Color.black
    static let body = Color(hex: 0x374151)      // gray-700
    static let dim = Color(hex: 0x6B7280)       // gray-500
    static let label = Color(hex: 0x9CA3AF)     // gray-400
    static let line = Color(hex: 0xE5E7EB)      // gray-200
    static let line2 = Color(hex: 0xD1D5DB)     // gray-300
    static let wash = Color(hex: 0xF9FAFB)      // gray-50
    static let teal = Color(hex: 0x36A3A0)
    static let green = Color(hex: 0x4F9E6C)

    /// samarei.com's --creative-gradient and --creative-gradient-light.
    static let gradient = LinearGradient(colors: [Color(hex: 0x6FB98A), Color(hex: 0x36A3A0), Color(hex: 0x9B8CF2)],
                                         startPoint: .leading, endPoint: .trailing)
    static let pastel = LinearGradient(colors: [Color(hex: 0xD6EEDD), Color(hex: 0xC9EBE8), Color(hex: 0xE3DDFC)],
                                       startPoint: .leading, endPoint: .trailing)
    static let fire = LinearGradient(colors: [Color(hex: 0xFFC46B), Color(hex: 0xF0703C)],
                                     startPoint: .top, endPoint: .bottom)
}

/// What a box looks like in Sleek, read from its pixel palette.
enum CleanStyle: Equatable {
    case card, button, featured, selected, right, wrong
    case tint(UInt)

    init(_ palette: PixelPalette) {
        switch palette.fillHex {
        case 0x3FBF6F: self = .button                    // Pixel.button
        case 0x2E2358: self = .featured                  // Pixel.featured
        case 0x241E4A, 0x1C173B, 0x4A4870: self = .card  // Pixel.panel, Pixel.row, a Word Hunt tile
        case 0x7AB8F5: self = .selected                  // a selected Word Hunt tile
        case 0x2E9E5B: self = .right                     // right answer
        case 0xB83A44: self = .wrong                     // wrong answer
        default: self = .tint(palette.fillHex)
        }
    }
}

/// The Sleek `PixelBox`: a white card with a hairline (or gradient) border.
struct CleanBox: View {
    var style: CleanStyle
    var pressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style == .button ? 6 : 8, style: .continuous)
        ZStack {
            switch style {
            case .button:
                shape.fill(pressed ? AnyShapeStyle(Clean.pastel) : AnyShapeStyle(Color.white))
                shape.strokeBorder(Clean.gradient, lineWidth: 1.5)
            case .featured:
                shape.fill(Color.white)
                shape.strokeBorder(Clean.gradient, lineWidth: 1.5)
            case .card:
                shape.fill(pressed ? Clean.wash : Color.white)
                shape.strokeBorder(Clean.line, lineWidth: 1)
            case .selected:
                shape.fill(Clean.pastel)
                shape.strokeBorder(Clean.gradient, lineWidth: 1.5)
            case .right:
                shape.fill(Color(hex: 0xEEF8F1))
                shape.strokeBorder(Color(hex: 0x6FB98A), lineWidth: 1)
            case .wrong:
                shape.fill(Color(hex: 0xFEF2F2))
                shape.strokeBorder(Color(hex: 0xFCA5A5), lineWidth: 1)
            case let .tint(hex):
                shape.fill(Color(hex: hex).opacity(0.1))
                shape.strokeBorder(Color(hex: hex).opacity(0.6), lineWidth: 1)
            }
        }
        .scaleEffect(pressed && style == .button ? 0.99 : 1)
        .animation(.easeOut(duration: 0.1), value: pressed)
    }
}

/// Text inside a primary button gets samarei's gradient label; `PixelButtonStyle` says so.
private struct OnButtonKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var onButton: Bool {
        get { self[OnButtonKey.self] }
        set { self[OnButtonKey.self] = newValue }
    }
}

/// The Sleek `PixelText`. Big text is a lowercase serif heading; small text in
/// gold or muted is a tiny uppercase gray label; button labels are lowercase
/// sans in the gradient. Play arrows and stars go (the layout says enough).
struct CleanText: View {
    let text: String
    let scale: CGFloat
    let color: Color
    @Environment(\.onButton) private var onButton

    private var shown: String {
        if text == "▶" { return "→" }
        if text == "◀" { return "←" }
        return text.replacingOccurrences(of: "▶", with: "").replacingOccurrences(of: "★", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        if shown.isEmpty {
            EmptyView()
        } else if onButton {
            Text(shown.lowercased())
                .font(.system(size: max(14, scale * 6), weight: .medium))
                .foregroundStyle(Clean.gradient)
                .lineLimit(1)
                .fixedSize()
        } else if scale >= 2.5 {
            Text(shown.lowercased())
                .font(.system(size: scale * 7.2, weight: .regular, design: .serif))
                .tracking(-0.2)
                .foregroundStyle(heading)
                .lineLimit(1)
                .fixedSize()
        } else if color == Pixel.gold || color == Pixel.muted {
            Text(shown.uppercased())
                .font(.system(size: min(max(scale * 5.5, 10), 13), weight: .medium))
                .tracking(1.6)
                .foregroundColor(Clean.label)
                .lineLimit(1)
                .fixedSize()
        } else {
            Text(shown.uppercased())
                .font(.system(size: min(max(scale * 6, 11), 15), weight: .medium))
                .tracking(1)
                .foregroundColor(color == Pixel.cream ? Clean.text : color)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var heading: AnyShapeStyle {
        if color == Pixel.gold { return AnyShapeStyle(Clean.gradient) }
        if color == Pixel.cream || color == Pixel.ink { return AnyShapeStyle(Clean.text) }
        return AnyShapeStyle(color)
    }
}

/// The Sleek `PixelSprite` for art with a symbol: the game's SF Symbol in the
/// gradient (no frame); the flame in warm orange.
struct CleanIcon: View {
    let symbol: String
    let game: Bool
    let side: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .foregroundStyle(game ? AnyShapeStyle(Clean.gradient) : AnyShapeStyle(Clean.fire))
            .frame(width: side * (game ? 0.62 : 0.8), height: side * (game ? 0.62 : 0.9))
            .frame(width: side, height: side)
    }
}

/// The Sleek `PixelSky`: white.
struct CleanSky: View {
    var body: some View {
        Color.white.ignoresSafeArea()
    }
}

/// pixel · sleek, top right of the home screens.
struct LookToggle: View {
    @AppStorage(Look.key) private var look = "pixel"

    var body: some View {
        HStack(spacing: 10) {
            ForEach(["pixel", "sleek"], id: \.self) { option in
                let on = look == option
                Button {
                    look = option
                } label: {
                    Text(option)
                        .font(.system(size: 14))
                        .underline(on)
                        .foregroundColor(on ? (Look.sleek ? Clean.text : Color(hex: 0xFFC94A))
                                            : (Look.sleek ? Clean.label : Color(hex: 0xA59CD6)))
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Look")
    }
}

extension Game {
    /// The SF Symbol that stands in for this game's sprite in Sleek.
    var symbol: String {
        switch self {
        case .wordHunt: return "textformat.abc"
        case .flagMatch: return "flag"
        case .captionMeme: return "photo.artframe"
        case .reels: return "play.rectangle.on.rectangle"
        case .screenplay: return "film"
        case .books: return "books.vertical"
        case .magnitudle: return "number"
        case .hundredOfUs: return "globe.americas"
        }
    }
}
