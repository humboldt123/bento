import SwiftUI

/// Logit lens, tuned lens and J-lens as detours on the transformer map.
/// Words are the top readouts from Claude Sonnet 4.5 in Gurnee et al. 2026, "Verbalizable Representations
/// Form a Global Workspace in Language Models", figures 12, 13 and 51 (arxiv.org/abs/2607.15495).
struct LensLessonView: View {
    private enum Step: Int, CaseIterable { case logit, fit, tuned, ask, poke, use, columns, swap, end }

    @AppStorage("lessonDone-lenses") private var finished = false
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.logit
    @State private var stop: Int?
    @State private var shown = 0
    /// The translator being trained: end = slope × here + shift
    @State private var slope = 1
    @State private var shift = 0
    @State private var guess: String?
    /// The two ways out of 50% that have been tried
    @State private var routes: [Route] = []
    /// How far each of the two numbers has been poked, and which were poked at all
    @State private var pokes = [0, 0]
    @State private var poked: Set<Int> = []
    @State private var move: Int?
    /// Terms taken out of the end row, as end × 3 + term
    @State private var removed: Set<Int> = []
    @State private var kept: Int?
    /// Lens names given to the unlabeled columns, and the last wrong one
    @State private var named = 0
    @State private var misnamed: Int?
    @State private var marked: Set<Int> = []
    @State private var checked = false
    @State private var part: MapPart?
    @State private var reviewing = false

    private static let logit = ["valea", "general", "Mars", "Mars", "red", "red", "rust", "red"]
    private static let tuned = Array(repeating: "red", count: 8)
    private static let jacobian = ["color", "color", "Mars", "color", "red", "red", "red", "red"]
    private static let reviewIds = ["mi-logit-lens", "mi-tuned-lens", "mi-lens-mars", "mi-lens-grid", "mi-jlens-metric", "mi-jlens-def"]

    private var done: Bool {
        switch step {
        case .logit, .tuned: shown == 8
        case .fit: Self.examples.allSatisfy { slope * $0.0 + shift == $0.1 }
        case .ask: routes.count == 2
        case .poke: move == 5
        case .use: removed == [2, 5]
        case .columns: named == 3
        case .swap: checked
        case .end: false
        }
    }

