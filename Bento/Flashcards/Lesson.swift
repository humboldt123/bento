import SwiftUI

// Lessons teach something before flashcards review it. What they share: you act on one real thing and
// see it change, names come after the idea, and the whole stays on screen with only the current part lit.
// A question has to be a real puzzle about what's on screen: never one the text above just answered,
// never with filler options.

struct Lesson: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String

    @MainActor static let all = [
        Lesson(id: "model", title: "How does it pick a word?", subtitle: "Inside a language model", symbol: "text.cursor"),
        Lesson(id: "lenses", title: "What's it thinking?", subtitle: "Reading a model partway through", symbol: "eyeglasses"),
        Lesson(id: "quantum-spread", title: "Where is the electron?", subtitle: "Average position and spread", symbol: "atom"),
    ]

    @MainActor @ViewBuilder var view: some View {
        switch id {
        case "model": ModelLessonView()
        case "lenses": LensLessonView()
        case "quantum-spread": QuantumLessonView()
        default: EmptyView()
        }
    }
}

/// Close button, progress, scrolling content, and Continue once the step is done
struct LessonShell<Content: View>: View {
    let step: Int
    let count: Int
    let done: Bool
    let next: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44) }
                    .foregroundStyle(.primary)
                    .accessibilityLabel("Close")
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule().fill(Color.primary.opacity(i < step || (i == step && done) ? 1 : 0.15)).frame(height: 5)
                    }
                }
            }
            .padding(.leading, 10).padding(.trailing, 24)
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button("Continue", action: next)
                .buttonStyle(BentoButtonStyle())
                .padding(.horizontal, 20).padding(.vertical, 8)
                .opacity(done ? 1 : 0)
                .disabled(!done)
        }
        .background(Color.bentoPaper.ignoresSafeArea())
        .fontDesign(.rounded)
    }
}

/// A lesson on the flashcards screen
struct LessonCard: View {
    let lesson: Lesson
    @AppStorage private var finished: Bool

    init(lesson: Lesson) {
        self.lesson = lesson
        _finished = AppStorage(wrappedValue: false, "lessonDone-" + lesson.id)
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: lesson.symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 36, height: 36)
                .overlay(Circle().stroke(Color.primary, lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title).font(.title3.bold())
                Text(lesson.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: finished ? "checkmark" : "play.fill").font(.headline)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoCard()
    }
}
