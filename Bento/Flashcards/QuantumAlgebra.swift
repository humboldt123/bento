import SwiftUI

/// Δx² = ⟨(x − ⟨x⟩)²⟩ worked down to ⟨x²⟩ − ⟨x⟩², one legal move at a time.
/// The right side is a flat row of tokens with steady ids, so a move slides them instead of redrawing them.
struct QuantumAlgebra: Equatable {
    enum Factor: String { case two, x, xSquared, mean, meanSquared, one }

    struct Item: Equatable {
        let id: String
        var factor: Factor
    }

    /// One term: sign, what's in front of the average, what's still being averaged
    struct Piece: Equatable {
        let id: String
        let minus: Bool
        var outside: [Item] = []
        var inside: [Item]
    }

    enum Stage { case squared, summed, split, done }

    /// Where a dragged token was let go
    enum Drop: Equatable {
        /// Never left its place
        case home
        /// Just past its own brackets
        case outside
        case onto(String)
        /// Past the =
        case left
        case away
    }

    enum Result: Equatable { case moved, refused(String) }

    private(set) var stage = Stage.squared
    private(set) var pieces = [
        Piece(id: "a", minus: false, inside: [Item(id: "a.x2", factor: .xSquared)]),
        Piece(id: "b", minus: true, inside: [Item(id: "b.2", factor: .two), Item(id: "b.x", factor: .x), Item(id: "b.m", factor: .mean)]),
        Piece(id: "c", minus: false, inside: [Item(id: "c.m2", factor: .meanSquared)]),
    ]

    // MARK: Moves

    mutating func expand() {
        guard stage == .squared else { return }
        stage = .summed
    }

    mutating func split() {
        guard stage == .summed else { return }
        stage = .split
    }

    /// ⟨1⟩ is the whole area under ψ*ψ, which is 1
    mutating func clearOne(_ id: String) -> Bool {
        guard stage == .split, let p = piece(of: id), pieces[p].inside.map(\.factor) == [.one] else { return false }
        pieces[p].inside = []
        return true
    }

    /// Every refusal says why, and only things that are true of the row on screen
    mutating func drop(_ id: String, _ drop: Drop) -> Result {
        guard stage == .split, let p = piece(of: id) else { return .refused("There's nothing to move here.") }
        if let i = pieces[p].inside.firstIndex(where: { $0.id == id }) {
            if let why = whyInside(pieces[p].inside[i].factor, in: p, drop) { return .refused(why) }
            pullOut(i, from: p)
            return .moved
        }
        let factor = pieces[p].outside.first { $0.id == id }!.factor
        guard case .onto(let other) = drop, let target = piece(of: other) else {
            return .refused(whyLoose(factor, in: p, drop))
        }
        let targetFactor = (pieces[target].outside + pieces[target].inside).first { $0.id == other }!.factor
        if target == p {
            if factor == .mean, targetFactor == .mean, pieces[p].inside.isEmpty {
                let two = pieces[p].outside.filter { $0.factor == .two }
                pieces[p].outside = two + [Item(id: other, factor: .meanSquared)]
                return .moved
            }
            if targetFactor == .one { return .refused("$⟨1⟩$ is just $1$. Tap it to clear it.") }
            return .refused(pieces[p].inside.contains { $0.id == other }
                ? "It's already out of the brackets, so leave it out."
                : "These are already multiplied together.")
        }
        if factor == .two { return .refused("The $2$ multiplies its own term, so it can't move to another.") }
        if targetFactor == .xSquared { return .refused(factor == .meanSquared ? Self.lookalike : Self.different) }
        // Between the last two terms, whichever part of the target it landed on
        if !pieces[1].inside.isEmpty { return .refused("First pull the constants out of the middle term.") }
        if pieces[1].outside.map(\.factor) != [.two, .meanSquared] {
            return .refused("First turn $⟨x⟩⟨x⟩$ into $⟨x⟩²$, so the two terms match.")
        }
        switch pieces[2].inside.first?.factor {
        case .one: return .refused("First clear the $⟨1⟩$.")
        case .some: return .refused("First pull $⟨x⟩²$ out of its brackets in the last term.")
        case nil: break
        }
        // −2⟨x⟩² + ⟨x⟩² = −⟨x⟩²
        pieces[1].outside = pieces[1].outside.filter { $0.factor == .meanSquared }
        pieces.remove(at: 2)
        stage = .done
        return .moved
    }

