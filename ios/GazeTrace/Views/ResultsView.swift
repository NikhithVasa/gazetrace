import SwiftUI
import GazeTraceKit

struct MetricRow: Identifiable {
    var id: String { name }
    var name: String
    var value: String
    var reference: String
    var band: Band?
}

/// The report: animated scanpath replay, heat map, metrics against reference ranges, a plain
/// language summary, TrueDepth binocular/blink metrics, and PDF / PNG / JSON export.
struct ResultsView: View {
    @EnvironmentObject var model: AppModel
    let session: Session

    @State private var mode: ScanpathCanvas.Mode = .scanpath
    @State private var t: Double = .infinity
    @State private var playing = false
    @State private var exports: [URL] = []

    // computed once: the body re-renders ~30×/s during replay
    private let analysis: Analysis
    private let binocular: BinocularMetrics?

    init(session: Session) {
        self.session = session
        analysis = Analyzer.analyze(session.samples, session.layout)
        if let e = session.ios {
            binocular = Binocular.metrics(eye: e.eyeSamples, blinks: e.blinks, durationMs: session.samples.last?.t ?? 0)
        } else {
            binocular = nil
        }
    }

    var body: some View {
        let a = analysis
        let b = binocular
        let total = a.fixations.last?.end ?? 1
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.passage.title).font(.title.bold())
                    Text("\(SourceLabel.text(session.source)) · \(Self.date(session.createdAt)) · \(a.metrics.wordCount) words · \(String(format: "%.1f", a.metrics.readingTimeSec)) s")
                        .font(.footnote).foregroundStyle(Theme.muted)
                    if let msg = model.lastSyncMessage, session.source != "demo" { Text(msg).font(.footnote).foregroundStyle(Theme.accent) }
                }

                Card {
                    Picker("View", selection: $mode) { ForEach(ScanpathCanvas.Mode.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                    ScanpathCanvas(layout: session.layout, analysis: a, upTo: t, mode: mode)
                        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityIdentifier("scanpath")
                    HStack {
                        Button {
                            if t >= total || !t.isFinite { t = 0 }
                            playing.toggle()
                        } label: { Image(systemName: playing ? "pause.fill" : "play.fill") }
                        .accessibilityLabel(playing ? "Pause replay" : "Replay scanpath")
                        Slider(value: Binding(get: { t.isFinite ? min(t, total) : total }, set: { t = $0; playing = false }), in: 0...max(1, total))
                        Text(String(format: "%.1fs", (t.isFinite ? min(t, total) : total) / 1000)).font(.caption.monospacedDigit()).frame(width: 44)
                    }
                    LegendView()
                }

                Card(title: "Summary") {
                    ForEach(Array(PlainSummary.make(a, binocular: b).enumerated()), id: \.offset) { _, line in
                        Text("• " + line).font(.callout)
                    }
                }

                Card(title: "Metrics vs adult reference") {
                    ForEach(Self.rows(a, b, session)) { r in
                        HStack(alignment: .firstTextBaseline) {
                            Text(r.name).font(.callout)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(r.value).font(.callout.monospacedDigit().bold()).foregroundStyle(r.band.map(Theme.band) ?? .primary)
                                if !r.reference.isEmpty { Text(r.reference).font(.caption2).foregroundStyle(Theme.muted) }
                            }
                        }
                        Divider().opacity(0.3)
                    }
                }

                if let b {
                    Card(title: "TrueDepth extras (iPhone only)") {
                        LabeledContent("Blinks", value: "\(b.blinkCount) · \(String(format: "%.1f", b.blinksPerMin))/min")
                        LabeledContent("Mean blink", value: String(format: "%.0f ms", b.meanBlinkMs))
                        LabeledContent("Binocular disparity", value: String(format: "%.0f pt (sd %.0f)", b.meanDisparityPt, b.disparitySDPt))
                        LabeledContent("Left / right eye noise", value: String(format: "%.0f / %.0f pt", b.leftNoisePt, b.rightNoisePt))
                        LabeledContent("Viewing distance", value: String(format: "%.0f cm", b.meanDistanceCm))
                        if let e = session.ios { LabeledContent("Tracking", value: "\(Int(e.frameRate)) fps · \(e.orientation)") }
                        Text("Per-eye points come from each eye's own gaze ray through your personal calibration; disparity is a rough research signal, not a vergence measurement.")
                            .font(.caption2).foregroundStyle(Theme.muted)
                    }
                }

                Card(title: "Export & share") {
                    if exports.isEmpty {
                        ProgressView().task { exports = Exporter.files(session: session, analysis: a, binocular: b) }
                    } else {
                        ShareLink(items: exports) { Label("Share PDF, PNG and JSON", systemImage: "square.and.arrow.up") }
                        HStack {
                            ForEach(exports, id: \.self) { u in ShareLink(item: u) { Text(u.pathExtension.uppercased()).font(.caption.bold()) }.buttonStyle(.bordered) }
                        }
                        Text("The JSON uses the web app's session format: open it on gazetrace.amplify.app → History → Open a session file.")
                            .font(.caption2).foregroundStyle(Theme.muted)
                    }
                }

                Text("Educational screening aid, not a medical device or diagnosis. Phone-based eye tracking is less precise than clinical infrared trackers; talk to an optometrist or reading specialist about any concern.")
                    .font(.caption2).foregroundStyle(Theme.muted)
            }
            .padding()
        }
        .background(Theme.bg)
        .navigationTitle("Report")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: playing) {
            guard playing else { return }
            while playing && t < total {
                try? await Task.sleep(for: .milliseconds(33))
                t += 33
            }
            playing = false
        }
    }

    static func date(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let d = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
        return d.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? iso
    }

    static func rows(_ a: Analysis, _ b: BinocularMetrics?, _ s: Session) -> [MetricRow] {
        let m = a.metrics
        func rng(_ r: (Double, Double), _ u: String = "") -> String { "typical \(Int(r.0))–\(Int(r.1))\(u)" }
        var rows = [
            MetricRow(name: "Reading speed", value: "\(Int(m.wpm.rounded())) wpm", reference: rng(Reference.wpm), band: Reference.band(m.wpm, Reference.wpm)),
            MetricRow(name: "Fixations per 100 words", value: "\(Int(m.fixationsPer100.rounded()))", reference: rng(Reference.fixationsPer100), band: Reference.band(m.fixationsPer100, Reference.fixationsPer100)),
            MetricRow(name: "Average fixation", value: "\(Int(m.avgFixationMs.rounded())) ms", reference: rng(Reference.avgFixationMs, " ms"), band: Reference.band(m.avgFixationMs, Reference.avgFixationMs)),
            MetricRow(name: "Regression rate", value: "\(Int(m.regressionRate.rounded()))%", reference: rng(Reference.regressionRate, "%"), band: Reference.band(m.regressionRate, Reference.regressionRate)),
            MetricRow(name: "Look-backs to earlier lines", value: "\(m.lineRegressionCount)", reference: "", band: nil),
            MetricRow(name: "Return sweeps", value: "\(m.returnSweeps) / \(max(0, a.lines.count - 1))", reference: "one per line change", band: nil),
            MetricRow(name: "Skipped words", value: "\(Int((m.skipRate * 100).rounded()))%", reference: "often 25–35% (short words)", band: nil),
            MetricRow(name: "Gaze on text", value: "\(Int((m.onTextRatio * 100).rounded()))%", reference: "", band: nil),
        ]
        if let b { rows.append(MetricRow(name: "Blink rate", value: String(format: "%.1f /min", b.blinksPerMin), reference: rng(Reference.blinksPerMin, "/min"), band: Reference.band(b.blinksPerMin, Reference.blinksPerMin))) }
        if let c = s.comprehension { rows.append(MetricRow(name: "Comprehension", value: "\(c.correct)/\(c.total)", reference: "", band: nil)) }
        if let q = s.calibration { rows.append(MetricRow(name: "Calibration accuracy", value: String(format: "%.1f°", q.accuracyDeg), reference: "≤ 2.5° is good for phones", band: nil)) }
        return rows
    }
}
