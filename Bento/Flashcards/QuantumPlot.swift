import SwiftUI

/// One color per quantity, the same in the equation, the plot and the words
enum QuantumInk {
    static let position = Color(light: Color(red: 0.80, green: 0.33, blue: 0.10), dark: Color(red: 1.00, green: 0.62, blue: 0.36))
    static let average = Color(light: Color(red: 0.10, green: 0.40, blue: 0.85), dark: Color(red: 0.45, green: 0.70, blue: 1.00))
    static let chance = Color(light: Color(red: 0.05, green: 0.50, blue: 0.33), dark: Color(red: 0.38, green: 0.83, blue: 0.60))
    static let spread = Color(light: Color(red: 0.48, green: 0.27, blue: 0.78), dark: Color(red: 0.78, green: 0.62, blue: 1.00))
}

/// An electron in a 1 nm box, so x runs from 0 to 1 in nanometers
enum QuantumState: Equatable {
    /// Levels 1 and 2 in equal parts, at the instant they add up on the left
    case mix
    case level(Int)
    /// The same chance everywhere in the box
    case even

    /// ψ*ψ, per nanometer
    func density(_ x: Double) -> Double {
        guard x > 0, x < 1 else { return 0 }
        switch self {
        case .mix:
            let s = sin(.pi * x) + sin(2 * .pi * x)
            return s * s
        case .level(let n):
            let s = sin(Double(n) * .pi * x)
            return 2 * s * s
        case .even: return 1
        }
    }

    /// ⟨x⟩ in nm
    var mean: Double {
        switch self {
        case .mix: 0.5 - 16 / (9 * .pi * .pi)
        case .level, .even: 0.5
        }
    }

    /// ⟨x²⟩ in nm²
    var meanSquare: Double {
        func level(_ n: Double) -> Double { 1 / 3 - 1 / (2 * .pi * .pi * n * n) }
        switch self {
        case .mix: return (level(1) + level(2)) / 2 - 16 / (9 * .pi * .pi)
        case .level(let n): return level(Double(n))
        case .even: return 1 / 3
        }
    }

    var variance: Double { meanSquare - mean * mean }
    var spread: Double { variance.squareRoot() }

    /// Chance of finding it between a and b (Simpson's rule)
    func chance(_ a: Double, _ b: Double) -> Double {
        let n = 20, h = (b - a) / Double(n)
        var sum = density(a) + density(b)
        for i in 1..<n { sum += density(a + Double(i) * h) * (i % 2 == 1 ? 4 : 2) }
        return sum * h / 3
    }

    /// Positions of `count` electrons all in this state, the same every time
    func measurements(_ count: Int) -> [Double] {
        var seed: UInt64 = 7
        return (0..<count).map { _ in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            var left = Double(seed >> 11) / Double(UInt64(1) << 53)
            var x = 0.0
            while x < 1 {
                left -= density(x + 0.001) * 0.002
                if left <= 0 { break }
                x += 0.002
            }
            return min(x + 0.001, 0.999)
        }
    }
}

/// ψ*ψ filled in, up to `end`
struct QuantumCurve: Shape {
    let state: QuantumState
    var peak = 3.2
    var closed = true

    func path(in rect: CGRect) -> Path {
        Path { p in
            for i in 0...200 {
                let x = Double(i) / 200
                let point = CGPoint(x: rect.minX + rect.width * x,
                                    y: rect.maxY - rect.height * min(1, state.density(x) / peak))
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            if closed { p.closeSubpath() }
        }
    }
}

struct QuantumTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

/// Tick labels under a plot
struct QuantumAxis: View {
    var body: some View {
        ZStack {
            MathLine("0", size: 15).frame(maxWidth: .infinity, alignment: .leading)
            MathLine("0.5", size: 15)
            MathLine("1 nm", size: 15).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(.secondary)
    }
}

// MARK: - Balance

/// The shape sits on a beam. Slide the pivot; it tips toward its heavier side until it balances.
struct QuantumBalance: View {
    let state: QuantumState
    @Binding var pivot: Double
    let balanced: Bool
    let onBalance: () -> Void

