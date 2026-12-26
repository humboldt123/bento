import SwiftUI

struct FlashcardsView: View {
    private let progress = StudyProgress.shared
    private let store = DeckStore.shared
    @State private var reel: [Flashcard]?
    @State private var lesson: Lesson?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Button {
                        reel = []
                    } label: {
                        Label("Scroll the reel", systemImage: "rectangle.portrait.on.rectangle.portrait.angled")
                    }
                    .buttonStyle(BentoButtonStyle())

                    ForEach(Lesson.all) { l in
                        Button { lesson = l } label: { LessonCard(lesson: l) }
                            .buttonStyle(BentoPressStyle())
                    }

                    if store.decks.isEmpty {
                        VStack(spacing: 8) {
                            if store.isRefreshing { ProgressView() }
                            Text(store.problem ?? (store.isRefreshing ? "Loading decks from Notion…" : "No decks yet. Add some in Notion › Bento › Decks."))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(24)
                    } else if let problem = store.problem {
                        Text(problem)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(store.decks) { deck in
                        NavigationLink(value: deck.id) {
                            DeckCard(deck: deck, summary: StudyProgress.summary(due: progress.reviewsDue(in: deck), new: progress.newCount(in: deck)),
                                     mastery: progress.mastery(of: deck))
                        }
                        .buttonStyle(BentoPressStyle())
                    }
                }
                .padding(20)
            }
            .background(Color.bentoPaper.ignoresSafeArea())
            .navigationTitle("learn")
            .fullScreenCover(item: $lesson) { $0.view }
            .fullScreenCover(isPresented: Binding(get: { reel != nil }, set: { if !$0 { reel = nil } })) {
                ReelView(title: "All decks", decks: store.decks)
            }
            .bentoCloseButton()
            .navigationDestination(for: String.self) { id in
                if let deck = store.decks.first(where: { $0.id == id }) {
                    DeckView(deck: deck)
                }
            }
        }
        .fontDesign(.rounded)
        .task { await store.refreshIfStale() }
        .refreshable { await store.refresh() }
    }
}

private struct DeckCard: View {
    let deck: Deck
    let summary: String
    let mastery: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: deck.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .overlay(Circle().stroke(Color.primary, lineWidth: 1.5))
                Spacer()
                Text(summary)
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .overlay(Capsule().stroke(Color.primary, lineWidth: 1))
            }
            Text(deck.title)
                .font(.title3.bold())
            Text("\(deck.subtitle) · \(deck.cards.count) cards")
                .font(.caption)
                .foregroundStyle(.secondary)
            ProgressView(value: mastery)
                .tint(.primary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoCard()
    }
}

// MARK: - Deck

struct DeckView: View {
    let deck: Deck
    /// Study and reel order (shared with the reel's shuffle button)
    @AppStorage("shuffleCards") private var shuffle = false
    @State private var studying = false
    @State private var reeling = false
    @State private var assembling: [AssembleQuiz]?
    @State private var drawingUML = false
    private let progress = StudyProgress.shared

    var body: some View {
        List {
            Section {
                Button {
                    studying = true
                } label: {
                    Label("Study \(progress.due(in: deck).count) cards", systemImage: "play.fill")
                }
                .buttonStyle(BentoButtonStyle())
                .disabled(progress.due(in: deck).isEmpty)
                .listRowInsets(EdgeInsets(top: 4, leading: 2, bottom: 6, trailing: 4))
                .listRowBackground(Color.clear)
            }

            Section {
                Button {
                    reeling = true
                } label: {
                    Label("Reel", systemImage: "rectangle.portrait.on.rectangle.portrait.angled")
                }
                Toggle(isOn: $shuffle) {
                    Label("Shuffle", systemImage: "shuffle")
                }
                .tint(.primary)
                if !deck.quizzes.isEmpty {
                    Button {
                        assembling = deck.quizzes.shuffled()
                    } label: {
                        Label("Build the equations", systemImage: "puzzlepiece")
                    }
                }
                if !deck.uml.isEmpty {
                    Button {
                        drawingUML = true
                    } label: {
                        Label("Draw the UML", systemImage: "rectangle.connected.to.line.below")
                    }
                }
                if !deck.ladder.isEmpty {
                    NavigationLink {
                        UnitLadderView(quantities: deck.ladder)
                    } label: {
                        Label("Unit ladder", systemImage: "stairs")
                    }
                }
            }

            Section("All cards") {
                ForEach(deck.cards) { card in
                    NavigationLink {
                        ScrollView {
                            CardFace(card: card, showBack: true)
                                .padding(20)
                                .bentoCard()
                                .padding()
                        }
                        .bentoScreen()
                    } label: {
                        HStack {
                            Text(TeXPlain.convert(card.front.components(separatedBy: "\n").first ?? card.front))
                                .lineLimit(2)
                            Spacer()
                            BoxDots(box: progress.box(of: card))
                        }
                    }
                }
            }

            Section {
                Button("Reset progress", role: .destructive) { progress.reset(deck) }
            }
        }
        .bentoScreen()
        .navigationTitle(deck.title)
        .fullScreenCover(isPresented: $studying) {
            StudySession(deck: deck)
        }
        .fullScreenCover(isPresented: Binding(get: { assembling != nil }, set: { if !$0 { assembling = nil } })) {
            AssembleSession(title: deck.title, quizzes: assembling ?? [])
        }
        .fullScreenCover(isPresented: $drawingUML) {
            UMLSession(quizzes: deck.uml.shuffled())
        }
        .fullScreenCover(isPresented: $reeling) {
            ReelView(title: deck.title, decks: [deck])
        }
    }
}

