import Foundation

/// One gaze estimate in passage-local points. Field names match the web app's session schema.
public struct GazeSample: Codable, Equatable, Sendable {
    public var t: Double
    public var x: Double
    public var y: Double
    public var valid: Bool
    public init(t: Double, x: Double, y: Double, valid: Bool) {
        self.t = t; self.x = x; self.y = y; self.valid = valid
    }
}

public struct WordBox: Codable, Equatable, Sendable {
    public var i: Int
    public var text: String
    public var line: Int
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public init(i: Int, text: String, line: Int, x: Double, y: Double, w: Double, h: Double) {
        self.i = i; self.text = text; self.line = line; self.x = x; self.y = y; self.w = w; self.h = h
    }
}

public struct LineBox: Codable, Equatable, Sendable {
    public var i: Int
    public var cy: Double
    public var top: Double
    public var bottom: Double
    public var left: Double
    public var right: Double
    public var firstWord: Int
    public var lastWord: Int
}

public struct Layout: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var words: [WordBox]
    public var lines: [LineBox]
    public var fontSize: Double
    public init(width: Double, height: Double, words: [WordBox], lines: [LineBox], fontSize: Double) {
        self.width = width; self.height = height; self.words = words; self.lines = lines; self.fontSize = fontSize
    }
}

public struct Fixation: Equatable, Sendable {
    public var i: Int
    public var start: Double
    public var end: Double
    public var dur: Double
    public var x: Double
    public var y: Double
    /// drift-corrected y used for line assignment
    public var cy: Double
    public var line: Int
    /// index into words, -1 when off text
    public var word: Int
    public init(i: Int = 0, start: Double, end: Double, x: Double, y: Double) {
        self.i = i; self.start = start; self.end = end; self.dur = end - start
        self.x = x; self.y = y; self.cy = y; self.line = -1; self.word = -1
    }
}

public enum SaccadeKind: String, Codable, CaseIterable, Sendable {
    case progressive, refixation, regression
    case lineRegression = "line-regression"
    case returnSweep = "return-sweep"
    case lineSkip = "line-skip"
    case offText = "off-text"

    public var label: String {
        switch self {
        case .progressive: return "Forward saccade"
        case .refixation: return "Refixation"
        case .regression: return "Regression (within line)"
        case .lineRegression: return "Look-back to earlier line"
        case .returnSweep: return "Return sweep"
        case .lineSkip: return "Line skip"
        case .offText: return "Off text"
        }
    }
    public var isRegression: Bool { self == .regression || self == .lineRegression }
}

public struct Saccade: Equatable, Sendable {
    public var from: Int
    public var to: Int
    public var kind: SaccadeKind
    public var skipped: Int
    public var dx: Double
    public var dy: Double
}

public struct WordStat: Equatable, Sendable {
    public var word: Int
    public var dwell: Double = 0
    public var fixations: Int = 0
    public var firstPassDwell: Double = 0
    public var regressionsIn: Int = 0
    public var skipped: Bool = false
}

public struct LineStat: Equatable, Sendable {
    public var line: Int
    public var fixations: Int = 0
    public var regressions: Int = 0
    public var dwell: Double = 0
    public var visits: Int = 0
}

public struct Metrics: Equatable, Sendable {
    public var wordCount = 0
    public var readingTimeSec = 0.0
    public var wpm = 0.0
    public var fixationCount = 0
    public var fixationsPer100 = 0.0
    public var avgFixationMs = 0.0
    public var medianFixationMs = 0.0
    public var regressionCount = 0
    public var lineRegressionCount = 0
    public var regressionsPer100 = 0.0
    public var regressionRate = 0.0
    public var returnSweeps = 0
    public var skippedWords = 0
    public var skipRate = 0.0
    public var onTextRatio = 0.0
    public var avgSpan = 0.0
}

public struct Drift: Equatable, Sendable {
    public var offset: Double
    public var scale: Double
    public static let identity = Drift(offset: 0, scale: 1)
}

public struct Analysis: Sendable {
    public var fixations: [Fixation]
    public var saccades: [Saccade]
    public var words: [WordStat]
    public var lines: [LineStat]
    public var metrics: Metrics
    public var drift: Drift
    public var noisePx: Double
}