    private static let lookalike = "$⟨x²⟩$ squares first: $0.122 nm²$ here. $⟨x⟩²$ averages first: $0.102 nm²$."
    private static let different = "That's a different term, and these two don't combine."
    private static let crossing = "One factor can't cross the $=$ alone. Only a whole term can, with its sign flipped."

    /// Why a factor can't leave its brackets this way; nil if it can
    private func whyInside(_ factor: Factor, in p: Int, _ drop: Drop) -> String? {
        var target: Factor?
        if case .onto(let other) = drop {
            target = pieces.indices.filter { $0 != p }
                .flatMap { pieces[$0].outside + pieces[$0].inside }.first { $0.id == other }?.factor
        }
        let alike = (factor == .xSquared && target == .meanSquared) || (factor == .meanSquared && target == .xSquared)
        if alike { return Self.lookalike }
        if factor == .one { return "$⟨1⟩$ is just $1$. Tap it to clear it." }
        if factor == .x || factor == .xSquared {
            return "$x$ changes from strip to strip, so it has to stay inside."
        }
        switch drop {
        case .outside: return nil
        case .home: return "It's still inside. Drag it past its own bracket."
        case .left: return Self.crossing
        case .onto, .away: return "Too far. Drop it just outside its own brackets."
        }
    }

    /// Why a factor that's already out can't be dropped on nothing
    private func whyLoose(_ factor: Factor, in p: Int, _ drop: Drop) -> String {
        if drop == .left {
            return pieces[p].outside.count == 1 && pieces[p].inside.isEmpty
                ? "This term could cross with its sign flipped, but keep $Δx²$ alone."
                : Self.crossing
        }
        if factor == .two { return "The $2$ multiplies its own term, so it stays there." }
        return "There's nothing to combine it with there."
    }

    private mutating func pullOut(_ i: Int, from p: Int) {
        let item = pieces[p].inside.remove(at: i)
        if item.factor == .two { pieces[p].outside.insert(item, at: 0) } else { pieces[p].outside.append(item) }
        if pieces[p].inside.isEmpty {
            pieces[p].inside = [Item(id: pieces[p].id + ".one", factor: .one)]
        } else if pieces[p].inside.map(\.factor) == [.x] {
            // What's left is the average of x, which is ⟨x⟩ again
            let x = pieces[p].inside[0]
            pieces[p].inside = []
            pieces[p].outside.append(Item(id: x.id, factor: .mean))
        }
    }

    private func piece(of id: String) -> Int? {
        pieces.firstIndex { ($0.outside + $0.inside).contains { $0.id == id } }
    }

    // MARK: Row of tokens

    struct Token: Equatable, Identifiable {
        enum Look: Equatable { case factor(Factor), open, close, plus, minus, power, paren(String) }
        let id: String
        let look: Look
        /// Piece whose brackets it's in
        var inside: String?
        var movable = false
    }