private struct BoxDots: View {
    let box: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { i in
                Circle()
                    .fill(i < box ? Color.primary : Color.primary.opacity(0.12))
                    .frame(width: 5, height: 5)
            }
        }
    }
}

// MARK: - Study

struct StudySession: View {
    let deck: Deck
    @Environment(\.dismiss) private var dismiss
    @State private var queue: [Flashcard] = []
    @AppStorage("shuffleCards") private var shuffle = false
    @State private var flipped = false
    /// An interactive card has been answered (it records itself)
    @State private var answered = false
    @State private var right = 0
    @State private var total = 0
    private let progress = StudyProgress.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let card = queue.first {
                    ScrollView {
                        CardFace(card: card, showBack: card.isInteractive ? false : flipped) { correct in
                            progress.record(card, correct: correct)
                            total += 1
                            if correct { right += 1 }
                            answered = true
                        }
                            .padding(20)
                            .frame(maxWidth: .infinity, minHeight: 360)
                            .bentoCard()
                            .padding(.horizontal, 4)
                            .onTapGesture {
                                guard !card.isInteractive else { return }
                                withAnimation(.snappy) { flipped.toggle() }
                            }
                            .id(card.id)
                    }

                    if card.isInteractive {
                        if answered {
                            Button("Next") {
                                answered = false
                                queue.removeFirst()
                            }
                            .buttonStyle(BentoButtonStyle())
                        } else {
                            Text("Answer on the card")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(height: 52)
                        }
                    } else if flipped {
                        HStack(spacing: 14) {
                            answerButton("Missed", symbol: "xmark", correct: false, card: card)
                            answerButton("Got it", symbol: "checkmark", correct: true, card: card)
                        }
                    } else {
                        Text("Tap the card to flip")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(height: 52)
                    }
                } else {
                    Spacer()
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 56))
                    Text(total == 0 ? "Nothing to review" : "\(right)/\(total) right")
                        .font(.title.bold())
                    Text("Missed cards come back in 10 minutes; the rest come back for review later.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
            }
            .padding()
            .background(Color.bentoPaper.ignoresSafeArea())
            .navigationTitle(queue.isEmpty ? deck.title : "\(queue.count) left")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .fontDesign(.rounded)
        .onAppear { queue = shuffle ? progress.due(in: deck).shuffled() : progress.due(in: deck) }
    }

    private func answerButton(_ title: String, symbol: String, correct: Bool, card: Flashcard) -> some View {
        Button {
            progress.record(card, correct: correct)
            total += 1
            if correct { right += 1 }
            flipped = false
            queue.removeFirst()
        } label: {
            Label(title, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .bentoCard(cornerRadius: 16)
        }
        .buttonStyle(BentoPressStyle())
    }
}

/// Front, or front + back (with diagram) once flipped
struct CardFace: View {
    let card: Flashcard
    let showBack: Bool
    /// Interactive cards report whether you got them right
    var onResult: ((Bool) -> Void)? = nil

    @State private var engineHeight: CGFloat = 200

    var body: some View {
        if card.isInteractive, let payload = card.payload {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(card: card)
                if let image = card.image { CardImage(url: image) }
                // Interactive cards are answered, not flipped: showBack means "show it solved"
                CardEngine(payload: payload, reveal: showBack, height: $engineHeight) { onResult?($0) }
                    .frame(height: engineHeight)
                    .id(card.id + (showBack ? "-solved" : ""))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            flipFace
        }
    }

