import Foundation

public struct PassageRef: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var level: String
    public init(id: String, title: String, level: String) { self.id = id; self.title = title; self.level = level }
}

public struct CalibrationQuality: Codable, Equatable, Sendable {
    public var accuracyPx: Double
    public var accuracyDeg: Double
    public var precisionPx: Double
    public var distanceCm: Double
    public var points: Int
    public init(accuracyPx: Double, accuracyDeg: Double, precisionPx: Double, distanceCm: Double, points: Int) {
        self.accuracyPx = accuracyPx; self.accuracyDeg = accuracyDeg; self.precisionPx = precisionPx; self.distanceCm = distanceCm; self.points = points
    }
}

public struct Comprehension: Codable, Equatable, Sendable {
    public var correct: Int
    public var total: Int
    public init(correct: Int, total: Int) { self.correct = correct; self.total = total }
}

/// Per-eye gaze sample (passage-local points) — only the TrueDepth/ARKit path records these.
public struct EyeSample: Codable, Equatable, Sendable {
    public var t: Double
    public var lx: Double
    public var ly: Double
    public var rx: Double
    public var ry: Double
    public var valid: Bool
    /// eye-to-screen distance, metres
    public var d: Double
    public init(t: Double, lx: Double, ly: Double, rx: Double, ry: Double, valid: Bool, d: Double) {
        self.t = t; self.lx = lx; self.ly = ly; self.rx = rx; self.ry = ry; self.valid = valid; self.d = d
    }
}

public struct BlinkEvent: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    public init(start: Double, end: Double) { self.start = start; self.end = end }
}

/// iOS-only extras. The web app ignores unknown keys, so sessions stay web-compatible.
public struct IOSExtras: Codable, Equatable, Sendable {
    public var device: String
    public var frameRate: Double
    public var orientation: String
    public var eyeSamples: [EyeSample]
    public var blinks: [BlinkEvent]
    public init(device: String, frameRate: Double, orientation: String, eyeSamples: [EyeSample], blinks: [BlinkEvent]) {
        self.device = device; self.frameRate = frameRate; self.orientation = orientation; self.eyeSamples = eyeSamples; self.blinks = blinks
    }
}

/// A reading session in exactly the web app's JSON schema (src/lib/session.ts), so a file exported
/// here opens in the web /results view and a synced row shows up in the web History.
public struct Session: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var createdAt: String
    public var passage: PassageRef
    public var layout: Layout
    public var samples: [GazeSample]
    /// "truedepth" (iPhone ARKit), "touch" (simulation), "demo"
    public var source: String
    public var calibration: CalibrationQuality?
    public var comprehension: Comprehension?
    public var cloudId: Int?
    public var ios: IOSExtras?

    public init(id: String, createdAt: String, passage: PassageRef, layout: Layout, samples: [GazeSample], source: String,
                calibration: CalibrationQuality?, comprehension: Comprehension? = nil, cloudId: Int? = nil, ios: IOSExtras? = nil) {
        self.id = id; self.createdAt = createdAt; self.passage = passage; self.layout = layout; self.samples = samples
        self.source = source; self.calibration = calibration; self.comprehension = comprehension; self.cloudId = cloudId; self.ios = ios
    }

    public static func newID() -> String { "i" + String(Int(Date().timeIntervalSince1970 * 1000), radix: 36) }
    public static func now() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    /// Round coordinates to one decimal to keep payloads small (matches the web's compact()).
    public func compacted() -> Session {
        func r(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        var s = self
        s.samples = samples.map { GazeSample(t: $0.t.rounded(), x: $0.valid ? r($0.x) : 0, y: $0.valid ? r($0.y) : 0, valid: $0.valid) }
        s.layout.words = layout.words.map { WordBox(i: $0.i, text: $0.text, line: $0.line, x: r($0.x), y: r($0.y), w: r($0.w), h: r($0.h)) }
        if var e = ios {
            e.eyeSamples = e.eyeSamples.map { EyeSample(t: $0.t.rounded(), lx: r($0.lx), ly: r($0.ly), rx: r($0.rx), ry: r($0.ry), valid: $0.valid, d: ($0.d * 1000).rounded() / 1000) }
            s.ios = e
        }
        return s
    }

    public func jsonData(pretty: Bool = false) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return try enc.encode(self)
    }

    public static func decode(_ data: Data) throws -> Session {
        // accept both a bare session and the web's raw-data export ({ session, metrics, ... })
        struct Wrapper: Decodable { var session: Session }
        if let w = try? JSONDecoder().decode(Wrapper.self, from: data) { return w.session }
        return try JSONDecoder().decode(Session.self, from: data)
    }
}