    var tokens: [Token] {
        var row: [Token] = []
        func add(_ items: [Item], inside: String?, movable: Bool) {
            row += items.map { Token(id: $0.id, look: .factor($0.factor), inside: inside, movable: movable && $0.factor != .one) }
        }
        switch stage {
        case .squared:
            row = [Token(id: "a.open", look: .open), Token(id: "paren(", look: .paren("(")),
                   Token(id: "a.x2", look: .factor(.x)), Token(id: "b.sign", look: .minus),
                   Token(id: "b.m", look: .factor(.mean)), Token(id: "paren)", look: .paren(")")),
                   Token(id: "power", look: .power), Token(id: "c.close", look: .close)]
        case .summed:
            row = [Token(id: "a.open", look: .open)]
            for piece in pieces {
                if piece.id != "a" { row.append(Token(id: piece.id + ".sign", look: piece.minus ? .minus : .plus)) }
                add(piece.inside, inside: nil, movable: false)
            }
            row.append(Token(id: "c.close", look: .close))
        case .split, .done:
            for piece in pieces {
                if piece.id != "a" { row.append(Token(id: piece.id + ".sign", look: piece.minus ? .minus : .plus)) }
                add(piece.outside, inside: nil, movable: stage == .split)
                if !piece.inside.isEmpty {
                    row.append(Token(id: piece.id + ".open", look: .open))
                    add(piece.inside, inside: piece.id, movable: stage == .split)
                    row.append(Token(id: piece.id + ".close", look: .close))
                }
            }
        }
        return row
    }

    /// ⟨1⟩, brackets included
    func isOne(_ token: Token) -> Bool {
        guard stage == .split, let last = pieces.last, last.inside.map(\.factor) == [.one] else { return false }
        return [last.id + ".open", last.id + ".one", last.id + ".close"].contains(token.id)
    }

    /// The definition for a term. x² means ⟨x²⟩ once it has brackets of its own.
    func note(_ token: Token) -> String? {
        switch token.look {
        case .open, .close: return "average"
        case .factor(.x): return "position"
        case .factor(.xSquared): return stage == .summed ? "position" : "meanOfSquare"
        case .factor(.mean): return "mean"
        case .factor(.meanSquared): return "squareOfMean"
        default: return nil
        }
    }

    // MARK: Where a drop landed

    /// Reads the spot generously, since thumbs overshoot
    static func landing(_ token: Token, at point: CGPoint, tokens: [Token], frames: [String: CGRect]) -> Drop {
        func gap(_ r: CGRect) -> CGFloat { max(r.minX - point.x, point.x - r.maxX, 0) }
        let edge = tokens.first.flatMap { frames[$0.id]?.minX } ?? 0
        let others = tokens.filter { other in
            guard case .factor = other.look, other.id != token.id else { return false }
            return token.inside == nil || other.inside != token.inside
        }
        func closest(within reach: CGFloat) -> String? {
            let near = others.compactMap { other in frames[other.id].map { (id: other.id, frame: $0) } }
                .filter { gap($0.frame) <= reach && abs($0.frame.midY - point.y) < 60 }
            return near.min { abs($0.frame.midX - point.x) < abs($1.frame.midX - point.x) }?.id
        }

        guard let piece = token.inside, let open = frames[piece + ".open"], let close = frames[piece + ".close"] else {
            if let home = frames[token.id], home.insetBy(dx: 0, dy: -30).contains(point) { return .home }
            if point.x < edge - 14 { return .left }
            return closest(within: 14).map { .onto($0) } ?? .away
        }
        let brackets = open.union(close)
        if brackets.insetBy(dx: 2, dy: -30).contains(point) { return .home }
        if point.x < edge - 14 { return .left }
        let beyond = gap(brackets), level = abs(brackets.midY - point.y) < 90
        if level, beyond <= 30 { return .outside }
        if let other = closest(within: 0) { return .onto(other) }
        return level && beyond <= 44 ? .outside : .away
    }

    // MARK: Words

    var caption: String {
        switch stage {
        case .squared: "Expand the Square"
        case .summed: "Split the Average"
        case .split: current.map { $0.inside.isEmpty ? "Multiply" : "Pull Out Constants" } ?? "Combine Like Terms"
        case .done: "Uncertainty in Position"
        }
    }

