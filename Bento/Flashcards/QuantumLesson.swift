import SwiftUI

/// Where an electron turns up on average, and how spread out it is: ⟨x⟩ and Δx.
/// Follows the end of section 4.4 of Greensite, An Introduction to Quantum Mechanics.
struct QuantumLessonView: View {
    enum Step: Int, CaseIterable {
        case balance, strips, suspects, distances, algebra, levels
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("lessonDone-quantum-spread") private var finished = false

    @State private var index: Int
    @State private var pivot = 0.62
    @State private var added = 0
    @State private var current: Int?
    @State private var tried: Set<Int> = []
    @State private var solved = false
    @State private var reply = ""
    @State private var algebra = QuantumAlgebra()
    @State private var focus = QuantumFocus.none
    @State private var refusals = 0
    @State private var moves = 0
    @State private var answered = false
    @State private var squared: Set<Int> = []
    @State private var guess = QuantumState.level(1).spread
    @State private var guessed = false

    init() { self.init(startingAt: 0) }

    /// Opens partway through, for checking a single screen
    init(startingAt index: Int, algebra: QuantumAlgebra = QuantumAlgebra(), solved: Bool = false) {
        _index = State(initialValue: index)
        _algebra = State(initialValue: algebra)
        _solved = State(initialValue: solved)
        if solved {
            _pivot = State(initialValue: QuantumState.mix.mean)
            _added = State(initialValue: QuantumStrips.count)
            _current = State(initialValue: QuantumStrips.count - 1)
            _answered = State(initialValue: true)
            _squared = State(initialValue: Set(0..<QuantumSquares.count))
        }
    }

