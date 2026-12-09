import Foundation

/// Minimal 3-vector so the geometry is testable without simd/ARKit.
public struct Vec3: Equatable, Sendable {
    public var x: Double, y: Double, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public var normalized: Vec3 { let l = length; return l > 0 ? self * (1 / l) : self }
}

/// Physical description of an iPhone screen relative to its front (TrueDepth) camera.
public struct DeviceScreen: Equatable, Sendable {
    /// screen size in points (portrait)
    public var widthPt: Double
    public var heightPt: Double
    /// physical points per metre
    public var ptPerMeter: Double
    /// camera position measured from the screen's top-left corner, in points (portrait).
    /// The camera sits just above the top edge, centred, so y is slightly negative.
    public var cameraXPt: Double
    public var cameraYPt: Double

    public init(widthPt: Double, heightPt: Double, ppi: Double, scale: Double, cameraYmm: Double = -4) {
        self.widthPt = widthPt; self.heightPt = heightPt
        self.ptPerMeter = ppi / scale / 0.0254
        self.cameraXPt = widthPt / 2
        self.cameraYPt = cameraYmm / 1000 * ptPerMeter
    }
}

public enum ScreenGeometry {
    /// Intersect a gaze ray, given in camera space (metres; x right, y up, z toward the user,
    /// screen in the z = 0 plane), with the screen. Returns nil when the ray points away.
    public static func intersect(origin o: Vec3, direction d: Vec3) -> (x: Double, y: Double)? {
        guard abs(d.z) > 1e-6 else { return nil }
        let t = -o.z / d.z
        guard t > 0 else { return nil }
        let p = o + d * t
        return (p.x, p.y)
    }

    /// Convert a camera-plane point (metres, y up) to portrait screen points (y down).
    public static func toScreen(_ p: (x: Double, y: Double), _ s: DeviceScreen) -> (x: Double, y: Double) {
        (s.cameraXPt + p.x * s.ptPerMeter, s.cameraYPt - p.y * s.ptPerMeter)
    }

    /// Visual angle of an on-screen error at a viewing distance.
    public static func degrees(points: Double, distanceM: Double, ptPerMeter: Double) -> Double {
        atan2(points / ptPerMeter, max(0.1, distanceM)) * 180 / Double.pi
    }
}