    /// The term being worked on; nil once the last two are ready to combine
    private var current: Piece? {
        if pieces[1].outside.map(\.factor) != [.two, .meanSquared] { return pieces[1] }
        return pieces.count > 2 && !pieces[2].inside.isEmpty ? pieces[2] : nil
    }

    /// The whole equation stays up with only the current term at full strength
    func lit(_ token: Token) -> Bool {
        guard stage == .split else { return true }
        let id = token.id.prefix(1)
        return current.map { $0.id == id } ?? (id != "a")
    }

    var prompt: String {
        switch stage {
        case .squared:
            return "This is the average squared distance from $⟨x⟩$. Tap the square to expand it."
        case .summed:
            return "The average of a sum is the sum of the averages. Tap a tall outer bracket."
        case .split:
            guard let current else { return "These two terms match. Drop one on the other." }
            if current.inside.map(\.factor) == [.one] {
                return "$⟨1⟩$ is the whole area under the curve, which is $1$. Tap it."
            }
            if current.inside.isEmpty { return "Averaging $x$ gave another $⟨x⟩$. Drop one $⟨x⟩$ on the other." }
            if current.id == "c" { return "Now this term. Drag out what's the same in every strip." }
            return "Some factors here are the same in every strip. Drag them out of the brackets."
        case .done:
            return "$Δx$ is the uncertainty in position: $0.139 nm$ for this electron."
        }
    }

    /// ⟨1⟩ is on screen, so the plot can show the area it stands for
    var showsArea: Bool { stage == .split && current?.inside.map(\.factor) == [.one] }

    /// What the plot shows while a finger is on this term
    static func focus(_ factor: Factor?) -> QuantumFocus {
        switch factor {
        case .x, .xSquared: .position
        case .mean, .meanSquared: .average
        case .one: .area
        default: .none
        }
    }
}

// MARK: - View

private struct QuantumFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// The equation: left side and = stay put, terms move under your finger
struct QuantumAlgebraView: View {
    @Binding var algebra: QuantumAlgebra
    /// Whose numbers go under the terms at the end
    let state: QuantumState
    let hold: (QuantumFocus) -> Void
    let refuse: (String) -> Void
    let moved: () -> Void

