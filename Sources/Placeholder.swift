import AppKit

/// Logos for accounts without one of their own: the name's initials in a few
/// distinct styles, and a few symbols for accounts like Personal or a side project.
enum Placeholder: Hashable {
    case initials(Int)
    case symbol(Int)

    static let initialsStyles = 3
    static let symbols: [(name: String, help: String)] = [
        ("house.fill", "Home"),
        ("briefcase.fill", "Work"),
        ("building.2.fill", "Company"),
        ("sparkles", "Side project"),
    ]

    static var all: [Placeholder] {
        (0..<initialsStyles).map(Placeholder.initials) + symbols.indices.map(Placeholder.symbol)
    }

    var help: String {
        switch self {
        case .initials: "Initials"
        case .symbol(let i): Self.symbols[i].help
        }
    }

    /// "Lumen Studio" → "LS", "Fieldwork" → "F".
    static func initials(_ name: String) -> String {
        let words = name.split { !$0.isLetter && !$0.isNumber }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }

    /// The logo, at 512 points. Initials need a name; without one they show "?".
    func image(name: String) -> NSImage {
        NSImage(size: NSSize(width: 512, height: 512), flipped: false) { r in
            switch self {
            case .initials(let style): Self.drawInitials(Self.initials(name), style: style, in: r)
            case .symbol(let i): Self.drawSymbol(i, in: r)
            }
            return true
        }
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    private static func fill(_ r: NSRect, _ top: UInt32, _ bottom: UInt32) {
        NSGradient(starting: rgb(top), ending: rgb(bottom))?.draw(in: r, angle: -90)
    }

    private static func drawInitials(_ text: String, style: Int, in r: NSRect) {
        let text = text.isEmpty ? "?" : text
        let two = text.count > 1
        let font: NSFont
        let ink: NSColor
        switch style {
        case 1: // ink and cream, a serif with some weight
            fill(r, 0x2B2E3B, 0x14151C)
            font = .systemFont(ofSize: two ? 220 : 280, weight: .semibold).withDesign(.serif)
            ink = rgb(0xF4E7D3)
        case 2: // teal to green, heavy and rounded
            fill(r, 0x2DD4BF, 0x0F766E)
            font = .systemFont(ofSize: two ? 210 : 270, weight: .heavy).withDesign(.rounded)
            ink = .white
        default: // indigo to violet, clean and bold
            fill(r, 0x6D7CFF, 0x7C3AED)
            font = .systemFont(ofSize: two ? 215 : 270, weight: .bold)
            ink = .white
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .kern: two ? -6 : 0]
        let s = text as NSString
        let size = s.size(withAttributes: attrs)
        // Centre on the capital height, not the line box, so letters sit optically centred.
        let y = r.midY - (font.capHeight / 2) + font.descender
        s.draw(at: NSPoint(x: r.midX - size.width / 2, y: y), withAttributes: attrs)
    }

    private static func drawSymbol(_ i: Int, in r: NSRect) {
        let gradients: [(UInt32, UInt32)] = [(0xFBBF24, 0xEA580C), (0x64748B, 0x1E293B), (0x38BDF8, 0x2563EB), (0xF472B6, 0x8B5CF6)]
        let g = gradients[i % gradients.count]
        fill(r, g.0, g.1)
        let config = NSImage.SymbolConfiguration(pointSize: 230, weight: .semibold)
            .applying(.init(paletteColors: [.white]))
        guard let symbol = NSImage(systemSymbolName: symbols[i].name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        let s = symbol.size
        symbol.draw(in: NSRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height))
    }
}

private extension NSFont {
    func withDesign(_ design: NSFontDescriptor.SystemDesign) -> NSFont {
        fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: pointSize) } ?? self
    }
}