    var body: some View {
        Group {
            if step == .end { ending } else {
                LessonShell(step: step.rawValue, count: Step.allCases.count - 1, done: done, next: next) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(.init(done ? after : say)).font(.title3.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 88, alignment: .topLeading)
                        switch step {
                        case .fit: fit
                        case .ask: ask
                        case .poke: poke
                        case .use: use
                        case .columns: columns
                        case .swap: swap
                        case .tuned where guess == nil: prompt; mapView; guesses
                        default: prompt; mapView; partFacts
                        }
                    }
                }
                .id(step)
                .transition(.push(from: .trailing))
            }
        }
        .sensoryFeedback(.selection, trigger: stop)
        .sensoryFeedback(.success, trigger: done) { _, now in now }
        .fullScreenCover(isPresented: $reviewing) { StudySession(deck: reviewDeck) }
    }

    private func next() {
        withAnimation(.snappy) {
            step = Step(rawValue: step.rawValue + 1) ?? .end
            stop = nil
            shown = 0
            part = nil
        }
        if step == .end { finished = true }
    }

    // MARK: Words

    private var say: String {
        switch step {
        case .logit: "The model said **red**. Did it think of **Mars** on the way, like you did? Slide down to read its row early."
        case .fit: "New idea: train a **translator** so a middle row gives the final answer. Toy version: fit one number."
        case .tuned: guess == nil ? "Use your trained translator on the Mars sentence. What will it read at 58%?" : "You said **\(guess!)**. Slide down and check."
        case .ask: "Halfway down, what has the model worked out **so far**? Try both ways of finding out."
        case .poke: poked.count < 2 ? "So measure what this row does to the end. Add 1 to each of its numbers and watch."
            : move == 1 ? "That's how far end B moves. Read along the **end A** line."
            : move == 3 ? "That's one step of here B. It goes up **two**."
            : "Now use your table. Here A goes up by 1 and here B by 2. How far does **end A** move?"
        case .use: kept != nil ? "That part came from this row. Take out what would be there **without** it."
            : "These sums make the end row. Tap away the parts that **didn't** come from this row."
        case .columns: misnamed.map { Self.lenses[named].why[$0]! } ?? (named == 0 ? "Real readings from **Claude**, a language model. Which lens made the orange column?" : "Right. And this one?")
        case .swap: "Claude is about to say **8**. *Spider* isn't in the sentence, but it's in the middle rows. Researchers swap in *ant* there. Mark what can change."
        case .end: ""
        }
    }

    private var after: String {
        switch step {
        case .logit: "It went through **Mars** too. Scoring a row early with the last box is the **logit lens**."
        case .fit: "That's **training**: adjust until the outputs match. The real one matches the model's final predictions."
        case .tuned: "**red** at every depth. It was trained on final answers, so that's what it gives. This is the **tuned lens**."
        case .ask: "Skipping reads junk. Running mixes in the later blocks' work. You want only what this row does."
        case .poke: "Yes, 1·1 + 2·2. Each box is a derivative: end number over number here. The table is the **Jacobian**, or **J**."
        case .use: "What's left is the push a row like this has, on average. It reads **color**. Reading through J is the **J-lens**."
        case .columns: "The J-lens shows **color** and **Mars** before it settles on **red**, with no junk."
        case .swap: "Claude says **6**, so it really was using *spider*. Reading shows a word. Swapping shows it matters."
        case .end: ""
        }
    }

    private var prompt: some View {
        (Text("The color of the planet fourth from the sun ") + Text("is").bold().underline())
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Map

    private var readouts: [TransformerMap.Readout] {
        let old = { (name: String, words: [String]) in TransformerMap.Readout(name: name, words: words, shown: 8) }
        return switch step {
        case .logit: [.init(name: done ? "logit lens" : "best word if you stop", words: Self.logit, shown: shown)]
        case .tuned: [old("logit", Self.logit), .init(name: done ? "tuned" : "?", words: Self.tuned, shown: shown)]
        default: []
        }
    }

    private var box: MapPart? { step == .tuned ? .translator : nil }

    private var mapView: some View {
        GeometryReader { g in
            let scale = TransformerMap.size.width / g.size.width
            TransformerMap(lit: [.stream, .unembed, .word], focus: part, detour: guessing ? nil : stop ?? 0, detourBox: box,
                           readouts: readouts, word: stop.map { readouts.last!.words[$0] })
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        guard abs(v.translation.height) > 4 else { return }
                        slide(CGPoint(x: v.location.x * scale, y: v.location.y * scale))
                    }
                    .onEnded { v in
                        guard abs(v.translation.height) <= 4 else { return }
                        tap(CGPoint(x: v.location.x * scale, y: v.location.y * scale))
                    })
        }
        .aspectRatio(TransformerMap.size.width / TransformerMap.size.height, contentMode: .fit)
        .padding(12)
        .bentoCard()
    }

    private var guessing: Bool { step == .tuned && guess == nil }

    private func slide(_ p: CGPoint) {
        part = nil
        let to = TransformerMap.stop(at: p)
        guard !guessing, to <= shown else { return }
        stop = to
        shown = max(shown, to + 1)
    }

    private func tap(_ p: CGPoint) {
        if let hit = TransformerMap.part(at: p, box: box) { withAnimation(.snappy) { part = part == hit ? nil : hit } } else { slide(p) }
    }

    private var partFacts: some View {
        Group {
            if let part { Text("**\(part.name).** \(part.facts)") } else { Text("% is how far down the blocks. Tap any box to see what it is.") }
        }
        .font(.footnote).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minHeight: 36, alignment: .topLeading)
    }

    private var guesses: some View {
        HStack(spacing: 8) {
            ForEach(["general", "Mars", "red"], id: \.self) { w in
                Button { withAnimation(.snappy) { guess = w } } label: {
                    Text(w).font(.headline).frame(maxWidth: .infinity, minHeight: 46).bentoCard(cornerRadius: 12)
                }
                .buttonStyle(BentoPressStyle())
            }
        }
    }

    // MARK: Fit

    /// Toy: one number partway down, and the same number at the end, for three sentences
    private static let examples = [(1, 0), (2, 2), (3, 4)]

    private var fit: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("↑ the same number at the end").font(.caption.bold())
                Canvas { ctx, size in
                    func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x / 4 * size.width, y: (5 - y) / 8 * size.height) }
                    func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ style: StrokeStyle) {
                        ctx.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(color), style: style)
                    }
                    line(at(0, 0), at(4, 0), .primary.opacity(0.4), StrokeStyle(lineWidth: 1))
                    line(at(0, Double(shift)), at(4, Double(4 * slope + shift)), .mapStored, StrokeStyle(lineWidth: 3, lineCap: .round))
                    for (x, y) in Self.examples {
                        let out = slope * x + shift
                        line(at(Double(x), Double(y)), at(Double(x), Double(out)), .mapFocus, StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        let p = at(Double(x), Double(y))
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(.mapLive))
                    }
                }
                .frame(height: 250)
                .clipped()
                .accessibilityLabel(Self.examples.map { "Number \($0.0) partway should give \($0.1), translator gives \(slope * $0.0 + shift)" }.joined(separator: ". "))
                Text("a number partway down →").font(.caption.bold()).frame(maxWidth: .infinity, alignment: .trailing)
                Text("Green: three sentences. Orange: how wrong the translator is. Made-up numbers, one of thousands in a row.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .bentoCard()
            if !done {
                knob("slope", $slope, 0...3)
                knob("shift", $shift, -3...2)
            }
        }
    }

    private func knob(_ name: String, _ value: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        HStack(spacing: 14) {
            Text(name).font(.headline).frame(width: 60, alignment: .leading)
            ForEach([-1, 1], id: \.self) { d in
                if d == 1 { Text(minus(value.wrappedValue)).font(.title2.bold().monospacedDigit()).frame(width: 44) }
                Button { withAnimation(.snappy) { value.wrappedValue = min(range.upperBound, max(range.lowerBound, value.wrappedValue + d)) } } label: {
                    Image(systemName: d < 0 ? "minus" : "plus").font(.headline).frame(maxWidth: .infinity, minHeight: 46).bentoCard(cornerRadius: 12)
                }
                .buttonStyle(BentoPressStyle())
                .accessibilityLabel("\(d < 0 ? "Lower" : "Raise") \(name)")
            }
        }
    }

    // MARK: Ask

    private enum Route: CaseIterable {
        case skip, run
        var name: String { self == .skip ? "Skip the blocks" : "Run the blocks" }
    }

    /// The same stop twice: straight to the end, then through everything that's left
    private var ask: some View {
        VStack(alignment: .leading, spacing: 10) {
            prompt
            TransformerMap(lit: [.stream, .attention, .mlp, .unembed, .word],
                           detour: routes.last == .skip ? 1 : nil,
                           word: routes.last.map { $0 == .skip ? Self.logit[1] : "red" },
                           marks: routes.last == .skip ? [] : [1])
                .overlay(alignment: .topTrailing) {
                    VStack(alignment: .leading, spacing: 16) {
                        result(.skip, "**general**", "Junk. The last box expects a finished row.")
                        result(.run, "**red**", "But the later blocks copied and combined more on the way.")
                    }
                    .frame(width: 158).padding(.top, 62)
                }
                .padding(12)
                .bentoCard()
            if !done {
                HStack(spacing: 10) {
                    ForEach(Route.allCases, id: \.self) { way in
                        Button { withAnimation(.snappy) { routes.removeAll { $0 == way }; routes.append(way) } } label: {
                            Text(way.name).font(.headline).frame(maxWidth: .infinity, minHeight: 48).bentoCard(cornerRadius: 12)
                        }
                        .buttonStyle(BentoPressStyle())
                    }
                }
            }
        }
    }

    @ViewBuilder private func result(_ way: Route, _ word: String, _ why: String) -> some View {
        if routes.contains(way) {
            VStack(alignment: .leading, spacing: 3) {
                Text(way.name).font(.caption.bold()).foregroundStyle(routes.last == way ? Color.mapFocus : .secondary)
                Text(.init(word)).font(.title3)
                Text(why).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Poke

    /// Toy, two numbers wide: how far each end number (down) moves per +1 to each number here (across)
    private static let toyJ = [[1, 2], [-1, 1]]
    private static let here = [2, 1]
    /// The end the blocks reach, their own additions included
    private static let ran = [-1, 5]
    private static let names = ["A", "B"]

    private func moved(_ r: Int) -> Int { zip(Self.toyJ[r], pokes).map(*).reduce(0, +) }

    private var poke: some View {
        VStack(alignment: .leading, spacing: 10) {
            poking
            if poked.count == 2, !done {
                HStack(spacing: 10) { ForEach([1, 3, 5], id: \.self) { n in choice(plus(n), wrong: move == n) { move = n } } }
            }
        }
    }

    private var poking: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    TransformerMap.mini([.stream, .attention, .mlp], marks: [1, 7])
                    Text("made-up\nnumbers").font(.caption2).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text("the row for “is” at 50%").font(.caption.bold())
                    HStack(spacing: 10) {
                        ForEach(0..<2, id: \.self) { c in
                            Button { withAnimation(.snappy) { pokes = [0, 0]; pokes[c] = 1; poked.insert(c) } } label: {
                                VStack(spacing: 4) {
                                    cell("here \(Self.names[c])", "\(Self.here[c] + pokes[c])", pokes[c] == 0 ? .mapLive : .mapFocus)
                                    Label(pokes[c] == 1 ? "added 1" : "add 1", systemImage: pokes[c] == 1 ? "checkmark" : "plus")
                                        .font(.caption.bold()).foregroundStyle(pokes[c] == 1 ? Color.mapFocus : .primary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add 1 to here \(Self.names[c])")
                        }
                    }
                    Label("through the blocks", systemImage: "arrow.down").font(.caption).foregroundStyle(.secondary)
                    Text("the same row at the end").font(.caption.bold())
                    HStack(spacing: 10) {
                        ForEach(0..<2, id: \.self) { r in
                            VStack(spacing: 3) {
                                cell("end \(Self.names[r])", minus(Self.ran[r] + moved(r)), moved(r) == 0 ? .mapLive : .mapFocus)
                                Text(pokes == [0, 0] ? " " : "moved \(plus(moved(r)))").font(.caption.bold()).foregroundStyle(Color.mapFocus)
                            }
                        }
                    }
                }
            }
            if !poked.isEmpty {
                Divider()
                table
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoCard()
    }

    /// Every box named by its row and column. A column stays empty until its number has been poked
    private var table: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Text("")
                ForEach(0..<2, id: \.self) { c in Text("+1 to here \(Self.names[c])").font(.caption.bold()) }
            }
            ForEach(0..<2, id: \.self) { r in
                GridRow {
                    Text("end \(Self.names[r]) moves").font(.caption.bold()).gridColumnAlignment(.trailing)
                    ForEach(0..<2, id: \.self) { c in
                        Text(poked.contains(c) ? plus(Self.toyJ[r][c]) : " ")
                            .font(.system(.title3, design: .monospaced).bold())
                            .frame(width: 92, height: 42)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary, lineWidth: 1.4))
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func choice(_ s: String, wrong: Bool, _ tap: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { tap() } } label: {
            Text(s).font(.headline).frame(maxWidth: .infinity, minHeight: 50).bentoCard(cornerRadius: 12)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.red, lineWidth: wrong ? 3 : 0))
        }
        .buttonStyle(BentoPressStyle())
    }

    // MARK: Use

    /// What the later blocks add whatever this row holds, so that running them ends at `ran`
    private static let rest = [-5, 6]
    private static let pushWords: [(String, [Int])] = [("general", [1, 1]), ("color", [1, -1]), ("red", [0, 1])]

    /// The three parts of an end number: here A's, here B's, and the later blocks' own
    private func terms(_ r: Int) -> [Int] { [Self.toyJ[r][0] * Self.here[0], Self.toyJ[r][1] * Self.here[1], Self.rest[r]] }
    private func total(_ r: Int) -> Int { terms(r).enumerated().filter { !removed.contains(r * 3 + $0.offset) }.map(\.element).reduce(0, +) }

    private var use: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This row holds here A = **2** and here B = **1**.").font(.subheadline)
            Grid(horizontalSpacing: 7, verticalSpacing: 12) {
                GridRow {
                    Text("")
                    Text("box × here A"); Text("box × here B"); Text("added anyway"); Text("total")
                }
                .font(.caption2.bold()).foregroundStyle(.secondary)
                ForEach(0..<2, id: \.self) { r in
                    GridRow {
                        Text("end \(Self.names[r])").font(.caption.bold())
                        ForEach(0..<3, id: \.self) { t in term(r, t) }
                        Text("= \(minus(total(r)))").font(.system(.title3, design: .monospaced).bold()).contentTransition(.numericText())
                    }
                }
            }
            Divider()
            Text("What the last box makes of (\(minus(total(0))), \(minus(total(1)))):").font(.caption.bold())
            let scores = Self.pushWords.map { $0.1[0] * total(0) + $0.1[1] * total(1) }
            ForEach(Self.pushWords.indices, id: \.self) { i in
                let top = scores[i] == scores.max()
                HStack {
                    Text(Self.pushWords[i].0)
                    Spacer()
                    Text(minus(scores[i])).monospacedDigit().contentTransition(.numericText())
                }
                .font(.headline.weight(top ? .bold : .regular)).foregroundStyle(top ? Color.mapFocus : .primary)
            }
            Text("Made-up numbers. Real blocks curve, so slopes only hold for tiny nudges. The real J averages them over about 1,000 prompts.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoCard()
    }

    private func term(_ r: Int, _ t: Int) -> some View {
        let id = r * 3 + t, gone = removed.contains(id)
        return Button {
            withAnimation(.snappy) {
                if t < 2 { kept = id } else { kept = nil; removed.insert(id) }
            }
        } label: {
            Text(t < 2 ? "\(sign(Self.toyJ[r][t]))·\(Self.here[t])" : plus(Self.rest[r]))
                .font(.system(.body, design: .monospaced).bold()).strikethrough(gone).opacity(gone ? 0.25 : 1)
                .frame(maxWidth: .infinity, minHeight: 46)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(kept == id ? Color.red : .primary.opacity(gone ? 0.2 : 1), lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!done && !gone)
    }

    private func sign(_ n: Int) -> String { n < 0 ? "(−\(-n))" : "\(n)" }

    private func cell(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .monospaced).bold()).contentTransition(.numericText())
        }
        .frame(width: 92, height: 40)
        .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 1.5))
    }

    private func minus(_ n: Int) -> String { n < 0 ? "−\(-n)" : "\(n)" }
    private func plus(_ n: Int) -> String { n > 0 ? "+\(n)" : minus(n) }

    // MARK: Columns

    /// The real readings with the lens names taken off, and why each other name is wrong
    private static let lenses: [(name: String, words: [String], why: [Int: String])] = [
        ("J-lens", jacobian, [1: "The logit lens reads junk early. This column has none.", 2: "The tuned lens jumps to the final answer. This one starts at **color**."]),
        ("Logit lens", logit, [0: "Look at the first two words. Are those on the way to red?", 2: "The tuned lens jumps to the final answer. This one doesn't."]),
        ("Tuned lens", tuned, [0: "The J-lens shows the steps before red. This one shows none.", 1: "The logit lens reads junk early. This column has none."]),
    ]

    private var columns: some View {
        VStack(alignment: .leading, spacing: 12) {
            prompt
            HStack(alignment: .top, spacing: 14) {
                TransformerMap.mini([.stream, .attention, .mlp])
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
                    GridRow {
                        Text("read at")
                        ForEach(0..<3, id: \.self) { c in Text(c < named ? Self.lenses[c].name : "?").foregroundStyle(c == named ? Color.mapFocus : .secondary) }
                    }
                    .font(.caption.bold())
                    ForEach(0..<8, id: \.self) { i in
                        GridRow {
                            Text(i == 7 ? "end" : "\(TransformerMap.depths[i])%").foregroundStyle(.secondary)
                            ForEach(0..<3, id: \.self) { c in Text(Self.lenses[c].words[i]).foregroundStyle(c == named ? Color.mapFocus : .primary) }
                        }
                        .font(.footnote.weight(.semibold))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bentoCard()
            if !done {
                HStack(spacing: 10) {
                    ForEach([1, 2, 0], id: \.self) { n in
                        if n >= named {
                            choice(Self.lenses[n].name, wrong: misnamed == n) {
                                misnamed = n == named ? nil : n
                                // The last one is all that's left
                                if n == named { named = named == 1 ? 3 : named + 1 }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Swap

    /// (what, can change, why)
    private static let swapParts: [(String, Bool, String)] = [
        ("the row above the swap", false, "It was already worked out. Nothing flows back up."),
        ("the row below the swap", true, "Every block below reads the changed row."),
        ("the MLP's stored numbers", false, "Those were learned in training. They're the same for every sentence."),
        ("what the MLPs below add", true, "It's worked out from the row, so a new row means a new addition."),
        ("the table J", false, "It was averaged once over many prompts, then kept."),
        ("the final word", true, "It's scored from the last row."),
    ]

    private var swap: some View {
        VStack(alignment: .leading, spacing: 10) {
            (Text("The number of legs on the animal that spins webs ") + Text("is").bold().underline()).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 6) {
                TransformerMap(lit: [.stream, .word, .mlp, .attention, .unembed], word: checked ? "6" : "8", earlier: ["spins", "webs"], swap: "spider\n→ ant")
                    .frame(width: 354 * 0.92, height: 440 * 0.92, alignment: .leading)
                    .frame(width: 184, alignment: .leading)
                    .clipped()
                VStack(spacing: 7) {
                    ForEach(Self.swapParts.indices, id: \.self) { i in swapRow(i) }
                    if !checked {
                        Button("Check") { withAnimation(.snappy) { checked = true } }
                            .buttonStyle(BentoButtonStyle())
                            .disabled(marked.isEmpty).opacity(marked.isEmpty ? 0.3 : 1)
                    }
                }
            }
            .padding(10)
            .bentoCard()
            if checked {
                ForEach(Self.swapParts.indices.filter { marked.contains($0) != Self.swapParts[$0].1 }, id: \.self) { i in
                    Text("**\(Self.swapParts[i].0.prefix(1).uppercased() + Self.swapParts[i].0.dropFirst()):** \(Self.swapParts[i].2)")
                        .font(.subheadline)
                }
            }
        }
    }

    private func swapRow(_ i: Int) -> some View {
        let (name, changes, _) = Self.swapParts[i], on = marked.contains(i), right = on == changes
        return Button { if on { marked.remove(i) } else { marked.insert(i) } } label: {
            HStack(spacing: 6) {
                Text(name).font(.footnote.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if checked { Text(changes ? "changes" : "stays").font(.caption2.bold()).foregroundStyle(right ? Color.mapLive : .red) }
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(checked ? (changes ? Color.mapLive.opacity(0.2) : .clear) : Color.primary.opacity(on ? 0.12 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(on ? 1 : 0.35), lineWidth: on ? 2 : 1.2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!checked)
    }

    // MARK: End

    private var reviewDeck: Deck {
        let cards = DeckStore.shared.decks.flatMap(\.cards)
        return Deck(id: "lenses", title: "Lenses", subtitle: "", symbol: "eyeglasses",
                    cards: Self.reviewIds.compactMap { id in cards.first { $0.id == id } })
    }

    private var ending: some View {
        let due = StudyProgress.shared.due(in: reviewDeck).count
        return VStack(alignment: .leading, spacing: 18) {
            Spacer()
            ForEach([("Logit lens", "Score the row early with the last box. Often junk early on."),
                     ("Tuned lens", "Through a translator trained to match the final answer. Tends to skip the middle steps."),
                     ("J-lens", "Through a table of slopes from this row to the end. Often shows middle steps earlier.")], id: \.0) { name, line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.title3.bold())
                    Text(line).foregroundStyle(.secondary)
                }
            }
            Link("Gurnee et al. 2026", destination: URL(string: "https://arxiv.org/abs/2607.15495")!)
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            if due > 0 { Button("Do the \(due) flashcards for this") { reviewing = true }.buttonStyle(BentoButtonStyle()) }
            Button("Done") { dismiss() }.buttonStyle(BentoButtonStyle(prominent: due == 0))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.bentoPaper.ignoresSafeArea())
        .fontDesign(.rounded)
    }
}
