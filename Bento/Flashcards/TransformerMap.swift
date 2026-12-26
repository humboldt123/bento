import SwiftUI

/// Colors mean the same thing on every map: purple is stored, green is computed for this prompt,
/// pink is attention, orange is the one thing to look at.
extension Color {
    static let mapStored = Color(light: Color(red: 0.49, green: 0.36, blue: 0.80), dark: Color(red: 0.68, green: 0.58, blue: 0.95))
    static let mapLive = Color(light: Color(red: 0.16, green: 0.62, blue: 0.36), dark: Color(red: 0.36, green: 0.80, blue: 0.52))
    static let mapAttention = Color(light: Color(red: 0.87, green: 0.35, blue: 0.58), dark: Color(red: 0.96, green: 0.55, blue: 0.72))
    static let mapFocus = Color.orange
}

enum MapPart: Hashable {
    case embed, attention, mlp, stream, unembed, word, translator, jacobian

    var name: String {
        switch self {
        case .embed: "Embed"
        case .attention: "Attention"
        case .mlp: "MLP"
        case .stream: "The row (residual stream)"
        case .unembed: "Norm + Unembed"
        case .word: "Next word"
        case .translator: "Translator"
        case .jacobian: "J"
        }
    }

    /// What it does, in plain words
    var facts: String {
        switch self {
        case .embed: "Stored. A table with one row of numbers for each word."
        case .attention: "The only piece that copies from earlier words."
        case .mlp: "Combines what's already in one word's row. Its own numbers are stored."
        case .stream: "The row on its way down. Every block reads it and adds to it."
        case .unembed: "Norm rescales the row. Unembed gives every word a score."
        case .word: "The word with the highest score."
        case .translator: "Trained once for each depth so the last box gives the model's final prediction, then kept."
        case .jacobian: "Each box: how far one end number moves per +1 to one number here. Averaged once per layer over many prompts, then frozen."
        }
    }
}

/// A decoder-only transformer, top to bottom. The thick line is the last word's stream; attention and MLP
/// each read from it and add back, and only attention reaches the earlier words. A lens is a detour from a
/// stop to the end.
struct TransformerMap: View {
    struct Readout {
        let name: String
        let words: [String]
        /// How many stops have been read
        var shown: Int
    }

    var lit: Set<MapPart> = []
    var focus: MapPart?
    /// How far the signal has run, 0...1 (nil: all the way)
    var progress: Double?
    /// Stop the detour leaves from
    var detour: Int?
    /// The detour's own matrix, if the lens has one
    var detourBox: MapPart?
    var readouts: [Readout] = []
    var word: String?
    /// Two earlier words of the prompt, whose streams attention reads
    var earlier = ["planet", "sun"]
    /// The word whose stream the blocks are drawn beside
    var reader = "is"
    /// A concept swapped at every word, over the middle layers
    var swap: String?
    /// Stops marked on the stream
    var marks: [Int] = []
    /// The blocks being talked about, 0...7 (nil: all of them)
    var blocks: Set<Int>?
    /// Shapes only, for small copies
    var bare = false

    static let size = CGSize(width: 354, height: 440)
    static let depths = [42, 50, 58, 67, 75, 83, 92, 100]
    static let streamX: CGFloat = 84
    static let earlierX: [CGFloat] = [22, 57]
    static let detourX: CGFloat = 161
    static func stopY(_ i: Int) -> CGFloat { 96 + CGFloat(i) * 38 }
    static let embed = CGRect(x: 2, y: 25, width: 104, height: 19)
    static let unembed = CGRect(x: 38, y: 379, width: 92, height: 22)
    static let detourBoxRect = CGRect(x: 143, y: 378, width: 48, height: 24)
    /// Left edge of what's free beside the blocks
    static let blocksEnd: CGFloat = 148

    /// A small copy that shows where something is, without labels
    @MainActor static func mini(_ lit: Set<MapPart>, focus: MapPart? = nil, marks: [Int] = [], blocks: Set<Int>? = nil) -> some View {
        TransformerMap(lit: lit, focus: focus, marks: marks, blocks: blocks, bare: true)
            .frame(width: size.width * 0.42, height: size.height * 0.42, alignment: .leading)
            .frame(width: 66, alignment: .leading)
            .clipped()
    }

    /// Block rows: the first covers everything up to the first stop
    private static var blockYs: [CGFloat] { [70] + (0..<7).map { stopY($0) + 19 } }

    /// Whether a signal this far down is at an MLP rather than at attention
    static func inMLP(at progress: Double) -> Bool {
        let y = 44 + (unembed.minY - 44) * progress
        return y >= blockYs.min { abs($0 - y) < abs($1 - y) }!
    }

    static func part(at p: CGPoint, box: MapPart?) -> MapPart? {
        if let box, detourBoxRect.insetBy(dx: -10, dy: -10).contains(p) { return box }
        if p.y < 48, p.x < 116 { return .embed }
        if p.y > 404, p.x < 136 { return .word }
        if p.y > 366, p.x < 136 { return .unembed }
        if (98..<160).contains(p.x), let y = blockYs.min(by: { abs($0 - p.y) < abs($1 - p.y) }) {
            return p.y < y ? .attention : .mlp
        }
        return p.x < 98 ? .stream : nil
    }

