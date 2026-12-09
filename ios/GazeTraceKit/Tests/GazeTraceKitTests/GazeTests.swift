import XCTest
@testable import GazeTraceKit

/// Mirrors src/gaze/gaze.test.ts plus iOS-only geometry, blink and session checks.
final class GazeTests: XCTestCase {
    func testMulberry32MatchesJavaScript() {
        // first outputs of mulberry32(1) in JS
        var r = Mulberry32(seed: 1)
        XCTAssertEqual(r.next(), 0.6270739405881613, accuracy: 1e-12)
        XCTAssertEqual(r.next(), 0.002735721180215478, accuracy: 1e-12)
    }

    func testRidgeRecoversLinearMap() {
        var X: [[Double]] = [], y: [Double] = []
        for i in 0..<50 { let a = Double(i) / 10, b = Double(i % 7) / 3; X.append([1, a, b]); y.append(3 + 2 * a - 5 * b) }
        let w = Ridge.fit(X, y, lambda: 1e-9)
        XCTAssertEqual(w[0], 3, accuracy: 1e-4); XCTAssertEqual(w[1], 2, accuracy: 1e-4); XCTAssertEqual(w[2], -5, accuracy: 1e-4)
    }

    func testThirteenPointCalibrationCorrectsGeometricEstimate() {
        // raw ARKit estimate = affine-distorted + mildly nonlinear version of the truth, plus noise
        var rnd = Mulberry32(seed: 1)
        let W = 393.0, H = 852.0
        func raw(_ sx: Double, _ sy: Double) -> [Double] {
            let u = 0.8 * sx + 0.1 * sy + 30 + 0.0004 * sx * sx + (rnd.next() - 0.5) * 6
            let v = 1.2 * sy - 40 + 0.0002 * sy * sy + (rnd.next() - 0.5) * 6
            return GazeModel.features(u: u, v: v, distance: 0.32 + (rnd.next() - 0.5) * 0.01)
        }
        let grid: [(Double, Double)] = [(0.1, 0.1), (0.5, 0.1), (0.9, 0.1), (0.1, 0.5), (0.5, 0.5), (0.9, 0.5), (0.1, 0.9), (0.5, 0.9), (0.9, 0.9),
                                        (0.3, 0.3), (0.7, 0.3), (0.3, 0.7), (0.7, 0.7)]
        let pts = grid.map { g in CalibPoint(x: g.0 * W, y: g.1 * H, feats: (0..<25).map { _ in raw(g.0 * W, g.1 * H) }) }
        let m = GazeModel.fit(pts)!
        var err = 0.0
        for g in [(0.2, 0.2), (0.6, 0.4), (0.4, 0.8), (0.8, 0.6)] {
            let p = m.predict(raw(g.0 * W, g.1 * H))
            err += hypot(p.x - g.0 * W, p.y - g.1 * H)
        }
        XCTAssertLessThan(err / 4, 15)
    }

    func testCalibrationRejectsTooFewSamples() {
        XCTAssertNil(GazeModel.fit([CalibPoint(x: 0, y: 0, feats: [[1, 2, 3, 4, 5, 6, 7, 8]])]))
    }

    func testOneEuroSmoothsJitterButFollowsMotion() {
        var f = OneEuro(minCutoff: 1.0, beta: 0.01)
        var rnd = Mulberry32(seed: 4)
        var raw: [Double] = [], out: [Double] = []
        for k in 0..<120 {
            let v = 100 + (rnd.next() - 0.5) * 20
            raw.append(v); out.append(f.filter(v, Double(k) * 16.7))
        }
        func sd(_ a: [Double]) -> Double { let m = a.reduce(0, +) / Double(a.count); return (a.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(a.count)).squareRoot() }
        XCTAssertLessThan(sd(Array(out.dropFirst(20))), sd(Array(raw.dropFirst(20))) * 0.5)
        // a 300 pt jump is followed within ~10 frames
        var last = 0.0
        for k in 120..<135 { last = f.filter(400, Double(k) * 16.7) }
        XCTAssertGreaterThan(last, 360)
    }

    func testRayPlaneIntersection() {
        // eye 30 cm in front of the camera, looking 10° down-left
        let o = Vec3(0, 0, 0.30)
        let a = 10 * Double.pi / 180
        let d = Vec3(-sin(a), -sin(a), -cos(a)).normalized
        let p = ScreenGeometry.intersect(origin: o, direction: d)!
        XCTAssertEqual(p.x, -0.30 * sin(a) / cos(a), accuracy: 1e-3)
        XCTAssertNil(ScreenGeometry.intersect(origin: o, direction: Vec3(0, 0, 1)))
        let s = DeviceScreen(widthPt: 393, heightPt: 852, ppi: 460, scale: 3)
        let pt = ScreenGeometry.toScreen((0, 0), s)
        XCTAssertEqual(pt.x, 196.5, accuracy: 1e-9)
        XCTAssertLessThan(pt.y, 0) // camera sits above the display
        let down = ScreenGeometry.toScreen((0, -0.05), s)
        XCTAssertGreaterThan(down.y, 200)
    }

    func testDegrees() {
        let s = DeviceScreen(widthPt: 393, heightPt: 852, ppi: 460, scale: 3)
        // 1 cm at 57.3 cm ≈ 1°
        XCTAssertEqual(ScreenGeometry.degrees(points: 0.01 * s.ptPerMeter, distanceM: 0.573, ptPerMeter: s.ptPerMeter), 1.0, accuracy: 0.01)
    }

