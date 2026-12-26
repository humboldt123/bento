import SwiftUI

/// The starting lesson for the others on language models: what one does, and what each box on the map is for
struct ModelLessonView: View {
    private enum Step: Int, CaseIterable { case guess, score, pieces, run, rebuild, end }

    @AppStorage("lessonDone-model") private var finished = false
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.guess
    @State private var guess: String?
    @State private var row = Self.start
    @State private var taps = 0
    @State private var added: Set<Piece> = []
    @State private var last: Piece?
    /// How far the signal has been slid, 0...1
    @State private var progress = 0.0
    @State private var rebuilt = false

    private var done: Bool {
        switch step {
        case .guess: guess == "red"
        case .score: winner(row) == "red"
        case .pieces: winner(built) == "red"
        case .run: progress >= 1
        case .rebuild: rebuilt
        case .end: false
        }
    }

    var body: some View {
        Group {
            if step == .end { ending } else {
                LessonShell(step: step.rawValue, count: Step.allCases.count - 1, done: done, next: next) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(.init(done ? after : say)).font(.title3.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 88, alignment: .topLeading)
                        switch step {
                        case .guess: guessing
                        case .score: scoring
                        case .pieces: pieces
                        case .run: running
                        case .rebuild: RebuildMap(solved: $rebuilt)
                        case .end: EmptyView()
                        }
                    }
                }
                .id(step)
                .transition(.push(from: .trailing))
            }
        }
        .sensoryFeedback(.success, trigger: done) { _, now in now }
    }

    private func next() {
        withAnimation(.snappy) { step = Step(rawValue: step.rawValue + 1) ?? .end }
        if step == .end { finished = true }
    }

    // MARK: Words

    private var say: String {
        switch step {
        case .guess:
            switch guess {
            case "blue": "That's Earth, the third one out. Go one further."
            case "yellow": "That's the sun. Count four planets out from it."
            default: "Finish the sentence."
            }
        case .score: "The model keeps a list of numbers for **is**, called its **row**. Make **red** score highest in two taps."
        case .pieces: "The row starts out knowing only the word **is**. These pieces can add to it. Get **red** to win."
        case .run: "This is a whole model: many blocks, one after another. Slide the last word down through them."
        case .rebuild: "Put it together, top to bottom. What comes out of one box goes into the next."
        case .end: ""
        }
    }

    private var after: String {
        switch step {
        case .guess: "You thought of **Mars** first. A **language model** is a program that guesses the next word. Let's see how."
        case .score: "That number helps red and hurts Mars. The highest score is the model's guess, so everything depends on the row."
        case .pieces: "**Attention** copies from earlier words. The **MLP** combines what's in one row. The pair is a **block**."
        case .run: "**red**, same as you. The row only becomes a word at the very end. So what was it thinking halfway?"
        case .rebuild: "That's a language model. To write more, it adds its word to the sentence and runs again."
        case .end: ""
        }
    }

    // MARK: Guess

    private var sentence: some View {
        (Text("The color of the planet fourth from the sun ") + Text("is").bold().underline())
            .fixedSize(horizontal: false, vertical: true)
    }

    private var guessing: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                (Text("The color of the planet fourth from the sun is ") + Text(done ? "red" : "____").bold().foregroundStyle(done ? Color.mapFocus : .secondary))
                    .font(.title2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 0) {
                    ForEach(["Sun", "1", "2", "3", "4"], id: \.self) { p in
                        let sun = p == "Sun", mars = done && p == "4"
                        VStack(spacing: 6) {
                            Circle().fill(sun ? Color.yellow : mars ? .red : .primary.opacity(0.25))
                                .frame(width: sun ? 44 : 20, height: 44)
                            Text(mars ? "Mars" : p).font(.caption.bold()).foregroundStyle(mars ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .bentoCard()
            if !done {
                HStack(spacing: 10) {
                    ForEach(["blue", "red", "yellow"], id: \.self) { w in
                        button(w, wrong: guess == w) { guess = w }
                    }
                }
            }
        }
    }

    private func button(_ s: String, wrong: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { tap() } } label: {
            Text(s).font(.headline).frame(maxWidth: .infinity, minHeight: 50).bentoCard(cornerRadius: 12)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.red, lineWidth: wrong ? 3 : 0))
        }
        .buttonStyle(BentoPressStyle())
    }

    // MARK: Score

    /// Toy numbers, four wide. From `start`, only the last number closes red's gap in two steps
    private static let words: [(String, [Int])] = [("general", [-1, 0, 2, 1]), ("Mars", [1, 1, 0, -1]), ("red", [0, 1, 1, 1])]
    private static let start = [1, 2, 0, -1]

    private func score(_ stored: [Int], _ row: [Int]) -> Int { zip(row, stored).map(*).reduce(0, +) }

    /// The one highest score, if there is one
    private func winner(_ row: [Int]) -> String? {
        let scores = Self.words.map { score($0.1, row) }, best = scores.max()!
        return scores.filter { $0 == best }.count == 1 ? Self.words[scores.firstIndex(of: best)!].0 : nil
    }

    private var scoring: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("the row for “is”").font(.caption.bold())
                    Spacer()
                    if !done { Text("\(2 - taps) \(taps == 1 ? "tap" : "taps") left").font(.caption.bold()).foregroundStyle(taps == 2 ? .red : .secondary) }
                }
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        VStack(spacing: 2) {
                            change(i, by: 1)
                            number(row[i], .mapLive)
                            change(i, by: -1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            Divider()
            Text("each word's own numbers, learned in training").font(.caption.bold())
            ForEach(Self.words, id: \.0) { word, stored in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(word).font(.headline).frame(width: 70, alignment: .leading)
                        ForEach(0..<4, id: \.self) { number(stored[$0], .mapStored) }
                        Spacer(minLength: 2)
                        total(word, stored, row)
                    }
                    Text(zip(row, stored).map { "\(sign($0))·\(sign($1))" }.joined(separator: " + ") + " = \(minus(score(stored, row)))")
                        .font(.system(.footnote, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Made-up numbers. Real rows have thousands.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if taps > 0, !done { Button("Start over") { withAnimation(.snappy) { row = Self.start; taps = 0 } }.font(.subheadline.bold()).frame(minHeight: 44) }
            }
            .frame(minHeight: 44)
        }
        .padding(14)
        .bentoCard()
    }

    private func change(_ i: Int, by n: Int) -> some View {
        Button { withAnimation(.snappy) { row[i] += n; taps += 1 } } label: {
            Image(systemName: n > 0 ? "chevron.up" : "chevron.down").font(.headline).frame(maxWidth: .infinity, minHeight: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(done || taps == 2)
        .opacity(done || taps == 2 ? 0.2 : 1)
        .accessibilityLabel("\(n > 0 ? "Raise" : "Lower") number \(i + 1)")
    }

    private func total(_ word: String, _ stored: [Int], _ row: [Int]) -> some View {
        Text(minus(score(stored, row))).font(.title2.bold().monospacedDigit())
            .contentTransition(.numericText())
            .foregroundStyle(word == winner(row) ? Color.mapFocus : .primary)
    }

    private func number(_ n: Int, _ color: Color) -> some View {
        Text(minus(n)).font(.system(.callout, design: .monospaced).bold()).contentTransition(.numericText())
            .frame(width: 42, height: 32)
            .background(RoundedRectangle(cornerRadius: 7).fill(color.opacity(0.18)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(color, lineWidth: 1.4))
    }

    private func minus(_ n: Int) -> String { n < 0 ? "−\(-n)" : "\(n)" }
    private func sign(_ n: Int) -> String { n < 0 ? "(\(minus(n)))" : "\(n)" }

    // MARK: Pieces

    /// What each piece adds. The MLP only answers once the row holds both the planet and the question
    private enum Piece: CaseIterable {
        case color, sun, mlp
        var adds: [Int] {
            switch self {
            case .color: [0, 1, 1, 0]
            case .sun: [2, 1, -1, -1]
            case .mlp: [0, 0, 0, 2]
            }
        }
    }

    private static let embedded = [-1, 0, 1, 0]
    private var built: [Int] { added.reduce(Self.embedded) { zip($0, $1.adds).map(+) } }

    private var note: String {
        switch last {
        case nil: "No earlier word has been read yet."
        case .color: "Copied from **color**: the sentence wants a color."
        case .sun: "Copied from **sun**, whose row already holds “fourth planet from the sun”."
        case .mlp: added.contains(.mlp) ? "The MLP found **Mars** and **color** together, and added **red**."
            : "The MLP looks for a planet and a color in the same row. Not there yet, so it added 0."
        }
    }

    private var pieces: some View {
        VStack(alignment: .leading, spacing: 12) {
            sentence.font(.subheadline)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    TransformerMap.mini([.stream, .attention, .mlp], blocks: [3])
                    VStack(alignment: .leading, spacing: 10) {
                        Text("the row for “is”").font(.caption.bold())
                        HStack(spacing: 6) { ForEach(0..<4, id: \.self) { number(built[$0], .mapLive) } }
                        Text(.init(note)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 82, alignment: .topLeading)
                    }
                }
                Divider()
                ForEach(Self.words, id: \.0) { word, stored in
                    HStack { Text(word).font(.headline); Spacer(); total(word, stored, built) }
                }
            }
            .padding(14)
            .bentoCard()
            if !done {
                HStack(spacing: 8) {
                    piece(.color, "Attention", "copy from “color”", .mapAttention)
                    piece(.sun, "Attention", "copy from “sun”", .mapAttention)
                    piece(.mlp, "MLP", "combine what's in the row", .mapStored)
                }
            }
        }
    }

    private func piece(_ piece: Piece, _ name: String, _ does: String, _ color: Color) -> some View {
        Button { withAnimation(.snappy) { add(piece) } } label: {
            VStack(spacing: 2) {
                Text(name).font(.subheadline.bold()).foregroundStyle(color)
                Text(does).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
            }
            .padding(6)
            .frame(maxWidth: .infinity, minHeight: 72).bentoCard(cornerRadius: 12)
        }
        .buttonStyle(BentoPressStyle())
        .disabled(added.contains(piece)).opacity(added.contains(piece) ? 0.3 : 1)
    }

    private func add(_ piece: Piece) {
        last = piece
        if piece != .mlp || added.isSuperset(of: [.color, .sun]) { added.insert(piece) }
    }

    // MARK: Run

    private var running: some View {
        VStack(alignment: .leading, spacing: 10) {
            sentence.font(.subheadline)
            GeometryReader { g in
                let scale = TransformerMap.size.width / g.size.width
                TransformerMap(lit: [.embed, .stream, .attention, .mlp, .unembed, .word], progress: progress, word: done ? "red" : nil)
                    .overlay(alignment: .topTrailing) { legend.frame(width: g.size.width * 0.53).padding(.top, 40 / scale) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        let to = min(1, max(0, (v.location.y * scale - 44) / (TransformerMap.unembed.minY - 44)))
                        // Follows the finger down; a jump lower on the screen doesn't skip the model
                        if progress < 1, to < progress + 0.25 { progress = max(progress, to) }
                    })
            }
            .aspectRatio(TransformerMap.size.width / TransformerMap.size.height, contentMode: .fit)
            .padding(12)
            .bentoCard()
        }
    }

    /// What each box does, with the one that's running boxed
    private var legend: some View {
        let current = progress >= 1 ? 4 : progress <= 0.02 ? 0 : TransformerMap.inMLP(at: progress) ? 2 : 1
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(ModelPiece.all.indices, id: \.self) { i in
                let piece = ModelPiece.all[i]
                VStack(alignment: .leading, spacing: 1) {
                    Text(piece.name).font(.subheadline.bold())
                    Text(piece.does).font(.caption)
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(i == current ? Color.mapFocus : .clear, lineWidth: 2))
                .opacity(i == current ? 1 : 0.55)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: End

    private var ending: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            ForEach([("Row", "The numbers a model keeps for one word. Attention and the MLP add to it."),
                     ("Attention", "Copies from earlier words."),
                     ("MLP", "Combines what's in one row."),
                     ("Unembed", "Scores every word. The highest is the guess.")], id: \.0) { name, line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.title3.bold())
                    Text(line).foregroundStyle(.secondary)
                }
            }
            Text("Next, **What's it thinking?** reads the row halfway down.")
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(BentoButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.bentoPaper.ignoresSafeArea())
        .fontDesign(.rounded)
    }
}

