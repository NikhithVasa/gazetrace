import SwiftUI
import UIKit
import GazeTraceKit

/// Turns TrueDepth frames (or a finger, in touch-simulation mode) into a calibrated, smoothed
/// on-screen gaze point and records reading samples in passage coordinates.
@MainActor
final class GazeEngine: ObservableObject {
    enum Mode: String { case trueDepth, touch }

    @Published var mode: Mode = FaceGazeTracker.isSupported ? .trueDepth : .touch
    @Published private(set) var gaze: CGPoint?
    @Published private(set) var faceFound = false
    @Published private(set) var distanceCm: Double = 0
    @Published private(set) var eyesOpen = true
    @Published private(set) var fps: Double = 0
    @Published private(set) var running = false
    @Published var model: GazeModel?
    @Published var quality: CalibrationQuality?
    @Published private(set) var calibratedOrientation: UIInterfaceOrientation?
    @Published private(set) var orientation: UIInterfaceOrientation = .portrait

    /// Latest raw frame and its calibrated (unsmoothed) prediction, for calibration/validation.
    private(set) var lastFrame: TrackerFrame?
    var frameHandler: ((TrackerFrame, CGPoint?) -> Void)?

    let tracker: FaceGazeTracker
    private var fx = OneEuro(minCutoff: 1.0, beta: 0.01)
    private var fy = OneEuro(minCutoff: 1.0, beta: 0.01)
    private var fpsCount = 0
    private var fpsStart: Double = 0

    // recording state
    private var recording = false
    private var origin: CGPoint = .zero
    private var t0: Double = 0
    private var samples: [GazeSample] = []
    private var eyeSamples: [EyeSample] = []
    private var times: [Double] = []
    private var closed: [Bool] = []

    var needsRecalibration: Bool { mode == .trueDepth && (model == nil || calibratedOrientation != orientation) }
    var frameRate: Double { tracker.frameRate }

    init() {
        tracker = FaceGazeTracker(screen: DeviceProfile.screen())
        tracker.onFrame = { [weak self] f in
            // ARSession delivers on the main queue
            MainActor.assumeIsolated { self?.handle(f) }
        }
    }

    func start() {
        updateOrientation()
        guard mode == .trueDepth, !running else { return }
        tracker.start()
        running = true
    }

    func stop() {
        tracker.stop()
        running = false
    }

    func updateOrientation() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let o = scene?.effectiveGeometry.interfaceOrientation ?? .portrait
        orientation = o
        tracker.orientation = o
    }

    // MARK: features & model

    /// Regression features from one frame: the geometric screen estimate (both eyes), the
    /// lookAtPoint ray hit, eye-to-screen distance and head pose. Ridge regression on these
    /// absorbs per-person offsets (kappa angle), axis conventions and residual non-linearity.
    static func features(_ f: TrackerFrame, eye: CGPoint? = nil) -> [Double]? {
        guard let p = eye ?? f.raw else { return nil }
        let la = f.rawLookAt ?? p
        var v = GazeModel.features(u: Double(p.x), v: Double(p.y), distance: f.distance)
        v += [Double(la.x) / 100, Double(la.y) / 100, f.headYaw, f.headPitch]
        return v
    }

    func predict(_ f: TrackerFrame, eye: CGPoint? = nil) -> CGPoint? {
        guard let m = model, let feats = Self.features(f, eye: eye) else { return nil }
        let p = m.predict(feats)
        return CGPoint(x: p.x, y: p.y)
    }

    func setModel(_ m: GazeModel?, quality q: CalibrationQuality?) {
        model = m
        quality = q
        calibratedOrientation = m == nil ? nil : orientation
        fx.reset(); fy.reset()
    }

    // MARK: frames

    private func handle(_ f: TrackerFrame) {
        lastFrame = f
        faceFound = f.faceFound
        if f.faceFound { distanceCm = f.distance * 100 }
        eyesOpen = f.eyesOpen
        fpsCount += 1
        if f.t - fpsStart > 1000 { fps = Double(fpsCount) * 1000 / (f.t - fpsStart); fpsCount = 0; fpsStart = f.t }

        let pred = f.faceFound && f.eyesOpen ? predict(f) : nil
        if let p = pred {
            gaze = CGPoint(x: fx.filter(Double(p.x), f.t), y: fy.filter(Double(p.y), f.t))
        }
        frameHandler?(f, pred)
        guard recording else { return }
        let t = f.t - t0
        let valid = pred != nil
        let g = gaze ?? .zero
        samples.append(GazeSample(t: t, x: valid ? Double(g.x - origin.x) : .nan, y: valid ? Double(g.y - origin.y) : .nan, valid: valid))
        times.append(t)
        closed.append(f.faceFound && f.blinkLeft > 0.5 && f.blinkRight > 0.5)
        if f.faceFound, let lp = f.rawLeft.flatMap({ predict(f, eye: $0) }), let rp = f.rawRight.flatMap({ predict(f, eye: $0) }) {
            eyeSamples.append(EyeSample(t: t, lx: Double(lp.x - origin.x), ly: Double(lp.y - origin.y), rx: Double(rp.x - origin.x), ry: Double(rp.y - origin.y),
                                        valid: valid, d: f.distance))
        }
    }

    /// Touch-simulation mode: the finger stands in for the eyes (simulator, devices without TrueDepth).
    func touch(_ p: CGPoint?) {
        guard mode == .touch else { return }
        let t = ProcessInfo.processInfo.systemUptime * 1000
        gaze = p
        guard recording else { return }
        let tt = t - t0
        if let p {
            samples.append(GazeSample(t: tt, x: Double(p.x - origin.x), y: Double(p.y - origin.y), valid: true))
        } else {
            samples.append(GazeSample(t: tt, x: .nan, y: .nan, valid: false))
        }
    }

    // MARK: recording

    func beginRecording(passageOrigin: CGPoint) {
        origin = passageOrigin
        t0 = lastFrame?.t ?? ProcessInfo.processInfo.systemUptime * 1000
        if mode == .touch { t0 = ProcessInfo.processInfo.systemUptime * 1000 }
        samples = []; eyeSamples = []; times = []; closed = []
        recording = true
    }

    /// Touch mode records only on movement; pad to a steady 60 Hz so durations are right.
    private func resampledTouch() -> [GazeSample] {
        guard mode == .touch, let last = samples.last else { return samples }
        var out: [GazeSample] = []
        var k = 0
        var t = 0.0
        var cur = GazeSample(t: 0, x: .nan, y: .nan, valid: false)
        while t <= last.t {
            while k < samples.count && samples[k].t <= t { cur = samples[k]; k += 1 }
            out.append(GazeSample(t: t, x: cur.x, y: cur.y, valid: cur.valid))
            t += 1000 / 60
        }
        return out
    }

    func endRecording() -> (samples: [GazeSample], eye: [EyeSample], blinks: [BlinkEvent], durationMs: Double) {
        recording = false
        let s = resampledTouch()
        let blinks = Binocular.blinks(times: times, closed: closed)
        return (s, eyeSamples, blinks, s.last?.t ?? 0)
    }
}
