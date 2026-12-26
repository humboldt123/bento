import SwiftUI

/// What a symbol means. Give a screen its notes with `.symbolNotes(_:)`, then:
/// `SymbolText("...")` makes every noted symbol in a caption tappable, and
/// `.symbolTap("id")` does the same for one drawn on its own. A symbol with no note stays plain.
struct SymbolNote: Equatable, Identifiable {
    let id: String
    /// As it's written in text, e.g. "⟨x⟩"
    let symbol: String
    let name: String
    /// One line, under 15 words
    let meaning: String
    /// Its value for what's on screen, with units
    var value: String?
    var color = Color.primary
}

/// Which note is open on this screen
@MainActor @Observable final class SymbolNoteBoard {
    fileprivate(set) var notes: [String: SymbolNote] = [:]
    fileprivate(set) var open: String?
    /// The last touch was in the bottom half, so the card goes on top
    fileprivate var touchedLow = false
    @ObservationIgnored fileprivate var handled = false

    func has(_ id: String) -> Bool { notes[id] != nil }

    /// Opens a note, or closes it if it's the one that's open
    func tap(_ id: String) {
        guard has(id) else { return }
        handled = true
        open = open == id ? nil : id
    }

    func close() { if open != nil { open = nil } }
}

extension View {
    /// The symbols that can be tapped on this screen, and the card that explains them
    func symbolNotes(_ notes: [SymbolNote]) -> some View { modifier(SymbolNoteHost(notes: notes)) }

    /// Tap to see this symbol's note
    func symbolTap(_ id: String) -> some View { modifier(SymbolTap(id: id, tappable: true)) }

    /// The same underline and highlight, for a view that handles its own touches
    func symbolMark(_ id: String) -> some View { modifier(SymbolTap(id: id, tappable: false)) }
}

private struct SymbolNoteHost: ViewModifier {
    let notes: [SymbolNote]
    @State private var board = SymbolNoteBoard()

    private var table: [String: SymbolNote] { Dictionary(notes.map { ($0.id, $0) }) { $1 } }

    func body(content: Content) -> some View {
        GeometryReader { geo in
            content
                .frame(width: geo.size.width, height: geo.size.height)
                // Alongside everything else, so a tap elsewhere closes the card and still does its job
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    board.touchedLow = tap.location.y > geo.size.height * 0.55
                    Task { @MainActor in
                        if !board.handled { board.close() }
                        board.handled = false
                    }
                })
                .overlay(alignment: board.touchedLow ? .top : .bottom) {
                    if let id = board.open, let note = board.notes[id] {
                        SymbolCard(note: note)
                            .padding(.horizontal, 20).padding(.vertical, 12)
                            .onTapGesture { board.close() }
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: board.open)
        }
        .environment(board)
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == SymbolText.scheme else { return .systemAction }
            board.tap(url.lastPathComponent)
            return .handled
        })
        .onChange(of: table, initial: true) { _, new in
            board.notes = new
            if let id = board.open, new[id] == nil { board.close() }
        }
    }
}

private struct SymbolCard: View {
    let note: SymbolNote

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            MathLine(note.symbol, size: 32).foregroundStyle(note.color).fixedSize()
            VStack(alignment: .leading, spacing: 3) {
                Text(note.name).font(.headline)
                SymbolText(note.meaning, .subheadline, plain: true)
                if let value = note.value {
                    MathLine("\(note.symbol) = \(value)", size: 18).foregroundStyle(note.color)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .bentoCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Closes")
        .accessibilityAddTraits(.isButton)
    }
}

private struct SymbolTap: ViewModifier {
    let id: String
    let tappable: Bool
    @Environment(SymbolNoteBoard.self) private var board: SymbolNoteBoard?