    @GestureState private var grab: Double?

    /// Torque about the pivot is ⟨x⟩ − pivot
    private var tilt: Angle {
        balanced ? .zero : .degrees(max(-13, min(13, (state.mean - pivot) * 50)))
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let beam = geo.size.height - 74
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    QuantumCurve(state: state)
                        .fill(QuantumInk.chance.opacity(0.25))
                        .overlay(QuantumCurve(state: state).stroke(QuantumInk.chance, lineWidth: 2.5))
                        .frame(height: beam - 24)
                    Capsule().fill(Color.primary).frame(height: 4)
                }
                .frame(width: w, height: beam, alignment: .bottom)
                .rotationEffect(tilt, anchor: UnitPoint(x: pivot, y: 1))
                .animation(.spring(duration: 0.35, bounce: 0.3), value: tilt)

                QuantumTriangle()
                    .fill(balanced ? QuantumInk.average : Color.primary)
                    .frame(width: 34, height: 30)
                    .position(x: w * pivot, y: beam + 15)
                if !balanced {
                    HStack(spacing: 40) {
                        Image(systemName: "chevron.left")
                        Image(systemName: "chevron.right")
                    }
                    .font(.headline)
                    .position(x: w * pivot, y: beam + 18)
                }
                SymbolText(String(format: balanced ? "$⟨x⟩ = %.3f nm$" : "$%.3f nm$", pivot), .body)
                    .foregroundStyle(balanced ? QuantumInk.average : .primary)
                    .fixedSize()
                    .position(x: min(max(w * pivot, 62), w - 62), y: beam + 48)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 1)
                .updating($grab) { _, start, _ in if start == nil { start = pivot } }
                .onChanged { move($0, width: w) }
                .onEnded { _ in if !balanced { settle(pivot, snap: 0.02) } },
                including: balanced ? .none : .all)
        }
        .frame(height: 250)
        .padding(.horizontal, 6)
        .accessibilityElement()
        .accessibilityLabel("Pivot")
        .accessibilityValue(String(format: "%.2f nanometers", pivot))
        .accessibilityAdjustableAction { direction in
            guard !balanced else { return }
            settle(pivot + (direction == .increment ? 0.02 : -0.02), snap: 0.011)
        }
    }

    private func move(_ v: DragGesture.Value, width: CGFloat) {
        guard !balanced else { return }
        settle((grab ?? pivot) + v.translation.width / width, snap: 0.006)
    }

    private func settle(_ x: Double, snap: Double) {
        pivot = min(1, max(0, x))
        if abs(pivot - state.mean) < snap {
            pivot = state.mean
            onBalance()
        }
    }
}

// MARK: - Strips

/// The same shape cut into strips. Dragging across adds each strip's position × chance to a bar
/// on the same scale, so the finished bar ends at ⟨x⟩.
struct QuantumStrips: View {
    static let count = 20
    let state: QuantumState
    let added: Int
    let current: Int?
    let add: (Int) -> Void

    private var done: Bool { added == Self.count }

    static func middle(_ i: Int) -> Double { (Double(i) + 0.5) / Double(count) }
    static func chance(_ i: Int, _ state: QuantumState) -> Double {
        state.chance(Double(i) / Double(count), Double(i + 1) / Double(count))
    }
    static func product(_ i: Int, _ state: QuantumState) -> Double { middle(i) * chance(i, state) }

