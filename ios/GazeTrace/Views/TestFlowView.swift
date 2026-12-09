import SwiftUI
import GazeTraceKit

/// Full-screen test: distance guide → 13-point calibration → 5-point validation → reading →
/// comprehension questions → report. Touch-simulation mode skips the camera steps.
struct TestFlowView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let request: TestFlowRequest

    enum Step: Equatable { case distance, calibrate, validate, read, questions, results }
    @State private var step: Step = .distance
    @State private var calibPoints: [CalibPoint] = []
    @State private var recorded: (samples: [GazeSample], eye: [EyeSample], blinks: [BlinkEvent], durationMs: Double)?
    @State private var layout: GazeTraceKit.Layout?
    @State private var session: Session?

    var engine: GazeEngine { model.engine }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.bg.ignoresSafeArea()
            switch step {
            case .distance:
                DistanceGuideView(engine: engine) { step = .calibrate }
            case .calibrate:
                CalibrationView(engine: engine) { points in
                    calibPoints = points
                    step = .validate
                }
            case .validate:
                ValidationView(engine: engine, calibPoints: calibPoints,
                               onRecalibrate: { step = .calibrate },
                               onContinue: { step = .read })
            case .read:
                ReadingView(engine: engine, passage: request.passage,
                            onNeedsRecalibration: { step = .calibrate }) { l, rec in
                    layout = l
                    recorded = rec
                    step = .questions
                }
            case .questions:
                QuestionsView(passage: request.passage) { comp in Task { await finish(comp) } }
            case .results:
                if let session {
                    NavigationStack {
                        ResultsView(session: session)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                    }
                }
            }
            if step != .results {
                Button { engine.stop(); dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                }
                .padding(.leading, 16).padding(.top, 8)
                .accessibilityLabel("Cancel test")
            }
        }
        .statusBarHidden(step != .results)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            engine.mode = request.mode
            UIApplication.shared.isIdleTimerDisabled = true
            if request.mode == .touch { step = .read } else { engine.start() }
        }
        .onDisappear {
            engine.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func finish(_ comp: Comprehension) async {
        guard let layout, let rec = recorded else { return }
        engine.stop()
        let p = request.passage
        let isDepth = request.mode == .trueDepth
        let s = Session(id: Session.newID(), createdAt: Session.now(), passage: PassageRef(id: p.id, title: p.title, level: p.level),
                        layout: layout, samples: rec.samples, source: isDepth ? "truedepth" : "touch",
                        calibration: isDepth ? engine.quality : nil, comprehension: comp,
                        ios: isDepth ? IOSExtras(device: DeviceProfile.modelName, frameRate: engine.frameRate,
                                                 orientation: DeviceProfile.orientationName(engine.orientation),
                                                 eyeSamples: rec.eye, blinks: rec.blinks) : nil)
        session = await model.save(s)
        step = .results
    }
}

// MARK: - Distance guide

struct DistanceGuideView: View {
    @ObservedObject var engine: GazeEngine
    var onContinue: () -> Void
    @State private var waited = false

    static let ideal = 25.0...45.0

    var advice: (String, Color) {
        if !engine.faceFound { return ("Looking for your face…", .orange) }
        if engine.distanceCm < Self.ideal.lowerBound { return ("Move the phone farther away", .orange) }
        if engine.distanceCm > Self.ideal.upperBound { return ("Move the phone closer", .orange) }
        return ("Good distance — hold it there", Theme.accent)
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Distance check").font(.title.bold())
            Text("Hold the phone like a book, at eye level, in good light. Keep your head still during the test.")
                .multilineTextAlignment(.center).foregroundStyle(Theme.muted).padding(.horizontal)
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 18)
                Circle()
                    .trim(from: 0, to: min(1, engine.distanceCm / 70))
                    .stroke(advice.1, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack {
                    Text(engine.faceFound ? "\(Int(engine.distanceCm.rounded())) cm" : "—").font(.system(size: 44, weight: .bold, design: .rounded))
                    Text("ideal 25–45 cm").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 210, height: 210)
            .animation(.easeOut(duration: 0.2), value: engine.distanceCm)
            Label(advice.0, systemImage: engine.faceFound ? "face.smiling" : "faceid").foregroundStyle(advice.1).font(.headline)
            if engine.faceFound && !engine.eyesOpen { Text("Eyes closed?").foregroundStyle(.orange) }
            Text("\(Int(engine.fps.rounded())) fps").font(.caption2).foregroundStyle(Theme.muted)
            Spacer()
            Button {
                onContinue()
            } label: { Text("Start calibration").frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(.borderedProminent)
                .disabled(!(engine.faceFound && Self.ideal.contains(engine.distanceCm)) && !waited)
                .padding(.horizontal)
            if !waited { Text("").task { try? await Task.sleep(for: .seconds(8)); waited = true } }
            else { Text("You can continue anyway — accuracy may suffer.").font(.footnote).foregroundStyle(Theme.muted) }
        }
        .padding(.bottom)
    }
}