    func body(content: Content) -> some View {
        if let board, let note = board.notes[id] {
            let marked = content
                .overlay(alignment: .bottom) { SymbolDots().padding(.horizontal, 1.5) }
                .background {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(note.color.opacity(board.open == id ? 0.22 : 0))
                        .padding(.vertical, -2)
                }
            if tappable {
                marked
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture { board.tap(id) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(note.name)
            } else {
                marked
            }
        } else {
            content
        }
    }
}

/// Dotted underline: there's a note here
private struct SymbolDots: View {
    var body: some View {
        Path { p in
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: 500, y: 0))
        }
        .stroke(Color.primary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.1, 4]))
        .frame(height: 1.5)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Markdown text with math between dollar signs, `The average is $⟨x⟩ = 0.320 nm$`.
/// Every symbol in the math that has a note is tappable.
struct SymbolText: View {
    static let scheme = "symbol"

    let markdown: String
    /// The text around the math, and its point size
    var style = Font.TextStyle.title3
    var weight = Font.Weight.regular
    private var size: CGFloat {
        switch style {
        case .title3: 20
        case .subheadline: 15
        default: 17
        }
    }
    /// Typeset only, nothing to tap
    var plain = false
    @Environment(SymbolNoteBoard.self) private var board: SymbolNoteBoard?

    init(_ markdown: String, _ style: Font.TextStyle = .title3, weight: Font.Weight = .regular, plain: Bool = false) {
        self.markdown = markdown
        self.style = style
        self.weight = weight
        self.plain = plain
    }

    var body: some View {
        // A screen's .fontDesign(.rounded) would replace KaTeX's fonts, so it's switched off and the words ask for it themselves
        Text(typeset).font(.system(style, design: .rounded, weight: weight)).fontDesign(nil)
    }

    private var typeset: AttributedString {
        var out = AttributedString()
        for (i, part) in markdown.components(separatedBy: "$").enumerated() {
            out += i % 2 == 1 ? math(part) : prose(part)
        }
        return out
    }

    private func prose(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    private func math(_ source: String) -> AttributedString {
        let owners = noted(source)
        // KaTeX's letters are small for their size, so it sets them larger than the text too
        return MathLine.pieces(source).reduce(into: AttributedString()) { out, piece in
            var a = piece.attributed(size: size * 1.12, scales: true)
            if let note = owners[piece.source] {
                a.link = URL(string: "\(Self.scheme):///\(note.id)")
                a.foregroundColor = note.color
                a.underlineStyle = Text.LineStyle(pattern: .dot, color: .secondary)
                if board?.open == note.id { a.backgroundColor = note.color.opacity(0.22) }
            }
            out += a
        }
    }

    /// The note each character belongs to
    private func noted(_ source: String) -> [Int: SymbolNote] {
        guard let board, !plain else { return [:] }
        // Longest first, so ⟨x⟩² isn't read as ⟨x⟩
        let notes = board.notes.values.sorted { $0.symbol.count > $1.symbol.count }
        let text = Array(source)
        var owners: [Int: SymbolNote] = [:], i = 0
        while i < text.count {
            guard let note = notes.first(where: { matches($0.symbol, text[i...]) }) else { i += 1; continue }
            for k in i..<i + note.symbol.count { owners[k] = note }
            i += note.symbol.count
        }
        return owners
    }

    private func matches(_ symbol: String, _ text: ArraySlice<Character>) -> Bool {
        // The n in nm is a unit
        text.starts(with: symbol) && !(symbol == "n" && text.starts(with: "nm"))
    }
}

// MARK: - Math type

/// KaTeX's fonts, so native math matches the cards
enum MathFace: String, CaseIterable {
    case main = "KaTeX_Main-Regular"
    case italic = "KaTeX_Math-Italic"
    case size1 = "KaTeX_Size1-Regular"
    case size2 = "KaTeX_Size2-Regular"
}

/// One line of math written in plain characters, "Δx² = ⟨x²⟩ − ⟨x⟩²", set the way TeX would:
/// italic variables, upright Δ, digits and units, 0.7-size superscripts, TeX's spacing around = and −.
struct MathLine: View {
    struct Piece {
        let text: String
        let face: MathFace
        var scale: CGFloat = 1
        /// How far it's raised, in ems
        var raise: CGFloat = 0
        /// Which character of the source it came from; -1 for spacing
        let source: Int