    private struct Held: Equatable {
        let id: String
        var offset: CGSize
    }

    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.4, bounce: 0.45))) private var held: Held?
    @State private var layout = Layout()
    @Environment(SymbolNoteBoard.self) private var board: SymbolNoteBoard?
    private var frames: [String: CGRect] { layout.frames }

    /// A class, so the gesture reads the newest frames; a plain @State can be a layout behind
    private final class Layout { var frames: [String: CGRect] = [:] }

    private static let space = "quantumEquation"
    /// Δx² at the start of the row, and Δx at the end of it once the algebra is done
    private static let left = "left", right = "right"

    var body: some View {
        GeometryReader { geo in
            // The widest row is 13.7 ems, so it fits a small phone and grows on a big one
            row(size: min(27, geo.size.width / 13.7))
                .frame(height: geo.size.height)
        }
        .frame(height: 84)
        .contentShape(Rectangle())
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(QuantumFrames.self) { [layout] new in
            MainActor.assumeIsolated { layout.frames = new }
        }
        .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .updating($held) { v, held, _ in
                if held == nil {
                    guard let token = nearest(v.startLocation, where: \.movable) else { return }
                    held = Held(id: token.id, offset: .zero)
                }
                held?.offset = v.translation
            }
            .onEnded(finish))
        .onChange(of: held?.offset) { _, drag in
            if let drag, hypot(drag.width, drag.height) >= 8 { board?.close() }
        }
        .onChange(of: held?.id) { _, id in
            hold(QuantumAlgebra.focus(algebra.tokens.first { $0.id == id }.flatMap(factor)))
        }
    }

    private func row(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            QuantumTerm(text: "Δx²", size: size).foregroundStyle(QuantumInk.spread).symbolMark("variance").background(measure(Self.left))
                .accessibilityAction { board?.tap("variance") }
            QuantumTerm(text: "=", size: size).padding(.horizontal, size * MathLine.thick)
            HStack(spacing: 0) {
                ForEach(algebra.tokens) { token in
                    let lifted = held?.id == token.id
                    QuantumTerm(look: token.look, size: size)
                        .symbolMark(hasMove(token) ? "" : algebra.note(token) ?? "")
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { mark(token) }
                        .opacity(lifted || algebra.lit(token) ? 1 : 0.35)
                        .scaleEffect(lifted ? 1.25 : 1)
                        .offset(lifted ? Self.above(held!.offset) : .zero)
                        // Outside the offset, so this measures where the term lives and not where it's been dragged
                        .background(measure(token.id))
                        .zIndex(lifted ? 1 : 0)
                        .transition(.opacity)
                        .accessibilityAction { act(token) }
                }
            }
            Spacer(minLength: 0)
            if algebra.stage == .done {
                QuantumTerm(text: "Δx", size: size)
                    .symbolMark("spread").background(measure(Self.right))
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { number(state.spread, "nm") }
                    .foregroundStyle(QuantumInk.spread)
                    .padding(.trailing, 14)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func measure(_ id: String) -> some View {
        GeometryReader { geo in
            Color.clear.preference(key: QuantumFrames.self, value: [id: geo.frame(in: .named(Self.space))])
        }
    }

    /// Under a term: a grip if it can be dragged, its value once the algebra is done
    @ViewBuilder private func mark(_ token: QuantumAlgebra.Token) -> some View {
        if token.movable {
            Capsule().fill(Color.primary.opacity(0.4)).frame(width: 8, height: 3)
        } else if algebra.stage == .done {
            if factor(token) == .xSquared {
                number(state.meanSquare, "nm²").foregroundStyle(QuantumInk.position)
            } else if factor(token) == .meanSquared {
                number(state.mean * state.mean, "nm²").foregroundStyle(QuantumInk.average)
            }
        }
    }

    private func number(_ value: Double, _ unit: String) -> some View {
        MathLine(String(format: "%.3f ", value) + unit, size: 15)
            .fixedSize()
            .frame(width: 0)
            .offset(y: 10)
    }

    /// A dragged term rides above the thumb so you can see it
    private static func above(_ drag: CGSize) -> CGSize {
        let far = min(1, hypot(drag.width, drag.height) / 16)
        return CGSize(width: drag.width, height: drag.height - 30 * far)
    }

    private func factor(_ token: QuantumAlgebra.Token) -> QuantumAlgebra.Factor? {
        if case .factor(let f) = token.look { f } else { nil }
    }

    /// Terms are thinner than a thumb, so a touch goes to the closest one
    private func nearest(_ point: CGPoint, where fits: (QuantumAlgebra.Token) -> Bool) -> QuantumAlgebra.Token? {
        var best: (token: QuantumAlgebra.Token, gap: CGFloat)?
        for token in algebra.tokens where fits(token) {
            guard let frame = frames[token.id] else { continue }
            let gap = abs(frame.midX - point.x) - frame.width / 2
            if gap < best?.gap ?? 26 { best = (token, gap) }
        }
        return best?.token
    }

    private func finish(_ v: DragGesture.Value) {
        if hypot(v.translation.width, v.translation.height) < 8 {
            tap(v.startLocation)
            return
        }
        guard let token = nearest(v.startLocation, where: \.movable), let home = frames[token.id] else { return }
        let landed = home.offsetBy(dx: v.translation.width, dy: v.translation.height)
        apply(token.id, spot(for: token, landed: landed))
    }

    private func spot(for token: QuantumAlgebra.Token, landed: CGRect) -> QuantumAlgebra.Drop {
        QuantumAlgebra.landing(token, at: CGPoint(x: landed.midX, y: landed.midY), tokens: algebra.tokens, frames: frames)
    }

    private func apply(_ id: String, _ drop: QuantumAlgebra.Drop) {
        var next = algebra
        switch next.drop(id, drop) {
        case .moved:
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { algebra = next }
            moved()
        case .refused(let why):
            refuse(why)
        }
    }

    /// Tapping this does a step of the algebra
    private func hasMove(_ token: QuantumAlgebra.Token) -> Bool {
        switch algebra.stage {
        case .squared: return token.look == .power || token.look == .paren(")") || token.look == .paren("(")
        case .summed: return token.look == .open || token.look == .close
        case .split: return algebra.isOne(token)
        case .done: return false
        }
    }

    /// A move if there's one under the thumb, otherwise the symbol's definition
    private func tap(_ point: CGPoint) {
        for (id, note) in [(Self.left, "variance"), (Self.right, "spread")] {
            if let frame = frames[id], abs(frame.midX - point.x) < frame.width / 2 + 8 { board?.tap(note); return }
        }
        var best: (token: QuantumAlgebra.Token, gap: CGFloat)?
        for token in algebra.tokens {
            guard let frame = frames[token.id], hasMove(token) || algebra.note(token) != nil else { continue }
            // The parts with a move are thin, so they reach a little further
            let gap = abs(frame.midX - point.x) - frame.width / 2 - (hasMove(token) ? 7 : 0)
            if gap < best?.gap ?? 26 { best = (token, gap) }
        }
        guard let token = best?.token else { return }
        if hasMove(token) { act(token) } else if let note = algebra.note(token) { board?.tap(note) }
    }

    /// Tap, or VoiceOver's double tap
    private func act(_ token: QuantumAlgebra.Token) {
        var next = algebra
        switch algebra.stage {
        case .squared: next.expand()
        case .summed: next.split()
        case .split:
            if !next.clearOne(algebra.isOne(token) ? "c.one" : token.id) {
                if token.inside != nil, token.movable { return apply(token.id, .outside) }
                // VoiceOver can't aim, so join whatever it legally can
                for other in algebra.tokens where token.movable && other.id != token.id && factor(other) != nil {
                    var trial = algebra
                    if trial.drop(token.id, .onto(other.id)) == .moved { return apply(token.id, .onto(other.id)) }
                }
                return
            }
        case .done: return
        }
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) { algebra = next }
        moved()
    }
}