// MARK: - Calibration

private final class Collector { var feats: [[Double]] = []; var preds: [CGPoint] = []; var dists: [Double] = [] }

enum CalibrationGrid {
    /// 13 points: centre, 8 around the edge, 4 inner — the same pattern as the web test.
    static let calibration: [(Double, Double)] = [(0.5, 0.5), (0.1, 0.1), (0.5, 0.1), (0.9, 0.1), (0.9, 0.5), (0.9, 0.9), (0.5, 0.9), (0.1, 0.9), (0.1, 0.5),
                                                  (0.3, 0.3), (0.7, 0.3), (0.7, 0.7), (0.3, 0.7)]
    static let validation: [(Double, Double)] = [(0.25, 0.2), (0.75, 0.2), (0.5, 0.5), (0.25, 0.8), (0.75, 0.8)]

    static func point(_ f: (Double, Double), in rect: CGRect) -> CGPoint {
        let mx: CGFloat = 28, my: CGFloat = 56
        let x: CGFloat = rect.minX + mx + CGFloat(f.0) * (rect.width - 2 * mx)
        let y: CGFloat = rect.minY + my + CGFloat(f.1) * (rect.height - 2 * my)
        return CGPoint(x: x, y: y)
    }
}

struct TargetDot: View {
    var progress: Double  // 1 → 0 while collecting
    var body: some View {
        ZStack {
            Circle().fill(Theme.accent.opacity(0.25)).frame(width: 18 + 34 * progress, height: 18 + 34 * progress)
            Circle().fill(Theme.accent).frame(width: 14, height: 14)
            Circle().fill(Color.black).frame(width: 4, height: 4)
        }
    }
}

struct CalibrationView: View {
    @ObservedObject var engine: GazeEngine
    var onDone: ([CalibPoint]) -> Void
    @State private var index = -1
    @State private var shrink = false
    @State private var done: [CGPoint] = []
    @State private var message = "Look at each dot until it shrinks. Keep your head still."

    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .global)
            ZStack {
                Color.black
                ForEach(Array(done.enumerated()), id: \.offset) { _, p in
                    Circle().fill(Theme.accent.opacity(0.25)).frame(width: 8, height: 8).position(x: p.x - rect.minX, y: p.y - rect.minY)
                }
                if index >= 0 && index < CalibrationGrid.calibration.count {
                    let p = CalibrationGrid.point(CalibrationGrid.calibration[index], in: rect)
                    TargetDot(progress: shrink ? 0 : 1).position(x: p.x - rect.minX, y: p.y - rect.minY)
                }
                VStack {
                    Spacer()
                    Text(message).font(.callout).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding()
                    if !engine.faceFound { Label("Face not visible", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
                .allowsHitTesting(false)
            }
            .task { await run(rect) }
        }
        .ignoresSafeArea()
    }

    private func run(_ rect: CGRect) async {
        engine.updateOrientation()
        try? await Task.sleep(for: .seconds(1.2))
        var points: [CalibPoint] = []
        for (k, f) in CalibrationGrid.calibration.enumerated() {
            let p = CalibrationGrid.point(f, in: rect)
            shrink = false
            index = k
            withAnimation(.easeInOut(duration: 1.6)) { shrink = true }
            let c = Collector()
            try? await Task.sleep(for: .seconds(0.6))     // saccade + settle
            engine.frameHandler = { frame, _ in
                if frame.faceFound && frame.eyesOpen, let v = GazeEngine.features(frame) { c.feats.append(v) }
            }
            try? await Task.sleep(for: .seconds(1.0))
            engine.frameHandler = nil
            if Task.isCancelled { return }
            points.append(CalibPoint(x: Double(p.x), y: Double(p.y), feats: c.feats))
            done.append(p)
        }
        index = -1
        message = "Fitting your personal gaze model…"
        onDone(points)
    }
}

// MARK: - Validation

struct ValidationView: View {
    @ObservedObject var engine: GazeEngine
    var calibPoints: [CalibPoint]
    var onRecalibrate: () -> Void
    var onContinue: () -> Void

    @State private var index = -1
    @State private var shrink = false
    @State private var result: CalibrationQuality?
    @State private var perPoint: [(target: CGPoint, mean: CGPoint)] = []
    @State private var failed = false