    /// Strips count in order: a drag has to begin on one already added or the next one, then fills all it passes
    static func reach(from start: Int, to now: Int, added: Int) -> Int {
        start <= added ? max(added, now + 1) : added
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let slot = geo.size.width / CGFloat(Self.count)
                ZStack(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<Self.count, id: \.self) { i in
                            Rectangle()
                                .fill(QuantumInk.chance.opacity(i == current ? 1 : (i < added ? 0.45 : 0.1)))
                                .overlay(Rectangle().stroke(Color(.systemBackground), lineWidth: 1))
                                .frame(width: slot, height: max(1, geo.size.height * Self.chance(i, state) * Double(Self.count) / 3.2))
                        }
                    }
                    QuantumCurve(state: state, closed: false).stroke(QuantumInk.chance, lineWidth: 2.5)
                    Rectangle().fill(Color.primary).frame(height: 2)
                    if let current, !done {
                        Capsule().fill(QuantumInk.position)
                            .frame(width: slot * (CGFloat(current) + 0.5), height: 5)
                            .offset(y: 5)
                    }
                    if done {
                        Rectangle().fill(QuantumInk.average).frame(width: 2.5)
                            .offset(x: geo.size.width * state.mean - 1.25)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.bold())
                            .foregroundStyle(Color(.systemBackground))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.primary))
                            .position(x: max(14, slot * (CGFloat(added) + 0.5)), y: geo.size.height - 26)
                    }
                }
                .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let start = strip(v.startLocation.x, slot), now = strip(v.location.x, slot)
                    // The handle is wider than a strip, so a touch beside the next one still counts
                    let reach = Self.reach(from: max(0, start - 1), to: now, added: added)
                    if reach > added || now < added { add(now) }
                }, including: done ? .none : .all)
            }
            .frame(height: 170)
            QuantumAxis().padding(.top, 4)
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(0..<added, id: \.self) { i in
                        Rectangle()
                            .fill(i == current && !done ? QuantumInk.position : QuantumInk.average.opacity(i % 2 == 0 ? 1 : 0.65))
                            .frame(width: geo.size.width * Self.product(i, state))
                    }
                }
                .frame(maxHeight: .infinity)
                .background(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.08)).frame(width: geo.size.width)
                }
            }
            .frame(height: 16)
        }
        .accessibilityElement()
        .accessibilityLabel("Strips added")
        .accessibilityValue("\(added) of \(Self.count)")
        .accessibilityAdjustableAction { if $0 == .increment, !done { add(added) } }
    }

    private func strip(_ x: CGFloat, _ slot: CGFloat) -> Int { max(0, min(Self.count - 1, Int(x / slot))) }
}

// MARK: - Dots

/// Sixty measured positions, and three states they could have come from
struct QuantumSuspects: View {
    static let truth = QuantumState.level(3)
    let solved: Bool
    let tried: Set<Int>
    let pick: (Int) -> Void

    private static let dots = truth.measurements(60)

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                ForEach(Self.dots.indices, id: \.self) { i in
                    Circle().fill(QuantumInk.position.opacity(0.75))
                        .frame(width: 7, height: 7)
                        .position(x: geo.size.width * Self.dots[i], y: 6 + CGFloat((i * 7) % 11) * 3.4)
                }
                Rectangle().fill(Color.primary).frame(height: 2).offset(y: 46)
            }
            .frame(height: 48)
            .padding(.horizontal, 10)
            VStack(spacing: 12) {
                ForEach(1...3, id: \.self) { n in
                    Button { pick(n) } label: { row(n) }
                        .buttonStyle(BentoPressStyle())
                        .disabled(solved || tried.contains(n))
                        .accessibilityLabel("n = \(n)")
                }
            }
            .overlay {
                // One line through all three
                Rectangle().fill(QuantumInk.average).frame(width: 3)
                    .scaleEffect(y: solved ? 1 : 0, anchor: .top)
                    .animation(.easeOut(duration: 0.9), value: solved)
                    .allowsHitTesting(false)
            }
            QuantumAxis().padding(.horizontal, 10)
            if solved {
                SymbolText("$⟨x⟩ = 0.5 nm$ in all three", .body, weight: .semibold).foregroundStyle(QuantumInk.average)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ n: Int) -> some View {
        let state = QuantumState.level(n)
        let right = solved && state == Self.truth
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return QuantumCurve(state: state, peak: 2.2)
            .fill(QuantumInk.chance.opacity(0.3))
            .overlay(QuantumCurve(state: state, peak: 2.2, closed: false).stroke(QuantumInk.chance, lineWidth: 2))
            .frame(height: 62)
            .padding(.horizontal, 10).padding(.top, 6)
            .overlay(alignment: .topLeading) {
                MathLine("n = \(n)", size: 16).padding(.leading, 7).padding(.top, 3)
            }
            .background(shape.fill(Color(.systemBackground)))
            .overlay(shape.stroke(right ? Color.bentoActivity : Color.primary, lineWidth: right ? 3 : 1.5))
            .opacity(!solved && tried.contains(n) ? 0.35 : 1)
            .contentShape(shape)
    }
}