/// The boxes of a model in order, with what each one does
struct ModelPiece {
    let name: String
    let does: String
    let color: Color

    static let all = [
        ModelPiece(name: "Embed", does: "word → row of numbers", color: .mapStored),
        ModelPiece(name: "Attention", does: "copies from earlier words", color: .mapAttention),
        ModelPiece(name: "MLP", does: "combines what's in the row", color: .mapStored),
        ModelPiece(name: "Norm", does: "row → same row, rescaled", color: .mapStored),
        ModelPiece(name: "Unembed", does: "row → a score per word", color: .mapStored),
        ModelPiece(name: "softmax", does: "scores → chances", color: .mapLive),
    ]
}

/// The map with its boxes missing: put them back in order
private struct RebuildMap: View {
    @Binding var solved: Bool
    @State private var slots: [Int?] = Array(repeating: nil, count: 6)
    @State private var wrong: Set<Int> = []
    @State private var tray = [3, 0, 5, 2, 4, 1]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 6) {
                end("is")
                slot(0)
                VStack(spacing: 6) { slot(1); slot(2) }
                    .padding(6).padding(.top, 8)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                    .overlay(alignment: .topTrailing) {
                        Text("a block, × many").font(.caption2.bold()).padding(.horizontal, 5).background(Color(.systemBackground)).offset(x: -10, y: -7)
                    }
                    .padding(.top, 4)
                slot(3); slot(4); slot(5)
                end("next word")
            }
            .padding(12)
            .bentoCard()
            if !wrong.isEmpty {
                Text("The red ones are out of place. Tap to take them out. In a block, the copying comes before the combining.")
                    .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: [GridItem(spacing: 8), GridItem()], spacing: 8) {
                ForEach(tray.filter { !slots.contains($0) }, id: \.self) { p in
                    Button { place(p) } label: {
                        VStack(spacing: 1) {
                            Text(ModelPiece.all[p].name).font(.subheadline.bold())
                            Text(ModelPiece.all[p].does).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 46).bentoCard(cornerRadius: 12)
                    }
                    .buttonStyle(BentoPressStyle())
                }
            }
        }
    }

    private func end(_ s: String) -> some View {
        Text(s).font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary, lineWidth: 1.2))
    }

    private func slot(_ i: Int) -> some View {
        let piece = slots[i].map { ModelPiece.all[$0] }, bad = wrong.contains(i)
        return HStack {
            Text(piece?.name ?? " ").font(.headline)
            Spacer()
            if let piece { Text(piece.does).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 9).fill((piece?.color ?? .clear).opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .stroke(bad ? Color.red : piece?.color ?? Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: bad ? 2.5 : 1.4, dash: piece == nil ? [4, 3] : [])))
        .contentShape(Rectangle())
        .onTapGesture {
            guard !solved else { return }
            withAnimation(.snappy) { slots[i] = nil; wrong = [] }
        }
    }

    private func place(_ p: Int) {
        guard let gap = slots.firstIndex(of: nil) else { return }
        withAnimation(.snappy) {
            slots[gap] = p
            wrong = slots.contains(nil) ? [] : Set(slots.indices.filter { slots[$0] != $0 })
            solved = !slots.contains(nil) && wrong.isEmpty
        }
    }
}
