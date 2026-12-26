import SwiftUI

/// Logit lens, tuned lens and J-lens as detours on the transformer map.
/// Words are the top readouts from Claude Sonnet 4.5 in Gurnee et al. 2026, "Verbalizable Representations
/// Form a Global Workspace in Language Models", figures 12, 13 and 51 (arxiv.org/abs/2607.15495).
struct LensLessonView: View {
    private enum Step: Int, CaseIterable { case run, logit, score, tuned, nudge, jacobian, swap, rebuild, end }

    @AppStorage("lessonDone-lenses") private var finished = false
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.run
    /// How far the signal has been slid, 0...1
    @State private var progress = 0.0
    @State private var stop: Int?
    @State private var shown = 0
    @State private var row = [1, 2, 0, -1]
    @State private var guess: String?
    @State private var nudged: [Int] = []
    @State private var missed = false
    @State private var marked: Set<Int> = []
    @State private var checked = false
    @State private var rebuilt = false
    @State private var part: MapPart?
    @State private var reviewing = false

    private static let logit = ["valea", "general", "Mars", "Mars", "red", "red", "rust", "red"]
    private static let tuned = Array(repeating: "red", count: 8)
    private static let jacobian = ["color", "color", "Mars", "color", "red", "red", "red", "red"]
    private static let reviewIds = ["mi-logit-lens", "mi-tuned-lens", "mi-lens-mars", "mi-lens-grid", "mi-jlens-metric", "mi-jlens-def"]

    private var done: Bool {
        switch step {
        case .run: progress >= 1
        case .logit, .tuned: shown == 8
        case .score: winner == "red"
        case .nudge: nudged.count == 4
        case .jacobian: stop == 0 || stop == 1
        case .swap: checked
        case .rebuild: rebuilt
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
                        case .score: functions; score
                        case .nudge: nudge
                        case .swap: swap
                        case .rebuild: RebuildMap(solved: $rebuilt)
                        case .run: prompt; mapView; partFacts
                        case .tuned where guess == nil: functions; prompt; mapView; guesses
                        default: functions; prompt; mapView; partFacts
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
            shown = step == .jacobian ? 8 : 0
            part = nil
        }
        if step == .end { finished = true }
    }

    // MARK: Words

    private var say: String {
        switch step {
        case .run: "This is the whole model. Slide the last word down its line."
        case .logit: "Now pull it off the line early. Slide down slowly."
        case .score: "**Mars** is winning. Change the green row until **red** wins."
        case .tuned: guess == nil ? "New detour: a translator, trained to match the model's own final prediction. What will it read at 58%?" : "You said **\(guess!)**. Slide down and check."
        case .nudge: "Last detour. Nudge each number at 58% and watch the end move."
        case .jacobian: missed ? "The logit lens already has a sensible word there. Look higher up." : "Tap a depth where the J-lens makes sense but the logit lens is still junk."
        case .swap: "Claude is about to say **8**. Researchers swap *spider* for *ant* in its middle layers, at every word. Mark what can change."
        case .rebuild: "Build the model back, top to bottom."
        case .end: ""
        }
    }

    private var after: String {
        switch step {
        case .run: "**red.** Only the last box turns numbers into words. Before it, everything is rows of numbers."
        case .logit: "**Mars** isn't in the prompt. Claude worked it out on the way to red. This is the **logit lens**."
        case .score: "**red** wins. That's all a block does: add to the row, which changes the winner at the end."
        case .tuned: "**red** at every depth. It tends to jump to the final answer. This is the **tuned lens**."
        case .nudge: "Average that grid over many prompts and you get **J**, for *Jacobian*. Use it as the detour: the **J-lens**."
        case .jacobian: "Yes. **color** is a real step on the way, and the logit lens reads \(Self.logit[stop ?? 0]) there."
        case .swap: "Claude says **6**, so it really was using *spider*. Reading shows a word. Swapping shows it matters."
        case .rebuild: "Every lens skips the blocks below it. Tuned and J go through their own matrix first, then **Norm**."
        case .end: ""
        }
    }

    // MARK: Model as functions