        func attributed(size: CGFloat, scales: Bool = false) -> AttributedString {
            var a = AttributedString(text)
            a.font = scales ? .custom(face.rawValue, size: size * scale, relativeTo: .body)
                            : .custom(face.rawValue, fixedSize: size * scale)
            if raise != 0 { a.baselineOffset = size * raise }
            return a
        }
    }

    let source: String
    let size: CGFloat
    let face: MathFace?

    /// `face` sets the whole line in one font, for tall brackets and signs
    init(_ source: String, size: CGFloat, face: MathFace? = nil) {
        self.source = source
        self.size = size
        self.face = face
    }

    var body: some View {
        Text(Self.pieces(source, face: face).reduce(into: AttributedString()) { $0 += $1.attributed(size: size) })
            .fontDesign(nil)  // otherwise a rounded screen replaces KaTeX's fonts
    }

    // TeX's thin, medium and thick spaces
    static let thin: CGFloat = 3 / 18, medium: CGFloat = 4 / 18, thick: CGFloat = 5 / 18

    static func pieces(_ source: String, face: MathFace? = nil) -> [Piece] {
        let text = Array(source)
        var out: [Piece] = []
        // KaTeX's space is a quarter em wide
        func space(_ em: CGFloat) { out.append(Piece(text: "\u{A0}", face: .main, scale: em * 4, source: -1)) }
        for (i, c) in text.enumerated() {
            if let face {
                out.append(Piece(text: String(c), face: face, source: i))
                if c == "∫" { space(face == .size2 ? 0.444 : 0.194) }
                continue
            }
            switch c {
            case " ": continue
            case "\u{2009}": space(thin)
            case "²":
                out.append(Piece(text: "2", face: .main, scale: 0.7, raise: 0.413, source: i))
                space(0.05)
            // ψ* is a superscript in TeX
            case "*":
                out.append(Piece(text: "∗", face: .main, scale: 0.7, raise: 0.413, source: i))
                space(0.05)
            case "=":
                if !out.isEmpty { space(thick) }
                out.append(Piece(text: "=", face: .main, source: i))
                if i < text.count - 1 { space(thick) }
            case "+", "−", "×", "⋅":
                // A sign at the front, like −0.2, isn't an operation
                let binary = !out.isEmpty && !"=(".contains(out.last!.text)
                if binary { space(medium) }
                out.append(Piece(text: String(c), face: .main, source: i))
                if binary { space(medium) }
            case "∑", "∫":
                out.append(Piece(text: String(c), face: .size1, source: i))
                // The integral leans past its own width
                if c == "∫" { space(0.194) }
                if i < text.count - 1 { space(thin) }
            case "n" where text[i...].starts(with: "nm"):
                space(thin)
                out.append(Piece(text: "n", face: .main, source: i))
            case "m" where i > 0 && text[i - 1] == "n":
                out.append(Piece(text: "m", face: .main, source: i))
            case _ where c.isLetter && c != "Δ":
                out.append(Piece(text: String(c), face: .italic, source: i))
            default:
                out.append(Piece(text: String(c), face: .main, source: i))
            }
        }
        return out
    }
}

/// Gives any piece of math the same height and baseline, whatever font it's in, so a row of pieces lines up
struct MathStrut: Layout {
    let size: CGFloat
    private var baseline: CGFloat { size * 0.92 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: subviews.first?.sizeThatFits(.unspecified).width ?? 0, height: size * 1.34)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let view = subviews.first else { return }
        let own = view.dimensions(in: .unspecified)[.firstTextBaseline]
        view.place(at: CGPoint(x: bounds.minX, y: bounds.minY + baseline - own), proposal: .unspecified)
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guide == .firstTextBaseline || guide == .lastTextBaseline ? bounds.minY + baseline : nil
    }
}