/// One symbol, or a few that move together
struct QuantumTerm: View {
    private let text: String
    private var face: MathFace?
    private var ink: Color?
    /// Space on each side, in ems
    private var space: CGFloat = 0
    private let size: CGFloat

    init(text: String, size: CGFloat, face: MathFace? = nil) {
        self.text = text
        self.size = size
        self.face = face
    }

    init(look: QuantumAlgebra.Token.Look, size: CGFloat) {
        self.size = size
        switch look {
        case .factor(.two): text = "2"
        case .factor(.x): (text, ink) = ("x", QuantumInk.position)
        case .factor(.xSquared): (text, ink) = ("x²", QuantumInk.position)
        case .factor(.mean): (text, ink) = ("⟨x⟩", QuantumInk.average)
        case .factor(.meanSquared): (text, ink) = ("⟨x⟩²", QuantumInk.average)
        case .factor(.one): (text, ink) = ("1", QuantumInk.chance)
        case .open: (text, face) = ("⟨", .size1)
        case .close: (text, face) = ("⟩", .size1)
        case .plus: (text, space) = ("+", MathLine.medium)
        case .minus: (text, space) = ("−", MathLine.medium)
        case .power: text = "²"
        case .paren(let s): text = s
        }
    }

    var body: some View {
        MathStrut(size: size) {
            if let ink { line.foregroundStyle(ink) } else { line }
        }
        .padding(.horizontal, size * space)
    }

    private var line: some View { MathLine(text, size: size, face: face).fixedSize() }
}