    private var step: Step? { Step(rawValue: index) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let step {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { screen(step) }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.vertical, 14)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(index)
                .transition(.push(from: .trailing))
                if solved {
                    Button("Continue", action: next)
                        .buttonStyle(BentoButtonStyle())
                        .padding(.horizontal, 20).padding(.vertical, 10)
                }
            } else {
                ending
            }
        }
        .background(Color.bentoPaper.ignoresSafeArea())
        .symbolNotes(notes)
        .fontDesign(.rounded)
        .sensoryFeedback(.success, trigger: solved) { _, now in now }
        .sensoryFeedback(.selection, trigger: added)
        .sensoryFeedback(.selection, trigger: squared)
        .sensoryFeedback(.success, trigger: answered) { _, now in now }
        .sensoryFeedback(.impact, trigger: moves)
        .sensoryFeedback(.error, trigger: refusals)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .foregroundStyle(.primary)
                .accessibilityLabel("Close")
            HStack(spacing: 4) {
                ForEach(Step.allCases, id: \.self) { s in
                    Capsule()
                        .fill(Color.primary.opacity(s.rawValue < index || (s.rawValue == index && solved) ? 1 : 0.15))
                        .frame(height: 5)
                }
            }
        }
        .padding(.leading, 10).padding(.trailing, 24).padding(.top, 4)
    }

    @ViewBuilder private func screen(_ step: Step) -> some View {
        switch step {
        case .balance: balance
        case .strips: strips
        case .suspects: suspects
        case .distances: distances
        case .algebra: algebraScreen
        case .levels: levels
        }
    }

    private func say(_ s: String) -> some View { SymbolText(s, weight: .medium) }
    private func then(_ s: String) -> some View { SymbolText(s).transition(.opacity) }

    private func solve() {
        guard !solved else { return }
        withAnimation(.snappy) { solved = true; reply = "" }
    }

    private func next() {
        withAnimation(.snappy) {
            index += 1
            solved = false
            tried = []
            reply = ""
            focus = .none
            answered = false
        }
        if step == nil { finished = true }
    }

    // MARK: Definitions

    /// Only symbols that have been introduced by this point, with this screen's values
    private var notes: [SymbolNote] {
        func nm(_ v: Double, _ unit: String = "nm") -> String { String(format: "%.3f ", v) + unit }
        let mix = QuantumState.mix
        // Two values would give away an answer, so they wait until it's in
        let average: String? = switch step {
        case .suspects, .levels: nm(0.5)
        case nil: nil
        default: nm(mix.mean)
        }
        let deviation: String? = switch step {
        case .levels: solved ? nm(QuantumState.level(8).spread) : nil
        case .algebra: nm(mix.spread)
        default: nil
        }
        let here = step == .distances || step == .algebra

        let density = SymbolNote(id: "density", symbol: "ψ*ψ", name: "Probability density",
                                 meaning: "The chance per nanometer of finding the electron at each position.", color: QuantumInk.chance)
        let mean = SymbolNote(id: "mean", symbol: "⟨x⟩", name: "Expectation value",
                              meaning: "The average position of many electrons measured in this state.", value: average, color: QuantumInk.average)
        let position = SymbolNote(id: "position", symbol: "x", name: "Position",
                                  meaning: "Where the electron is found, from $0$ to $1 nm$.", color: QuantumInk.position)
        let sum = SymbolNote(id: "sum", symbol: "∑", name: "Sum", meaning: "Add up what follows, over all 20 strips.")
        let integral = SymbolNote(id: "integral", symbol: "∫", name: "Integral",
                                  meaning: "Add up what follows, over endlessly thin strips.")
        let width = SymbolNote(id: "width", symbol: "dx", name: "Strip width", meaning: "The width of one endlessly thin strip.")
        let level = SymbolNote(id: "level", symbol: "n", name: "Energy level",
                               meaning: "Counts the box's allowed energies. The lowest is $n = 1$.")
        let bracket = SymbolNote(id: "average", symbol: "⟨\u{2009}\u{2009}⟩", name: "Average",
                                 meaning: "The average of what's inside, weighted by the chance at each position.")
        let variance = SymbolNote(id: "variance", symbol: "Δx²", name: "Variance",
                                  meaning: "The average squared distance from $⟨x⟩$.",
                                  value: here ? nm(mix.variance, "nm²") : nil, color: QuantumInk.spread)
        let spread = SymbolNote(id: "spread", symbol: "Δx", name: "Uncertainty in position",
                                meaning: "How spread out the positions are: the square root of $Δx²$.", value: deviation, color: QuantumInk.spread)
        let meanOfSquare = SymbolNote(id: "meanOfSquare", symbol: "⟨x²⟩", name: "Average of the squares",
                                      meaning: "Square every position first, then average.",
                                      value: here ? nm(mix.meanSquare, "nm²") : nil, color: QuantumInk.position)
        let squareOfMean = SymbolNote(id: "squareOfMean", symbol: "⟨x⟩²", name: "Square of the average",
                                      meaning: "Average the positions first, then square that one number.",
                                      value: here ? nm(mix.mean * mix.mean, "nm²") : nil, color: QuantumInk.average)
        switch step {
        case .balance: return solved ? [density, mean] : [density]
        case .strips: return [mean, position, sum] + (solved ? [integral, width, density] : [])
        case .suspects: return [level, mean]
        case .distances: return [mean] + (solved ? [position, variance, bracket] : [])
        case .algebra:
            return [mean, position, variance, bracket, squareOfMean, meanOfSquare] + (algebra.stage == .done ? [spread] : [])
        case .levels: return [level, spread]
        case nil: return [mean, spread, squareOfMean, meanOfSquare]
        }
    }

    // MARK: Balance

    @ViewBuilder private var balance: some View {
        say("Taller means the electron is more likely there. Slide the pivot until the shape balances.")
        VStack(alignment: .leading, spacing: 4) {
            SymbolText("$ψ*ψ$ for an electron in a box $1 nm$ wide", .subheadline, weight: .semibold)
                .foregroundStyle(QuantumInk.chance)
            QuantumBalance(state: .mix, pivot: $pivot, balanced: solved, onBalance: solve)
        }
        .padding(16)
        .bentoCard()
        if solved {
            then("Many electrons measured in this state average $0.320 nm$. That's $⟨x⟩$, the expectation value.")
        }
    }

    // MARK: Strips

    private var total: Double { (0..<added).reduce(0) { $0 + QuantumStrips.product($1, .mix) } }

    @ViewBuilder private var strips: some View {
        say("Drag across. Each strip adds its position times the chance of being there.")
        VStack(alignment: .leading, spacing: 10) {
            QuantumSumEquation(smooth: solved, current: current)
            QuantumStrips(state: .mix, added: added, current: current) { i in
                current = i
                added = max(added, i + 1)
                if added == QuantumStrips.count { solve() }
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if let current, !solved {
                    MathLine(String(format: "%.3f nm", QuantumStrips.middle(current)), size: 15).foregroundStyle(QuantumInk.position)
                    MathLine(" × ", size: 15).padding(.horizontal, 2)
                    MathLine(String(format: "%.3f", QuantumStrips.chance(current, .mix)), size: 15).foregroundStyle(QuantumInk.chance)
                    MathLine(String(format: "= %.3f nm", QuantumStrips.product(current, .mix)), size: 15).padding(.leading, 3)
                }
                Spacer(minLength: 4)
                Text("sum ").font(.subheadline).foregroundStyle(.secondary)
                MathLine(String(format: "%.3f nm", total), size: 16).foregroundStyle(QuantumInk.average)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(height: 24)
        }
        .padding(16)
        .bentoCard()
        if solved {
            then("Same $0.320 nm$. With thinner and thinner strips, the sum $∑$ becomes the integral $∫$.")
        }
    }

    // MARK: Suspects

    @ViewBuilder private var suspects: some View {
        say("60 electrons, all at one energy level $n$, were measured at these dots. Tap that level.")
        QuantumSuspects(solved: solved, tried: tried) { n in
            withAnimation(.snappy) {
                if n == 3 { solve(); return }
                tried.insert(n)
                reply = n == 1
                    ? "$n = 1$ is likely all through the middle. These dots leave two gaps."
                    : "$n = 2$ has no chance at $0.5 nm$. There are dots there."
            }
        }
        if !reply.isEmpty { SymbolText(reply, .body).foregroundStyle(.secondary) }
        if solved { then("Same average, different shapes. You need a second number: the spread.") }
    }

    // MARK: Distances

    private static let answers: [(String, String?)] = [
        ("Zero, but only for symmetric shapes", "This shape isn't symmetric, and it still balanced at $⟨x⟩$."),
        ("Zero, for every shape", nil),
        ("Bigger for wider shapes", "Wider shapes have bigger pluses and bigger minuses. Add them up."),
    ]

    @ViewBuilder private var distances: some View {
        say(answered ? "The minuses cancel the pluses. Tap each distance to square it."
                     : "Take each electron's distance from $⟨x⟩$: minus on the left, plus on the right.")
        QuantumSquares(state: .mix, squared: squared, square: answered && !solved ? { i in
            withAnimation(.spring(duration: 0.5, bounce: 0.2)) { _ = squared.insert(i) }
            if squared.count == QuantumSquares.count { solve() }
        } : nil)
        .padding(16)
        .bentoCard()
        if !answered {
            Text("What is the average of all those distances?").font(.title3.bold())
            ForEach(Self.answers.indices, id: \.self) { i in
                let (label, wrong) = Self.answers[i]
                Button(label) {
                    withAnimation(.snappy) {
                        if let wrong { tried.insert(i); reply = wrong } else { answered = true; reply = "" }
                    }
                }
                .buttonStyle(BentoButtonStyle(prominent: false))
                .disabled(tried.contains(i))
                .opacity(tried.contains(i) ? 0.35 : 1)
            }
            if !reply.isEmpty { SymbolText(reply, .body).foregroundStyle(.secondary) }
        }
        if solved {
            QuantumFirstLine().frame(maxWidth: .infinity).transition(.opacity)
            then("Squares are never negative. Averaged over every position, they give $Δx²$.")
        }
    }

    // MARK: Algebra

    @ViewBuilder private var algebraScreen: some View {
        VStack(alignment: .leading, spacing: 10) {
            QuantumPlot(state: .mix, focus: focus == .none && algebra.showsArea ? .area : focus,
                        band: algebra.stage == .done)
            Divider()
            Text(algebra.caption).font(.caption.bold()).foregroundStyle(.secondary)
            QuantumAlgebraView(algebra: $algebra, state: .mix, hold: { term in
                focus = term
                if term != .none { reply = "" }
            }, refuse: { why in
                refusals += 1
                withAnimation(.snappy) { reply = why }
            }, moved: {
                moves += 1
                withAnimation(.snappy) { reply = "" }
                if algebra.stage == .done { solve() }
            })
        }
        .padding(16)
        .bentoCard()
        .zIndex(1)
        SymbolText(algebra.prompt, weight: .medium)
        if !reply.isEmpty { SymbolText(reply, .body).foregroundStyle(.secondary) }
    }

    // MARK: Levels

    @ViewBuilder private var levels: some View {
        say("At $n = 1$, $Δx = 0.181 nm$. Drag the band to your guess for $n = 8$.")
        VStack(alignment: .leading, spacing: 14) {
            QuantumGuess(state: .level(8), guess: $guess, revealed: solved) { guessed = true }
            VStack(spacing: 6) {
                spreadRow("Your guess", guess, .primary)
                if solved {
                    spreadRow("$n = 8$", QuantumState.level(8).spread, QuantumInk.spread)
                    spreadRow("Equal chance everywhere", QuantumState.even.spread, .gray)
                }
            }
        }
        .padding(16)
        .bentoCard()
        if solved {
            then("At $n = 8$, $Δx$ nearly matches an equal chance everywhere, like a ball bouncing at steady speed.")
        } else {
            Button("Check") { solve() }
                .buttonStyle(BentoButtonStyle())
                .disabled(!guessed)
                .opacity(guessed ? 1 : 0.35)
        }
    }

    private func spreadRow(_ name: String, _ value: Double, _ color: Color) -> some View {
        HStack {
            SymbolText(name, .subheadline, weight: .semibold)
            Spacer()
            SymbolText(String(format: "$Δx = %.3f nm$", value), .subheadline)
        }
        .font(.subheadline.bold())
        .foregroundStyle(color)
    }

    // MARK: End

    private var ending: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            recap("Expectation value $⟨x⟩$", "Average position: position times chance, added over the box.", QuantumInk.average)
            recap("Uncertainty $Δx$", "Spread: the square root of $⟨x²⟩ − ⟨x⟩²$.", QuantumInk.spread)
            recap("Up next", "The lopsided state changes with time, so its $⟨x⟩$ moves. That leads to momentum.", .primary)
            Link("Where this comes from: Greensite, section 4.4",
                 destination: URL(string: "https://stanford.edu/~oas/SI/QM/papers/QMGreensite.pdf")!)
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(BentoButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }

    private func recap(_ name: String, _ line: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            SymbolText(name, weight: .bold, plain: true).foregroundStyle(color)
            SymbolText(line, .body).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Equations with fixed parts

/// ⟨x⟩ = ∑ x × chance, which becomes ∫ x ψ*ψ dx without the = moving
private struct QuantumSumEquation: View {
    let smooth: Bool
    let current: Int?

    private let size: CGFloat = 25

    var body: some View {
        HStack(spacing: 0) {
            term("⟨x⟩", "mean", QuantumInk.average)
            QuantumTerm(text: "=", size: size).padding(.horizontal, size * MathLine.thick)
            QuantumTerm(text: smooth ? "∫" : "∑", size: size, face: .size2)
                .symbolTap(smooth ? "integral" : "sum")
                .padding(.trailing, size * MathLine.thin)
            term("x", "position", QuantumInk.position)
            if smooth {
                term("ψ*ψ", "density", QuantumInk.chance).padding(.horizontal, size * MathLine.thin)
                term("dx", "width", .primary)
            } else {
                QuantumTerm(text: "×", size: size).padding(.horizontal, size * MathLine.medium)
                Text("chance").font(.title3).foregroundStyle(QuantumInk.chance)
            }
        }
        .fixedSize()
        .frame(height: 58)
    }

    private func term(_ text: String, _ note: String, _ color: Color) -> some View {
        QuantumTerm(text: text, size: size).foregroundStyle(color).symbolTap(note)
    }
}

/// Δx² = ⟨(x − ⟨x⟩)²⟩, where the algebra starts
private struct QuantumFirstLine: View {
    private let size: CGFloat = 25

    var body: some View {
        HStack(spacing: 0) {
            QuantumTerm(text: "Δx²", size: size).foregroundStyle(QuantumInk.spread).symbolTap("variance")
            QuantumTerm(text: "=", size: size).padding(.horizontal, size * MathLine.thick)
            ForEach(QuantumAlgebra().tokens) {
                QuantumTerm(look: $0.look, size: size).symbolTap(QuantumAlgebra().note($0) ?? "")
            }
        }
    }
}