    private var functions: some View {
        let here = "row_\(TransformerMap.depths[stop ?? 0])"
        let inner: Text = switch step {
        case .logit: focus(stop == nil ? "blocks(Embed(word))" : here)
        case .score: focus("row")
        case .tuned: focus("translator(\(stop == nil ? "row" : here))")
        case .jacobian: focus("J @ \(stop == nil ? "row" : here)")
        default: Text("")
        }
        return (Text("softmax(") + Text("Unembed") + Text("(Norm(") + inner + Text(")))"))
            .font(.system(size: 13, weight: .semibold, design: .monospaced))
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func focus(_ s: String) -> Text { Text(s).foregroundStyle(Color.mapFocus) }

    private var prompt: some View {
        (Text("The color of the planet fourth from the sun ") + Text("is").bold().underline())
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Map

    private var readouts: [TransformerMap.Readout] {
        let old = { (name: String, words: [String]) in TransformerMap.Readout(name: name, words: words, shown: 8) }
        return switch step {
        case .logit: [.init(name: done ? "logit lens" : "word if you stop here", words: Self.logit, shown: shown)]
        case .tuned: [old("logit", Self.logit), .init(name: done ? "tuned" : "?", words: Self.tuned, shown: shown)]
        case .jacobian: [old("logit", Self.logit), old("tuned", Self.tuned), .init(name: "J-lens", words: Self.jacobian, shown: 8)]
        default: []
        }
    }

    private var box: MapPart? { step == .tuned ? .translator : step == .jacobian ? .jacobian : nil }

    private var mapView: some View {
        let running = step == .run
        return GeometryReader { g in
            let scale = TransformerMap.size.width / g.size.width
            TransformerMap(lit: running ? [.embed, .stream, .attention, .mlp, .unembed, .word] : [.stream, .unembed, .word],
                           focus: part ?? (running && done ? .unembed : nil),
                           progress: running ? progress : nil,
                           detour: running || (step == .tuned && guess == nil) || (step == .jacobian && stop == nil) ? nil : stop ?? 0,
                           detourBox: box,
                           readouts: readouts,
                           word: running ? (done ? "red" : nil) : stop.map { readouts.last!.words[$0] })
                .overlay(alignment: .topTrailing) { if running { code.frame(width: g.size.width * 0.54).padding(.top, 52 / scale) } }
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

    /// The model a line at a time, with the line that's running boxed
    private var code: some View {
        let lines = ["row = Embed(word)", "row = row +\n  Attention(Norm(row))", "row = row +\n  MLP(Norm(row))", "scores =\n  Unembed(Norm(row))", "next = softmax(scores)"]
        let blocks = 8.0, inBlock = (progress * blocks).truncatingRemainder(dividingBy: 1)
        let running = progress >= 1 ? 3 : progress <= 0.02 ? 0 : inBlock < 0.5 ? 1 : 2
        let current: Int = switch part {
        case .embed: 0
        case .attention: 1
        case .mlp: 2
        case .unembed: 3
        case .word: 4
        default: running
        }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(lines.indices, id: \.self) { i in
                Text(lines[i])
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .fixedSize()
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(i == current ? Color.mapFocus : .clear, lineWidth: 2))
                    .opacity(i == current ? 1 : 0.5)
                if i == 2 { Text("these two repeat, once per block").font(.caption2).foregroundStyle(.secondary).padding(.leading, 6) }
            }
        }
        .allowsHitTesting(false)
    }

    private func slide(_ p: CGPoint) {
        part = nil
        if step == .run {
            let to = min(1, max(0, (p.y - 44) / (TransformerMap.unembed.minY - 44)))
            // Follows the finger down; a jump lower on the screen doesn't skip the model
            if progress < 1, to < progress + 0.25 { progress = max(progress, to) }
        } else if step == .jacobian {
            guard !done, p.x > 160 else { return }
            let to = TransformerMap.stop(at: p)
            withAnimation(.snappy) { missed = to > 1; stop = to }
        } else if step != .tuned || guess != nil {
            let to = TransformerMap.stop(at: p)
            guard to <= shown else { return }
            stop = to
            shown = max(shown, to + 1)
        }
    }

    private func tap(_ p: CGPoint) {
        let hit = TransformerMap.part(at: p, box: box)
        if hit == nil, step != .run { slide(p) } else { withAnimation(.snappy) { part = part == hit ? nil : hit } }
    }

    private var partFacts: some View {
        Group {
            if let part { Text("**\(part.name).** \(part.facts)") } else { Text("Tap any box to see what it is.") }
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

    // MARK: Scoring

    /// Toy numbers, four wide
    private static let toyWords: [(String, [Int])] = [("general", [-1, 0, 2, 1]), ("Mars", [1, 1, 0, -1]), ("red", [0, 1, 1, 1])]

    /// The one highest score, if there is one
    private var winner: String? {
        let scores = Self.toyWords.map { total($0.1) }, best = scores.max()!
        return scores.filter { $0 == best }.count == 1 ? Self.toyWords[scores.firstIndex(of: best)!].0 : nil
    }

    private func miniMap(_ lit: Set<MapPart>, focus: MapPart? = nil, marks: [Int] = []) -> some View {
        TransformerMap(lit: lit, focus: focus, marks: marks, bare: true)
            .frame(width: 354 * 0.42, height: 440 * 0.42, alignment: .leading)
            .frame(width: 66, alignment: .leading)
            .clipped()
    }

    private var score: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                miniMap([.stream], focus: .unembed)
                VStack(alignment: .leading, spacing: 8) {
                    Text("row for “is”, about to enter Unembed").font(.caption.bold())
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            VStack(spacing: 2) {
                                step(i, by: 1, "chevron.up")
                                number("\(row[i])", .mapLive)
                                step(i, by: -1, "chevron.down")
                            }
                        }
                    }
                    Text("Made-up numbers. A real row has thousands.").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Divider()
            ForEach(Self.toyWords.indices, id: \.self) { i in
                let (word, stored) = Self.toyWords[i]
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(word).font(.headline).frame(width: 70, alignment: .leading)
                        ForEach(0..<4, id: \.self) { number("\(stored[$0])", .mapStored) }
                        Spacer(minLength: 2)
                        Text("\(total(stored))").font(.title2.bold().monospacedDigit())
                            .contentTransition(.numericText())
                            .foregroundStyle(word == winner ? Color.mapFocus : .primary)
                    }
                    Text(zip(row, stored).map { "\(sign($0))·\(sign($1))" }.joined(separator: " + ") + " = \(total(stored))")
                        .font(.system(.footnote, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            Text("Purple: stored, one row per word piece. Green: computed.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .bentoCard()
    }

    private func step(_ i: Int, by n: Int, _ symbol: String) -> some View {
        Button { withAnimation(.snappy) { row[i] = min(3, max(-3, row[i] + n)) } } label: {
            Image(systemName: symbol).font(.headline).frame(width: 44, height: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(done)
        .opacity(done ? 0.2 : 1)
        .accessibilityLabel("\(n > 0 ? "Raise" : "Lower") number \(i + 1)")
    }

    private func total(_ stored: [Int]) -> Int { zip(row, stored).map(*).reduce(0, +) }
    private func sign(_ n: Int) -> String { n < 0 ? "(\(n))" : "\(n)" }

    private func number(_ s: String, _ color: Color, dashed: Bool = false) -> some View {
        Text(s).font(.system(.callout, design: .monospaced).bold()).lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 42, height: 32)
            .background(RoundedRectangle(cornerRadius: 7).fill(color.opacity(0.18)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(color, style: StrokeStyle(lineWidth: 1.4, dash: dashed ? [4, 2.5] : [])))
    }

    // MARK: Nudging

    /// Toy: how much each end number (down) moves per nudge of each middle number (across)
    private static let toyJ: [[Double]] = [[1, 0, 0.5, 0], [0, 2, 0, -1], [0.5, 0, 1, 0], [0, 1, 0, 1]]

    private var nudge: some View {
        let last = nudged.last
        return HStack(alignment: .top, spacing: 14) {
            miniMap([.stream, .attention, .mlp], marks: [2, 7])
            VStack(alignment: .leading, spacing: 8) {
                Text("row at 58%: tap to add 1").font(.caption.bold())
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        Button { withAnimation(.snappy) { nudged.removeAll { $0 == i }; nudged.append(i) } } label: {
                            Text(last == i ? "+1" : nudged.contains(i) ? "✓" : "+").font(.headline)
                                .frame(width: 44, height: 44)
                                .background(RoundedRectangle(cornerRadius: 8).fill((last == i ? Color.mapFocus : .mapLive).opacity(0.2)))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(last == i ? Color.mapFocus : .mapLive, lineWidth: last == i ? 2.5 : 1.4))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Nudge number \(i + 1)")
                    }
                }
                Label("through the blocks in between", systemImage: "arrow.down").font(.caption).foregroundStyle(.secondary)
                Text("row at the end moves by").font(.caption.bold())
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { r in number(last.map { signed(Self.toyJ[r][$0]) } ?? "0", .mapLive) }
                }
                Text("every nudge, one column each").font(.caption.bold()).padding(.top, 8)
                VStack(spacing: 5) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 8) {
                            ForEach(0..<4, id: \.self) { c in
                                number(nudged.contains(c) ? short(Self.toyJ[r][c]) : " ", c == last ? .mapFocus : .mapStored, dashed: true)
                            }
                        }
                    }
                }
                Text("Made-up numbers, one prompt.").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoCard()
    }

    private func short(_ d: Double) -> String { d == d.rounded() ? "\(Int(d))" : "\(d)" }
    private func signed(_ d: Double) -> String { d > 0 ? "+" + short(d) : short(d) }

    // MARK: Swap

    /// (what, can change, why)
    private static let swapParts: [(String, Bool, String)] = [
        ("the stream above the swap", false, "It was already computed. Nothing flows back up."),
        ("the stream below it", true, "Every block below reads the changed row."),
        ("MLP weights below it", false, "Weights are stored. They're the same for every input."),
        ("MLP neurons below it", true, "Neurons are computed from the row, so a new row means new neurons."),
        ("the J-lens matrix", false, "It was averaged once over many prompts, then kept."),
        ("the final word", true, "It's computed from the last row."),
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
                if checked { Image(systemName: right ? "checkmark" : "xmark").font(.caption.bold()).foregroundStyle(right ? Color.mapLive : .red) }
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
            ForEach([("Logit lens", "Straight to the last box. Often junk early, useful later."),
                     ("Tuned lens", "Through a translator trained to match the final prediction. Tends to skip the middle steps."),
                     ("J-lens", "Through an average of how nudges here move the end. Often shows middle steps earlier.")], id: \.0) { name, line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.title3.bold())
                    Text(line).foregroundStyle(.secondary)
                }
            }
            Link("Real readouts from Gurnee et al. 2026", destination: URL(string: "https://arxiv.org/abs/2607.15495")!)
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

/// The map with its boxes missing: put them back in order
private struct RebuildMap: View {
    @Binding var solved: Bool
    @State private var slots: [Int?] = Array(repeating: nil, count: 6)
    @State private var wrong: Set<Int> = []
    /// All six in order; now find where the lens comes back in
    @State private var built = false
    @State private var missed: Int?
    @State private var tray = [3, 0, 5, 2, 4, 1]

    /// In order, with what each one does
    private static let pieces: [(String, String, Color)] = [
        ("Embed", "word → row of numbers", .mapStored),
        ("Attention", "takes from earlier words", .mapAttention),
        ("MLP", "works on each row alone", .mapStored),
        ("Norm", "rescales the last row", .mapStored),
        ("Unembed", "row → a score per word", .mapStored),
        ("softmax", "scores → probabilities", .mapLive),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 6) {
                end("is")
                slot(0)
                VStack(spacing: 6) { slot(1); slot(2) }
                    .padding(6).padding(.top, 8)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                    .overlay(alignment: .topTrailing) {
                        Text("× many").font(.caption2.bold()).padding(.horizontal, 5).background(Color(.systemBackground)).offset(x: -10, y: -7)
                    }
                slot(3); slot(4); slot(5)
                end("next word")
            }
            .padding(14)
            .bentoCard()
            if built {
                Text(solved ? "" : missed == nil ? "The logit lens leaves partway down the blocks. Tap the box it goes to next." : missed! < 3 ? "That's a block or earlier. A lens skips the rest of the blocks." : "Close. Something has to happen to the row first.")
                    .font(.headline)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(tray.filter { !slots.contains($0) }, id: \.self) { p in
                        Button { place(p) } label: {
                            Text(Self.pieces[p].0).font(.headline).padding(.horizontal, 14).padding(.vertical, 10).bentoCard(cornerRadius: 12)
                        }
                        .buttonStyle(BentoPressStyle())
                    }
                }
                Text(wrong.isEmpty ? "Tap a piece to put it in the next gap. Tap it again to take it out." : "The red ones don't go there. What does each one need as input?")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func end(_ s: String) -> some View {
        Text(s).font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary, lineWidth: 1.2))
    }

    private func slot(_ i: Int) -> some View {
        let piece = slots[i].map { Self.pieces[$0] }, bad = wrong.contains(i)
        return HStack {
            Text(piece?.0 ?? " ").font(.headline)
            Spacer()
            if solved, let piece { Text(piece.1).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 9).fill((piece?.2 ?? .clear).opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .stroke(bad ? Color.red : solved && i == 3 ? .mapFocus : piece?.2 ?? Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: bad ? 2.5 : 1.4, dash: piece == nil ? [4, 3] : [])))
        .contentShape(Rectangle())
        .onTapGesture {
            guard !solved else { return }
            withAnimation(.snappy) {
                if built { missed = i == 3 ? nil : i; solved = i == 3 } else { slots[i] = nil; wrong = [] }
            }
        }
    }

    private func place(_ p: Int) {
        guard let gap = slots.firstIndex(of: nil) else { return }
        withAnimation(.snappy) {
            slots[gap] = p
            wrong = []
            if !slots.contains(nil) {
                wrong = Set(slots.indices.filter { slots[$0] != $0 })
                built = wrong.isEmpty
            }
        }
    }
}