    static func stop(at p: CGPoint) -> Int { min(7, max(0, Int(((p.y - stopY(0)) / 38).rounded()))) }

    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / Self.size.width, y: size.width / Self.size.width)
            draw(ctx)
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
        .accessibilityLabel("Transformer from top to bottom: Embed, blocks of attention and MLP beside the residual stream, Norm and Unembed, next word")
    }

    private func alpha(_ part: MapPart) -> Double { lit.contains(part) || focus == part ? 1 : 0.28 }
    private func ink(_ part: MapPart, _ base: Color) -> Color { focus == part ? .mapFocus : base }

    private func draw(_ ctx: GraphicsContext) {
        let x = Self.streamX, end = Self.unembed.minY
        let reached = progress.map { 44 + (end - 44) * $0 } ?? end
        let leaves = detour.map(Self.stopY)

        // The prompt's words, each with its own stream
        for (word, wx) in zip(earlier, Self.earlierX) {
            chip(ctx, word, at: CGPoint(x: wx, y: 11), color: .secondary, size: 9.5)
            line(ctx, [CGPoint(x: wx, y: 44), CGPoint(x: wx, y: end - 6)], .mapLive, 4, 0.22)
        }
        chip(ctx, reader, at: CGPoint(x: x, y: 11), color: .primary)

        // Blocks: attention reads this stream and the earlier ones, then adds. The MLP reads the result, then adds
        for (i, y) in Self.blockYs.enumerated() {
            let skipped = leaves.map { y > $0 } ?? false
            let fade = skipped || y > reached || blocks?.contains(i) == false ? 0.3 : 1.0
            for (part, cy, label) in [(MapPart.attention, y - 8.5, "attn"), (.mlp, y + 8.5, "MLP")] {
                let r = CGRect(x: 104, y: cy - 7.5, width: 44, height: 15)
                let shape = Path(roundedRect: r, cornerRadius: 4.5)
                let color = ink(part, part == .attention ? .mapAttention : .mapStored)
                let a = alpha(part) * fade
                if part == .attention {
                    for wx in Self.earlierX { line(ctx, [CGPoint(x: wx, y: cy), CGPoint(x: x, y: cy)], color, 1, a * 0.8) }
                    for wx in Self.earlierX { ctx.fill(Path(ellipseIn: CGRect(x: wx - 2, y: cy - 2, width: 4, height: 4)), with: .color(color.opacity(a))) }
                }
                line(ctx, [CGPoint(x: x, y: cy - 3), CGPoint(x: 104, y: cy - 3)], color, 1, a)
                line(ctx, [CGPoint(x: x, y: cy + 3), CGPoint(x: 104, y: cy + 3)], color, 1, a)
                var c = ctx
                c.opacity = a
                c.fill(shape, with: .color(Color(.systemBackground)))
                c.fill(shape, with: .color(color.opacity(0.16)))
                c.stroke(shape, with: .color(color), lineWidth: focus == part ? 2.2 : 1.2)
                text(c, label, at: CGPoint(x: r.midX, y: r.midY), size: 10, weight: .bold)
            }
        }

        // The last word's stream: green as far as the signal has run, faded where a detour skips it
        line(ctx, [CGPoint(x: x, y: 44), CGPoint(x: x, y: end)], Color(.systemBackground), 7, 1)
        line(ctx, [CGPoint(x: x, y: 44), CGPoint(x: x, y: end)], .mapLive, 7, 0.18)
        let solid = min(reached, leaves ?? end)
        if solid > 44 {
            line(ctx, [CGPoint(x: x, y: 44), CGPoint(x: x, y: solid)], focus == .stream ? .mapFocus : .mapLive, 7, alpha(.stream))
        }

        // Stored tables. Each is wider at the bottom: one word in, many numbers out; one row in, many scores out
        trapezoid(ctx, Self.embed, "Embed", ink(.embed, .mapStored), alpha(.embed))
        trapezoid(ctx, Self.unembed, "Norm+Unembed", ink(.unembed, .mapStored), alpha(.unembed))

        // The detour
        if let detour {
            let y = Self.stopY(detour), dx = Self.detourX, my = Self.unembed.midY
            var path = Path()
            path.addLines([CGPoint(x: x, y: y), CGPoint(x: dx, y: y), CGPoint(x: dx, y: my), CGPoint(x: Self.unembed.maxX + 2, y: my)])
            ctx.stroke(path, with: .color(.mapFocus), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            arrowHead(ctx, at: CGPoint(x: Self.unembed.maxX + 1, y: my))
            let dot = CGRect(x: x - 9, y: y - 9, width: 18, height: 18)
            ctx.fill(Path(ellipseIn: dot), with: .color(.mapFocus))
            ctx.stroke(Path(ellipseIn: dot), with: .color(Color(.systemBackground)), lineWidth: 2.5)
        }
        if let detourBox {
            let shape = Path(roundedRect: Self.detourBoxRect, cornerRadius: 5)
            ctx.fill(shape, with: .color(Color(.systemBackground)))
            ctx.stroke(shape, with: .color(.mapStored), style: StrokeStyle(lineWidth: 1.6, dash: [4, 2.5]))
            text(ctx, detourBox == .jacobian ? "J" : "translate", at: CGPoint(x: Self.detourBoxRect.midX, y: Self.detourBoxRect.midY), size: 8.5, weight: .bold)
        }

        // Running signal
        if progress != nil, reached < end {
            ctx.fill(Path(ellipseIn: CGRect(x: x - 9, y: reached - 9, width: 18, height: 18)), with: .color(.mapFocus))
        }

        for i in marks {
            ctx.fill(Path(ellipseIn: CGRect(x: x - 11, y: Self.stopY(i) - 11, width: 22, height: 22)), with: .color(.mapFocus))
        }

        if let swap {
            let band = CGRect(x: 6, y: Self.stopY(2), width: 92, height: Self.stopY(4) - Self.stopY(2))
            ctx.fill(Path(roundedRect: band, cornerRadius: 8), with: .color(.mapFocus.opacity(0.22)))
            ctx.stroke(Path(roundedRect: band, cornerRadius: 8), with: .color(.mapFocus), lineWidth: 2)
            for (i, s) in swap.split(separator: "\n").enumerated() {
                text(ctx, String(s), at: CGPoint(x: 154, y: band.midY - 12 + CGFloat(i) * 13), size: 11, weight: .bold, anchor: .leading)
            }
        }

        // Next word
        line(ctx, [CGPoint(x: Self.unembed.midX, y: 400), CGPoint(x: Self.unembed.midX, y: 409)], .primary, 1.5, 0.5)
        if let word { chip(ctx, word, at: CGPoint(x: Self.unembed.midX, y: 421), color: ink(.word, .mapLive)) }

        // Words read at each stop
        guard !readouts.isEmpty else { return }
        for (i, d) in Self.depths.enumerated() {
            text(ctx, d == 100 ? "end" : "\(d)%", at: CGPoint(x: 186, y: Self.stopY(i)), size: 10, color: .secondary)
        }
        let column = (Self.size.width - 202) / CGFloat(readouts.count)
        for (c, readout) in readouts.enumerated() {
            let cx = 202 + column * (CGFloat(c) + 0.5), newest = c == readouts.count - 1
            text(ctx, readout.name, at: CGPoint(x: cx, y: 70), size: 11, weight: .bold, color: newest ? .primary : .secondary)
            for i in 0..<min(readout.shown, 8) {
                let here = newest && i == detour
                text(ctx, readout.words[i], at: CGPoint(x: cx, y: Self.stopY(i)), size: here ? 15 : 12.5, weight: .bold,
                     color: here ? .mapFocus : newest ? .primary : .secondary)
            }
        }
    }

    // MARK: Drawing

    private func line(_ ctx: GraphicsContext, _ p: [CGPoint], _ color: Color, _ width: CGFloat, _ alpha: Double) {
        var path = Path()
        path.addLines(p)
        ctx.stroke(path, with: .color(color.opacity(alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func arrowHead(_ ctx: GraphicsContext, at p: CGPoint) {
        var path = Path()
        path.addLines([CGPoint(x: p.x + 7, y: p.y - 5), p, CGPoint(x: p.x + 7, y: p.y + 5)])
        ctx.stroke(path, with: .color(.mapFocus), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    private func trapezoid(_ ctx: GraphicsContext, _ r: CGRect, _ label: String, _ color: Color, _ alpha: Double) {
        var ctx = ctx
        ctx.opacity = alpha
        var path = Path()
        path.addLines([CGPoint(x: r.minX + 7, y: r.minY), CGPoint(x: r.maxX - 7, y: r.minY),
                       CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        path.closeSubpath()
        ctx.fill(path, with: .color(Color(.systemBackground)))
        ctx.fill(path, with: .color(color.opacity(0.2)))
        ctx.stroke(path, with: .color(color), lineWidth: 1.4)
        text(ctx, label, at: CGPoint(x: r.midX, y: r.midY), size: 10, weight: .bold)
    }

    private func chip(_ ctx: GraphicsContext, _ s: String, at p: CGPoint, color: Color, size: CGFloat = 12) {
        let w = max(22, CGFloat(s.count) * size * 0.58 + 9)
        let shape = Path(roundedRect: CGRect(x: p.x - w / 2, y: p.y - 10, width: w, height: 20), cornerRadius: 6)
        ctx.fill(shape, with: .color(Color(.systemBackground)))
        ctx.stroke(shape, with: .color(color), lineWidth: 1.4)
        text(ctx, s, at: p, size: size, weight: .bold)
    }

    private func text(_ ctx: GraphicsContext, _ s: String, at p: CGPoint, size: CGFloat, weight: Font.Weight = .medium,
                      color: Color = .primary, anchor: UnitPoint = .center) {
        guard !bare else { return }
        ctx.draw(Text(s).font(.system(size: size, weight: weight, design: .rounded)).foregroundStyle(color), at: p, anchor: anchor)
    }
}