// MARK: - Plot beside an equation

/// What the plot points at while a term is held
enum QuantumFocus { case none, position, average, area }

struct QuantumPlot: View {
    let state: QuantumState
    var focus = QuantumFocus.none
    /// Shade ⟨x⟩ ± Δx
    var band = false
    var height: CGFloat = 130

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack(alignment: .topLeading) {
                    let half = band ? state.spread : 0
                    Rectangle().fill(QuantumInk.spread.opacity(band ? 0.25 : 0))
                        .frame(width: w * half * 2)
                        .offset(x: w * (state.mean - half))
                    QuantumCurve(state: state).fill(QuantumInk.chance.opacity(focus == .area ? 0.65 : 0.22))
                    QuantumCurve(state: state, closed: false).stroke(QuantumInk.chance, lineWidth: 2.5)
                    Rectangle().fill(QuantumInk.average)
                        .frame(width: focus == .average ? 5 : 2)
                        .position(x: w * state.mean, y: h / 2)
                    if focus == .position {
                        // x takes every value across the box, so its marker keeps moving
                        TimelineView(.animation) { time in
                            let t = time.date.timeIntervalSinceReferenceDate
                            Rectangle().fill(QuantumInk.position).frame(width: 4)
                                .position(x: w * (0.5 - 0.48 * cos(t * 2.2)), y: h / 2)
                        }
                    }
                    Rectangle().fill(Color.primary).frame(height: 2).offset(y: h - 2)
                }
            }
            .frame(height: height)
            QuantumAxis()
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Squares

/// Four distances from ⟨x⟩, minus to the left and plus to the right. Tapped, each becomes a square on its own length.
struct QuantumSquares: View {
    let state: QuantumState
    let squared: Set<Int>
    /// nil while the distances are only being looked at
    let square: ((Int) -> Void)?

    static let count = 4
    /// Positions that average to ⟨x⟩, so the distances really do cancel
    private var spots: [Double] { [0.10, 0.20, 0.42, 4 * state.mean - 0.72] }
    /// The long distances run along the bottom, with room for their squares under the short ones
    private func low(_ i: Int) -> Bool { i == 0 || i == 3 }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height, middle = w * state.mean
                let split = h - w * abs(spots[3] - state.mean) - 22
                ZStack(alignment: .topLeading) {
                    QuantumCurve(state: state).fill(QuantumInk.chance.opacity(0.22))
                    QuantumCurve(state: state, closed: false).stroke(QuantumInk.chance, lineWidth: 2.5)
                    ForEach(0..<Self.count, id: \.self) { i in
                        distance(i, w: w, y: low(i) ? h - 10 : split)
                    }
                    Rectangle().fill(QuantumInk.average).frame(width: 2.5).position(x: middle, y: h / 2)
                    Rectangle().fill(Color.primary).frame(height: 2).offset(y: h - 2)
                    if let square {
                        // Thumb-sized quarters, one per distance
                        ForEach(0..<Self.count, id: \.self) { i in
                            let left = i < 2
                            Button { square(i) } label: { Color.clear.contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .frame(width: left ? middle : w - middle, height: low(i) ? h - split - 6 : split + 6)
                                .offset(x: left ? 0 : middle, y: low(i) ? split + 6 : 0)
                                .accessibilityLabel(String(format: "Square the distance %.2f nanometers", spots[i] - state.mean))
                        }
                    }
                }
            }
            .frame(height: 190)
            QuantumAxis()
        }
    }

    private func distance(_ i: Int, w: CGFloat, y: CGFloat) -> some View {
        let x = spots[i], minus = x < state.mean
        let length = w * abs(x - state.mean), end = w * x
        let done = squared.contains(i)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(QuantumInk.position.opacity(0.35))
                .overlay(Rectangle().stroke(QuantumInk.position, lineWidth: 2))
                .frame(width: length, height: length)
                .scaleEffect(y: done ? 1 : 0, anchor: .bottom)
                .opacity(done ? 1 : 0)
                .offset(x: min(end, w * state.mean), y: y - length)
            Rectangle().fill(QuantumInk.position).frame(width: length, height: 3)
                .offset(x: min(end, w * state.mean), y: y - 1.5)
            Circle().fill(QuantumInk.position).frame(width: 10, height: 10).position(x: end, y: y)
            if !done {
                MathLine(minus ? "−" : "+", size: 20).foregroundStyle(QuantumInk.position)
                    .position(x: end + (minus ? -18 : 18), y: y - 1)
            }
        }
    }
}