    private var flipFace: some View {
        VStack(alignment: .leading, spacing: 16) {
            CardHeader(card: card)
            MathText(card.front, size: 22, bold: true)
            if let image = card.image, card.imageOnFront { CardImage(url: image) }

            if showBack {
                Divider()
                MathText(card.back, size: 17)
                if let image = card.image, !card.imageOnFront { CardImage(url: image) }
                if let diagram = card.diagram {
                    UMLDiagramView(diagram: diagram)
                        .padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}

/// Tag on the left, flag button on the right
private struct CardHeader: View {
    let card: Flashcard
    @State private var flagging = false
    private var store: DeckStore { DeckStore.shared }

    var body: some View {
        let flagged = store.flags[card.id] != nil
        HStack {
            if let tag = card.tag {
                Text(tag.uppercased())
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                flagging = true
            } label: {
                Image(systemName: flagged ? "flag.fill" : "flag")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(flagged ? Color.red : Color.secondary.opacity(0.6))
                    .frame(width: 32, height: 28, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(flagged ? "Flagged as a bad card" : "Flag as a bad card")
        }
        .sheet(isPresented: $flagging) {
            FlagSheet(card: card, existing: store.flags[card.id])
                .presentationDetents([.medium])
        }
    }
}

/// "What's wrong with this card?" Saved to Notion for whoever fixes the deck later
private struct FlagSheet: View {
    let card: Flashcard
    let existing: String?
    @State private var note = ""
    @Environment(\.dismiss) private var dismiss

    private let quick = ["Wrong answer", "Unclear question", "Too easy", "Too long", "Bad picture", "Formatting broken"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(TeXPlain.convert(card.front.components(separatedBy: "\n").first ?? card.front))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                    Text("What's wrong? (optional)").font(.headline)
                    TextField("e.g. the answer should mention…", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(12)
                        .bentoCard(cornerRadius: 14)
                    FlowLayout(spacing: 8) {
                        ForEach(quick, id: \.self) { q in
                            Button {
                                note = note.isEmpty ? q : note + "; " + q
                            } label: {
                                Text(q)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .overlay(Capsule().stroke(Color.primary, lineWidth: 1.2))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if existing != nil {
                        Button("Unflag", role: .destructive) {
                            DeckStore.shared.setFlag(cardId: card.id, feedback: nil)
                            dismiss()
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(20)
            }
            .background(Color.bentoPaper.ignoresSafeArea())
            .navigationTitle(existing == nil ? "Flag this card" : "Flagged")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Flag" : "Save") {
                        DeckStore.shared.setFlag(cardId: card.id, feedback: note.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                }
            }
            .onAppear { note = existing ?? "" }
        }
    }
}

/// A card's picture on a white plate (diagrams are drawn for white), tap to see it full screen
struct CardImage: View {
    let url: URL
    @State private var image: UIImage?
    @State private var failed = false
    @State private var zoomed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 260)
                    .padding(8)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.2)))
                    .onTapGesture { zoomed = true }
            } else if failed {
                Label("Image didn't load", systemImage: "photo.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.06)).frame(height: 160)
                    .overlay(ProgressView())
            }
        }
        .task(id: url) { await load() }
        .fullScreenCover(isPresented: $zoomed) {
            ZoomedImage(image: image) { zoomed = false }
        }
    }

    /// Cached on disk (URLCache), so cards keep their pictures offline
    private func load() async {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        request.setValue("Bento/1.0 (personal flashcards)", forHTTPHeaderField: "User-Agent")
        if let (data, _) = try? await CardImage.session.data(for: request), let img = UIImage(data: data) {
            image = img
        } else {
            failed = true
        }
    }

    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 300 << 20, diskPath: "card-images")
        return URLSession(configuration: config)
    }()
}

private struct ZoomedImage: View {
    let image: UIImage?
    let close: () -> Void
    @State private var scale: CGFloat = 1
    @State private var base: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnifyGesture()
                        .onChanged { scale = max(1, base * $0.magnification) }
                        .onEnded { _ in base = scale })
                    .onTapGesture(count: 2) { withAnimation { scale = scale > 1 ? 1 : 2.5; base = scale } }
                    .padding()
            }
            Button(action: close) {
                Image(systemName: "xmark").font(.headline).foregroundStyle(.black)
                    .frame(width: 40, height: 40).background(Color.black.opacity(0.08), in: Circle())
            }
            .padding()
        }
    }
}

// MARK: - Unit ladder

/// Every quantity as "A × B = C", grouped, so you can see how units build on each other
struct UnitLadderView: View {
    let quantities: [UnitQuantity]

    private var groups: [(String, [UnitQuantity])] {
        var order: [String] = []
        for q in quantities where !order.contains(q.group) { order.append(q.group) }
        return order.map { g in (g, quantities.filter { $0.group == g }) }
    }

    var body: some View {
        List {
            ForEach(groups, id: \.0) { group, items in
                Section(group) {
                    ForEach(items) { q in
                        VStack(alignment: .leading, spacing: 4) {
                            if let (l, op, r) = q.built {
                                HStack(spacing: 6) {
                                    chip(l)
                                    Text(op).font(.headline)
                                    chip(r)
                                    Text("=").font(.headline)
                                    chip(q.name, bold: true)
                                }
                            }
                            MathText("$\(q.formula)$   ·   $\(q.unit) = \(q.expanded)$", size: 15)
                            if let note = q.note {
                                MathText(note, size: 13)
                                    .opacity(0.65)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .bentoScreen()
        .navigationTitle("Unit ladder")
    }

    private func chip(_ text: String, bold: Bool = false) -> some View {
        Text(text)
            .font(.caption.weight(bold ? .bold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(bold ? Color.primary : Color.clear, in: Capsule())
            .foregroundStyle(bold ? Color(.systemBackground) : .primary)
            .overlay(Capsule().stroke(Color.primary, lineWidth: 1))
    }
}
