import SwiftUI
import GazeTraceKit

/// Draws the passage with the reader's scanpath (numbered fixation circles sized by duration,
/// arrows coloured by saccade type — regressions red, look-backs orange) or a dwell heat map.
struct ScanpathCanvas: View {
    enum Mode: String, CaseIterable, Identifiable { case scanpath = "Scanpath", heatmap = "Heat map"; var id: String { rawValue } }

    let layout: Layout
    let analysis: Analysis
    var upTo: Double = .infinity
    var mode: Mode = .scanpath
    var ink: Color = .white
    var showNumbers = true

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / max(1, layout.width)
            let maxDwell = max(1, analysis.words.map(\.dwell).max() ?? 1)

            // dwell shading behind words (heat map) and the words themselves
            for w in layout.words {
                let r = CGRect(x: w.x * s, y: w.y * s, width: w.w * s, height: w.h * s)
                if mode == .heatmap, w.i < analysis.words.count {
                    let v = analysis.words[w.i].dwell / maxDwell
                    if v > 0 {
                        ctx.fill(Path(roundedRect: r.insetBy(dx: -2 * s, dy: -1 * s), cornerRadius: 4 * s),
                                 with: .color(Color(red: 0.96, green: (180 - 120 * v) / 255, blue: (60 - 30 * v) / 255).opacity(0.12 + 0.55 * v)))
                    }
                }
                ctx.draw(Text(w.text).font(.system(size: layout.fontSize * s)).foregroundColor(ink.opacity(mode == .scanpath ? 0.55 : 0.9)),
                         at: CGPoint(x: r.midX, y: r.midY))
            }

            let fix = analysis.fixations
            func pt(_ f: Fixation) -> CGPoint { CGPoint(x: f.x * s, y: f.cy * s) }
            func radius(_ f: Fixation) -> Double { max(4, min(22, 3 + f.dur.squareRoot() * 0.7)) * max(0.6, s) }

            if mode == .heatmap {
                for f in fix where f.start <= upTo {
                    let r = radius(f) * 2.2
                    let c = pt(f)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                             with: .radialGradient(Gradient(colors: [Color.red.opacity(min(0.6, 0.15 + f.dur / 900)), .clear]),
                                                   center: c, startRadius: 0, endRadius: r))
                }
                return
            }

            let shown = fix.filter { $0.start <= upTo }.count
            for sc in analysis.saccades where sc.to < shown {
                let a = pt(fix[sc.from]), b = pt(fix[sc.to])
                let color = Theme.color(sc.kind)
                var path = Path()
                path.move(to: a); path.addLine(to: b)
                ctx.stroke(path, with: .color(color.opacity(sc.kind == .returnSweep ? 0.5 : 0.9)),
                           style: StrokeStyle(lineWidth: (sc.kind.isRegression ? 2.2 : 1.4) * max(0.7, s), dash: sc.kind == .returnSweep ? [5, 4] : []))
                // arrowhead
                let ang = atan2(b.y - a.y, b.x - a.x)
                let len = hypot(b.x - a.x, b.y - a.y)
                if len > 12 {
                    let tip = CGPoint(x: b.x - cos(ang) * radius(fix[sc.to]), y: b.y - sin(ang) * radius(fix[sc.to]))
                    let h = 7 * max(0.7, s)
                    var head = Path()
                    head.move(to: tip)
                    head.addLine(to: CGPoint(x: tip.x - h * cos(ang - 0.45), y: tip.y - h * sin(ang - 0.45)))
                    head.addLine(to: CGPoint(x: tip.x - h * cos(ang + 0.45), y: tip.y - h * sin(ang + 0.45)))
                    head.closeSubpath()
                    ctx.fill(head, with: .color(color))
                }
            }
            for (k, f) in fix.prefix(shown).enumerated() {
                let r = radius(f), c = pt(f)
                let incoming = k > 0 ? analysis.saccades.first(where: { $0.to == k })?.kind : nil
                let color = Theme.color(incoming)
                let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(k == shown - 1 && upTo.isFinite ? 0.85 : 0.35)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.2)
                if showNumbers && r > 6 {
                    ctx.draw(Text("\(k + 1)").font(.system(size: max(7, min(12, r * 0.9)), weight: .bold)).foregroundColor(ink), at: c)
                }
            }
        }
        .aspectRatio(layout.width / max(1, layout.height), contentMode: .fit)
    }
}

struct LegendView: View {
    var body: some View {
        let kinds: [SaccadeKind] = [.progressive, .regression, .lineRegression, .returnSweep, .lineSkip]
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(kinds, id: \.self) { k in
                HStack(spacing: 6) {
                    Capsule().fill(Theme.color(k)).frame(width: 18, height: 4)
                    Text(k.label).font(.caption2).foregroundStyle(Theme.muted)
                }
            }
        }
    }
}