    func testBlinkDetectionAndBinocularMetrics() {
        var times: [Double] = [], closed: [Bool] = []
        for k in 0..<3600 { // 60 s at 60 Hz, a 150 ms blink every 5 s, plus one 1 s eye closure (not a blink)
            let t = Double(k) * 1000 / 60
            times.append(t)
            let phase = t.truncatingRemainder(dividingBy: 5000)
            closed.append(phase > 1000 && phase < 1150 || (t > 30200 && t < 31200))
        }
        let b = Binocular.blinks(times: times, closed: closed)
        XCTAssertEqual(b.count, 11)
        let eye = times.enumerated().map { EyeSample(t: $1, lx: 100, ly: 200, rx: 106, ry: 208, valid: !closed[$0], d: 0.3) }
        let m = Binocular.metrics(eye: eye, blinks: b, durationMs: 60000)
        XCTAssertEqual(m.blinksPerMin, 11, accuracy: 0.01)
        XCTAssertEqual(m.meanDisparityPt, 10, accuracy: 1e-9)
        XCTAssertEqual(m.horizontalDisparityPt, -6, accuracy: 1e-9)
        XCTAssertEqual(m.meanDistanceCm, 30, accuracy: 1e-9)
        XCTAssertEqual(m.meanBlinkMs, 150, accuracy: 20)
    }

    func testSessionJSONMatchesWebSchemaAndRoundTrips() throws {
        let L = TextLayout.synthetic(Passages.all[0].text)
        let r = ReadingSimulator.run(L)
        let s = Session(id: "i1", createdAt: "2026-12-09T10:00:00.000Z", passage: PassageRef(id: "g2-garden", title: "The Garden Box", level: "Grade 2"),
                        layout: L, samples: r.samples, source: "truedepth",
                        calibration: CalibrationQuality(accuracyPx: 20, accuracyDeg: 1.1, precisionPx: 5, distanceCm: 32, points: 13),
                        comprehension: Comprehension(correct: 2, total: 2),
                        ios: IOSExtras(device: "iPhone", frameRate: 60, orientation: "portrait", eyeSamples: [], blinks: [BlinkEvent(start: 1, end: 120)]))
        let data = try s.compacted().jsonData()
        let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        for key in ["id", "createdAt", "passage", "layout", "samples", "source", "calibration", "comprehension"] { XCTAssertNotNil(obj[key], key) }
        let layout = obj["layout"] as! [String: Any]
        let w0 = (layout["words"] as! [[String: Any]])[0]
        XCTAssertEqual(Set(w0.keys), ["i", "text", "line", "x", "y", "w", "h"])
        let back = try Session.decode(data)
        XCTAssertEqual(back.samples.count, s.samples.count)
        XCTAssertEqual(back.source, "truedepth")
        // a web export wrapper also decodes
        let wrapped = try JSONSerialization.data(withJSONObject: ["session": obj, "metrics": [:]])
        XCTAssertEqual(try Session.decode(wrapped).id, "i1")
    }

    func testDecodesWebSessionWithoutIOSFields() throws {
        let json = #"{"id":"abc","createdAt":"2026-12-09T00:00:00Z","passage":{"id":"g2-garden","title":"T","level":"Grade 2"},"layout":{"width":800,"height":200,"fontSize":26,"words":[{"i":0,"text":"Hi","line":0,"x":10,"y":10,"w":30,"h":30}],"lines":[{"i":0,"cy":25,"top":10,"bottom":40,"left":10,"right":40,"firstWord":0,"lastWord":0}]},"samples":[{"t":0,"x":1,"y":2,"valid":true}],"source":"webcam","calibration":null}"#
        let s = try Session.decode(Data(json.utf8))
        XCTAssertEqual(s.source, "webcam"); XCTAssertNil(s.ios); XCTAssertNil(s.calibration)
    }
}

/// Writes ios/fixtures/ios-session.json (when GT_WRITE_FIXTURE is set) so the web test suite can
/// prove that an iPhone export opens in the web analysis unchanged.
final class FixtureTests: XCTestCase {
    func testWriteCrossPlatformFixture() throws {
        guard let path = ProcessInfo.processInfo.environment["GT_WRITE_FIXTURE"] else { throw XCTSkip("set GT_WRITE_FIXTURE to regenerate") }
        let p = Passages.all[1]
        let L = TextLayout.synthetic(p.text, width: 360, fontSize: 20, left: 16)
        var o = SimOptions(); o.noise = 8; o.seed = 42
        let r = ReadingSimulator.run(L, o)
        let eye = r.samples.map { EyeSample(t: $0.t, lx: $0.x - 3, ly: $0.y - 4, rx: $0.x + 3, ry: $0.y + 4, valid: $0.valid, d: 0.31) }
        let s = Session(id: "ios-fixture", createdAt: "2026-12-09T10:00:00.000Z", passage: PassageRef(id: p.id, title: p.title, level: p.level),
                        layout: L, samples: r.samples, source: "truedepth",
                        calibration: CalibrationQuality(accuracyPx: 18, accuracyDeg: 1.2, precisionPx: 6, distanceCm: 31, points: 13),
                        comprehension: Comprehension(correct: 2, total: 2),
                        ios: IOSExtras(device: "iPhone (fixture)", frameRate: 60, orientation: "portrait", eyeSamples: Array(eye.prefix(120)), blinks: [BlinkEvent(start: 900, end: 1040)]))
        let c = s.compacted(); let a = Analyzer.analyze(c.samples, c.layout)
        let expected: [String: Any] = ["fixations": a.fixations.count, "returnSweeps": a.metrics.returnSweeps, "regressionCount": a.metrics.regressionCount,
                                       "wpm": a.metrics.wpm, "lineAccuracyTruth": r.truth.count]
        let obj: [String: Any] = ["session": try JSONSerialization.jsonObject(with: s.compacted().jsonData()), "swiftMetrics": expected]
        try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]).write(to: URL(fileURLWithPath: path))
    }
}
