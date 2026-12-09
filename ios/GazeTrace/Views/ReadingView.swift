import SwiftUI
import UIKit
import GazeTraceKit

/// Lays the passage out word by word (so every word's bounding box is known exactly), fitted to
/// the screen without scrolling, and records gaze in passage coordinates while you read.
struct ReadingView: View {
    @ObservedObject var engine: GazeEngine
    let passage: Passage
    var onNeedsRecalibration: () -> Void
    var onDone: (GazeTraceKit.Layout, (samples: [GazeSample], eye: [EyeSample], blinks: [BlinkEvent], durationMs: Double)) -> Void

    @State private var layout: GazeTraceKit.Layout?
    @State private var origin: CGPoint = .zero
    @State private var showGaze = false
    @State private var started = false
    @State private var sizeKey: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            let area = geo.frame(in: .global)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Text(passage.title).font(.headline)
                    Spacer()
                }
                .frame(height: 36)
                .padding(.top, 8)
                if let layout {
                    passageView(layout)
                        .frame(width: layout.width, height: layout.height)
                        .background(GeometryReader { g in
                            Color.clear.onAppear { begin(g.frame(in: .global).origin) }
                                .onChange(of: g.frame(in: .global).origin) { _, o in origin = o }
                        })
                        .id("\(layout.width)x\(layout.height)")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Spacer()
                }
                HStack {
                    if engine.mode == .trueDepth {
                        Toggle("Show gaze", isOn: $showGaze).toggleStyle(.button).font(.footnote)
                        if !engine.faceFound { Label("Face lost", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
                    } else {
                        Text("Trace the words with your finger as you read").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button("I'm done") { finish() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("done-reading")
                }
                .padding(.horizontal, 20)
                .frame(height: 56)
            }
            .overlay {
                if showGaze || engine.mode == .touch, let g = engine.gaze {
                    Circle().fill(Theme.accent.opacity(0.35)).frame(width: 26, height: 26)
                        .position(x: g.x - area.minX, y: g.y - area.minY)
                        .allowsHitTesting(false)
                }
            }
            .onAppear { relayout(geo.size) }
            .onChange(of: geo.size) { _, s in
                // rotation: the layout and (for TrueDepth) the calibration are orientation specific
                engine.updateOrientation()
                if engine.needsRecalibration { onNeedsRecalibration(); return }
                relayout(s)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    @ViewBuilder
    private func passageView(_ l: GazeTraceKit.Layout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(l.words, id: \.i) { w in
                Text(w.text)
                    .font(.system(size: l.fontSize))
                    .fixedSize()
                    .position(x: w.x + w.w / 2, y: w.y + w.h / 2)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { v in engine.touch(v.location) }
            .onEnded { _ in engine.touch(nil) }, including: engine.mode == .touch ? .all : .none)
    }

    private func relayout(_ size: CGSize) {
        guard size != sizeKey else { return }
        sizeKey = size
        let w = min(size.width - 32, 720)
        let h = size.height - 36 - 8 - 56 - 24
        layout = Self.fit(passage.text, width: w, height: h)
        started = false
    }

    /// Largest font (24 → 14 pt) and line spacing that fit the passage on one screen.
    static func fit(_ text: String, width: Double, height: Double) -> GazeTraceKit.Layout {
        var best: GazeTraceKit.Layout?
        for fs in stride(from: 24.0, through: 14.0, by: -1) {
            for lh in [2.2, 2.0, 1.8] {
                let font = UIFont.systemFont(ofSize: fs)
                let l = TextLayout.layout(text: text, width: width, fontSize: fs, lineHeightFactor: lh, inset: 6) { s in
                    Double((s as NSString).size(withAttributes: [.font: font]).width)
                }
                best = l
                if l.height <= height { return l }
            }
        }
        return best!
    }

    private func begin(_ o: CGPoint) {
        origin = o
        guard !started else { return }
        started = true
        engine.beginRecording(passageOrigin: o)
    }

    private func finish() {
        guard let layout else { return }
        let rec = engine.endRecording()
        onDone(layout, rec)
    }
}

struct QuestionsView: View {
    let passage: Passage
    var onSubmit: (Comprehension) -> Void
    @State private var answers: [Int: Int] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Quick check").font(.title.bold()).padding(.top, 40)
                Text("Two questions about what you just read.").foregroundStyle(Theme.muted)
                ForEach(Array(passage.questions.enumerated()), id: \.offset) { qi, q in
                    Card(title: q.q) {
                        ForEach(Array(q.options.enumerated()), id: \.offset) { oi, o in
                            Button { answers[qi] = oi } label: {
                                HStack {
                                    Image(systemName: answers[qi] == oi ? "largecircle.fill.circle" : "circle")
                                    Text(o)
                                    Spacer()
                                }
                            }
                            .foregroundStyle(.primary)
                            .padding(.vertical, 4)
                        }
                    }
                }
                Button {
                    let correct = passage.questions.enumerated().filter { answers[$0.offset] == $0.element.answer }.count
                    onSubmit(Comprehension(correct: correct, total: passage.questions.count))
                } label: { Text("See my results").frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.borderedProminent)
                    .disabled(answers.count < passage.questions.count)
            }
            .padding()
        }
    }
}
