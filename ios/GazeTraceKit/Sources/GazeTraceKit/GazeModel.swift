import Foundation

/// One Euro filter (Casiez, Roussel & Vogel, CHI 2012).
public struct OneEuro: Sendable {
    public var minCutoff: Double
    public var beta: Double
    public var dCutoff: Double
    private var x: Double?
    private var dx: Double = 0
    private var tPrev: Double?
    public init(minCutoff: Double = 1.0, beta: Double = 0.01, dCutoff: Double = 1.0) {
        self.minCutoff = minCutoff; self.beta = beta; self.dCutoff = dCutoff
    }
    static func alpha(_ cutoff: Double, _ dt: Double) -> Double {
        let tau: Double = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
    /// - Parameter tMs: timestamp in milliseconds
    public mutating func filter(_ v: Double, _ tMs: Double) -> Double {
        let dt = tPrev.map { max(1e-3, (tMs - $0) / 1000) } ?? (1.0 / 60)
        tPrev = tMs
        guard let prev = x else { x = v; return v }
        let dv = (v - prev) / dt
        dx = Self.alpha(dCutoff, dt) * dv + (1 - Self.alpha(dCutoff, dt)) * dx
        let cutoff = minCutoff + beta * abs(dx)
        let a = Self.alpha(cutoff, dt)
        let out = a * v + (1 - a) * prev
        x = out
        return out
    }
    public mutating func reset() { x = nil; dx = 0; tPrev = nil }
}

public enum Ridge {
    /// Solve (XᵀX + λI)w = Xᵀy; column 0 (bias) is not penalised.
    public static func fit(_ X: [[Double]], _ y: [Double], lambda: Double) -> [Double] {
        let d = X[0].count
        var A = Array(repeating: Array(repeating: 0.0, count: d + 1), count: d)
        for r in X.indices {
            let row = X[r]
            for i in 0..<d {
                A[i][d] += row[i] * y[r]
                for j in 0..<d { A[i][j] += row[i] * row[j] }
            }
        }
        for i in 1..<d { A[i][i] += lambda }
        for c in 0..<d {
            var p = c
            for r in (c + 1)..<max(c + 1, d) where abs(A[r][c]) > abs(A[p][c]) { p = r }
            A.swapAt(c, p)
            let piv = A[c][c] == 0 ? 1e-12 : A[c][c]
            for r in 0..<d where r != c {
                let f = A[r][c] / piv
                if f == 0 { continue }
                for k in c...d { A[r][k] -= f * A[c][k] }
            }
        }
        var out = [Double](repeating: 0, count: d)
        for i in 0..<d {
            let piv: Double = A[i][i] == 0 ? 1e-12 : A[i][i]
            out[i] = A[i][d] / piv
        }
        return out
    }
}

public struct CalibPoint: Codable, Sendable {
    public var x: Double
    public var y: Double
    public var feats: [[Double]]
    public init(x: Double, y: Double, feats: [[Double]]) { self.x = x; self.y = y; self.feats = feats }
}

/// Personal calibration: standardised features -> ridge regression for x and y. Because both
/// outputs see every feature (including cross terms), it also absorbs any rotation, mirroring
/// or offset between the ARKit geometric estimate and the real screen.
public struct GazeModel: Codable, Sendable {
    public var mean: [Double]
    public var std: [Double]
    public var wx: [Double]
    public var wy: [Double]
    public var n: Int

    public static func fit(_ points: [CalibPoint], lambda: Double = 0.5) -> GazeModel? {
        var rows: [[Double]] = [], xs: [Double] = [], ys: [Double] = []
        for p in points { for f in robust(p.feats) { rows.append(f); xs.append(p.x); ys.append(p.y) } }
        guard rows.count >= 20, let d = rows.first?.count else { return nil }
        let n = Double(rows.count)
        let mean = (0..<d).map { j in rows.reduce(0) { $0 + $1[j] } / n }
        let std = (0..<d).map { j -> Double in
            let v = (rows.reduce(0) { $0 + ($1[j] - mean[j]) * ($1[j] - mean[j]) } / n).squareRoot()
            return v > 1e-12 ? v : 1
        }
        let X = rows.map { r in [1.0] + r.enumerated().map { ($1 - mean[$0]) / std[$0] } }
        return GazeModel(mean: mean, std: std, wx: Ridge.fit(X, xs, lambda: lambda), wy: Ridge.fit(X, ys, lambda: lambda), n: rows.count)
    }

    public func predict(_ f: [Double]) -> (x: Double, y: Double) {
        let v = [1.0] + f.enumerated().map { ($1 - mean[$0]) / std[$0] }
        var x = 0.0, y = 0.0
        for k in v.indices { x += wx[k] * v[k]; y += wy[k] * v[k] }
        return (x, y)
    }

    static func robust(_ feats: [[Double]]) -> [[Double]] {
        guard feats.count >= 5 else { return feats }
        func med(_ a: [Double]) -> Double { let s = a.sorted(); return s[s.count / 2] }
        let m0 = med(feats.map { $0[0] }), m1 = med(feats.map { $0[1] })
        let d0 = max(med(feats.map { abs($0[0] - m0) }), 1e-9), d1 = max(med(feats.map { abs($0[1] - m1) }), 1e-9)
        return feats.filter { abs($0[0] - m0) < 3 * 1.4826 * d0 && abs($0[1] - m1) < 3 * 1.4826 * d1 }
    }

    /// Feature vector from the raw geometric screen estimate (pt) and eye-to-screen distance (m).
    public static func features(u: Double, v: Double, distance: Double) -> [Double] {
        let su = u / 100, sv = v / 100
        return [su, sv, su * su, sv * sv, su * sv, distance, su * distance, sv * distance]
    }
}