// MARK: - Guess

/// Drag the ±Δx band to a guess. Then the real band opens over it, beside the one for an equal chance everywhere.
struct QuantumGuess: View {
    let state: QuantumState
    @Binding var guess: Double
    let revealed: Bool
    let touched: () -> Void

    @GestureState private var start: Double?

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack(alignment: .topLeading) {
                    if revealed {
                        band(QuantumState.even.spread, w, h).stroke(Color.gray, lineWidth: 5)
                        band(state.spread, w, h).fill(QuantumInk.spread.opacity(0.28))
                    } else {
                        band(guess, w, h).fill(QuantumInk.spread.opacity(0.22))
                    }
                    QuantumCurve(state: state).fill(QuantumInk.chance.opacity(0.22))
                    QuantumCurve(state: state, closed: false).stroke(QuantumInk.chance, lineWidth: 2.5)
                    Rectangle().fill(QuantumInk.average).frame(width: 2).position(x: w * state.mean, y: h / 2)
                    if revealed {
                        // An equal chance everywhere is a density of 1 per nm
                        Rectangle().fill(Color.gray).frame(height: 4).offset(y: h * (1 - 1 / 3.2) - 2)
                    }
                    band(guess, w, h).stroke(Color.primary, style: StrokeStyle(lineWidth: 1.5, dash: revealed ? [5, 4] : []))
                    if !revealed {
                        ForEach([-1.0, 1.0], id: \.self) { side in
                            Image(systemName: "arrow.left.and.right")
                                .font(.caption.bold())
                                .foregroundStyle(Color(.systemBackground))
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(QuantumInk.spread))
                                .position(x: w * (state.mean + side * guess), y: 26)
                        }
                    }
                    Rectangle().fill(Color.primary).frame(height: 2).offset(y: h - 2)
                }
                .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance: 2)
                    .updating($start) { _, start, _ in if start == nil { start = guess } }
                    .onChanged { v in
                        let side: CGFloat = v.startLocation.x < w * state.mean ? -1 : 1
                        guess = min(0.5, max(0.05, (start ?? guess) + side * v.translation.width / w))
                        touched()
                    }, including: revealed ? .none : .all)
            }
            .frame(height: 170)
            QuantumAxis()
        }
        .accessibilityElement()
        .accessibilityLabel("Your guess for Δx")
        .accessibilityValue(String(format: "%.2f nanometers", guess))
        .accessibilityAdjustableAction { direction in
            guard !revealed else { return }
            guess = min(0.5, max(0.05, guess + (direction == .increment ? 0.01 : -0.01)))
            touched()
        }
    }

    private func band(_ half: Double, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(CGRect(x: w * (state.mean - half), y: 0, width: w * half * 2, height: h))
    }
}