    var body: some View {
        GeometryReader { geo in
            let rect = geo.frame(in: .global)
            ZStack {
                Color.black
                if index >= 0 && index < CalibrationGrid.validation.count {
                    let p = CalibrationGrid.point(CalibrationGrid.validation[index], in: rect)
                    TargetDot(progress: shrink ? 0 : 1).position(x: p.x - rect.minX, y: p.y - rect.minY)
                }
                ForEach(Array(perPoint.enumerated()), id: \.offset) { _, pp in
                    Path { path in
                        path.move(to: CGPoint(x: pp.target.x - rect.minX, y: pp.target.y - rect.minY))
                        path.addLine(to: CGPoint(x: pp.mean.x - rect.minX, y: pp.mean.y - rect.minY))
                    }.stroke(Color.orange, lineWidth: 2)
                    Circle().stroke(Theme.accent, lineWidth: 2).frame(width: 14, height: 14).position(x: pp.target.x - rect.minX, y: pp.target.y - rect.minY)
                    Circle().fill(Color.orange).frame(width: 8, height: 8).position(x: pp.mean.x - rect.minX, y: pp.mean.y - rect.minY)
                }
                if failed {
                    resultCard(title: "Calibration didn't get enough data", body: "Make sure your whole face is visible, the room is well lit, and you look at each dot.", ok: false)
                } else if let q = result {
                    resultCard(title: String(format: "Accuracy %.1f° · %.0f pt", q.accuracyDeg, q.accuracyPx),
                               body: String(format: "Precision %.0f pt · %ld calibration points · %.0f cm away. %@", q.precisionPx, q.points, q.distanceCm,
                                            q.accuracyDeg <= 2.5 ? "Good enough for line-level and most word-level analysis." : "Lower than ideal — recalibrating usually helps."),
                               ok: true)
                } else if index < 0 {
                    Text("Now 5 checking dots…").foregroundStyle(Theme.muted)
                }
            }
            .task { await run(rect) }
        }
        .ignoresSafeArea()
    }

    private func resultCard(title: String, body: String, ok: Bool) -> some View {
        VStack(spacing: 12) {
            Text(title).font(.title3.bold())
            Text(body).font(.callout).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            HStack {
                Button("Recalibrate", action: onRecalibrate).buttonStyle(.bordered)
                if ok { Button("Start reading", action: onContinue).buttonStyle(.borderedProminent) }
            }
        }
        .padding(20)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .padding(24)
    }

    private func run(_ rect: CGRect) async {
        guard let m = GazeModel.fit(calibPoints) else { failed = true; return }
        engine.setModel(m, quality: nil)
        try? await Task.sleep(for: .seconds(0.8))
        var validationPoints: [CalibPoint] = []
        var results: [(target: CGPoint, mean: CGPoint)] = []
        var spread: [Double] = []
        var distances: [Double] = []
        for (k, f) in CalibrationGrid.validation.enumerated() {
            let p = CalibrationGrid.point(f, in: rect)
            shrink = false
            index = k
            withAnimation(.easeInOut(duration: 1.4)) { shrink = true }
            let c = Collector()
            try? await Task.sleep(for: .seconds(0.6))
            engine.frameHandler = { frame, pred in
                guard frame.faceFound && frame.eyesOpen else { return }
                if let pred { c.preds.append(pred) }
                if let v = GazeEngine.features(frame) { c.feats.append(v) }
                c.dists.append(frame.distance)
            }
            try? await Task.sleep(for: .seconds(0.8))
            engine.frameHandler = nil
            if Task.isCancelled { return }
            distances += c.dists
            validationPoints.append(CalibPoint(x: Double(p.x), y: Double(p.y), feats: c.feats))
            guard !c.preds.isEmpty else { continue }
            let mx = c.preds.map(\.x).reduce(0, +) / CGFloat(c.preds.count)
            let my = c.preds.map(\.y).reduce(0, +) / CGFloat(c.preds.count)
            results.append((p, CGPoint(x: mx, y: my)))
            let sd = (c.preds.map { Double(($0.x - mx) * ($0.x - mx) + ($0.y - my) * ($0.y - my)) }.reduce(0, +) / Double(c.preds.count)).squareRoot()
            spread.append(sd)
        }
        index = -1
        guard !results.isEmpty else { failed = true; return }
        let acc = results.map { Double(hypot($0.target.x - $0.mean.x, $0.target.y - $0.mean.y)) }.reduce(0, +) / Double(results.count)
        let dist = distances.isEmpty ? 0.35 : distances.reduce(0, +) / Double(distances.count)
        let deg = ScreenGeometry.degrees(points: acc, distanceM: dist, ptPerMeter: engine.tracker.screen.ptPerMeter)
        let q = CalibrationQuality(accuracyPx: acc, accuracyDeg: deg, precisionPx: spread.reduce(0, +) / Double(max(1, spread.count)),
                                   distanceCm: dist * 100, points: calibPoints.count)
        // Regression correction: the error above is measured on held-out points; for reading we
        // refit with all 18 points so the model also learns the validation residuals.
        let refined = GazeModel.fit(calibPoints + validationPoints) ?? m
        engine.setModel(refined, quality: q)
        perPoint = results
        result = q
    }
}
