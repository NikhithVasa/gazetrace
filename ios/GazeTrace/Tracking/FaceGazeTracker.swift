import Foundation
import UIKit
import GazeTraceKit
#if canImport(ARKit)
import ARKit
#endif

/// One TrueDepth frame, reduced to what the gaze pipeline needs.
struct TrackerFrame {
    var t: Double                 // ms (device uptime)
    var faceFound: Bool
    /// geometric (uncalibrated) gaze estimates in window points: both-eye mean, left, right, lookAtPoint ray
    var raw: CGPoint?
    var rawLeft: CGPoint?
    var rawRight: CGPoint?
    var rawLookAt: CGPoint?
    var distance: Double          // eye-to-screen distance, metres
    var blinkLeft: Double         // ARKit blend shapes 0…1
    var blinkRight: Double
    var headYaw: Double           // radians
    var headPitch: Double

    var eyesOpen: Bool { blinkLeft < 0.5 && blinkRight < 0.5 }
    static func empty(_ t: Double) -> TrackerFrame {
        TrackerFrame(t: t, faceFound: false, raw: nil, rawLeft: nil, rawRight: nil, rawLookAt: nil, distance: 0, blinkLeft: 0, blinkRight: 0, headYaw: 0, headPitch: 0)
    }
}

/// ARKit face tracking on the TrueDepth (Face ID) camera at the highest frame rate the device
/// offers (60 fps on current iPhones). For each frame, the left and right eye transforms and the
/// face's lookAtPoint give gaze rays; we move them into the camera's interface-oriented space
/// and intersect them with the screen plane (z = 0), then convert metres to points using the
/// screen's physical density and the camera's offset from the display.
/// All camera data stays on the device: frames are processed in memory and never stored.
final class FaceGazeTracker: NSObject {
    static var isSupported: Bool {
        #if canImport(ARKit) && !targetEnvironment(simulator)
        return ARFaceTrackingConfiguration.isSupported
        #else
        return false
        #endif
    }

    var onFrame: ((TrackerFrame) -> Void)?
    var orientation: UIInterfaceOrientation = .portrait
    var screen: DeviceScreen
    private(set) var frameRate: Double = 60

    #if canImport(ARKit) && !targetEnvironment(simulator)
    private let session = ARSession()
    #endif

    init(screen: DeviceScreen) {
        self.screen = screen
        super.init()
    }

    func start() {
        #if canImport(ARKit) && !targetEnvironment(simulator)
        guard ARFaceTrackingConfiguration.isSupported else { return }
        let config = ARFaceTrackingConfiguration()
        if let best = ARFaceTrackingConfiguration.supportedVideoFormats.max(by: { $0.framesPerSecond < $1.framesPerSecond }) {
            config.videoFormat = best
            frameRate = Double(best.framesPerSecond)
        }
        config.maximumNumberOfTrackedFaces = 1
        config.isLightEstimationEnabled = false
        session.delegate = self
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        #endif
    }

    func stop() {
        #if canImport(ARKit) && !targetEnvironment(simulator)
        session.pause()
        #endif
    }
}

#if canImport(ARKit) && !targetEnvironment(simulator)
extension FaceGazeTracker: ARSessionDelegate {
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let t = frame.timestamp * 1000
        guard let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked else {
            onFrame?(.empty(t)); return
        }
        let view = frame.camera.viewMatrix(for: orientation)  // world → interface-oriented camera space
        let faceM = face.transform
        let cam = DeviceProfile.cameraPoint(orientation, screen: screen)
        let ppm = screen.ptPerMeter

        func v3(_ v: simd_float4) -> Vec3 { Vec3(Double(v.x), Double(v.y), Double(v.z)) }
        func toPoint(_ p: (x: Double, y: Double)) -> CGPoint { CGPoint(x: Double(cam.x) + p.x * ppm, y: Double(cam.y) - p.y * ppm) }
        func hit(_ o: Vec3, _ d: Vec3) -> CGPoint? {
            if let p = ScreenGeometry.intersect(origin: o, direction: d) { return toPoint(p) }
            if let p = ScreenGeometry.intersect(origin: o, direction: d * -1) { return toPoint(p) } // axis convention guard
            return nil
        }
        func eyeRay(_ local: simd_float4x4) -> (Vec3, Vec3) {
            let world = faceM * local
            let pos = view * world.columns.3
            let fwd = view * simd_float4(world.columns.2.x, world.columns.2.y, world.columns.2.z, 0)
            return (v3(pos), v3(fwd).normalized)
        }
        let (lo, ld) = eyeRay(face.leftEyeTransform)
        let (ro, rd) = eyeRay(face.rightEyeTransform)
        let l = hit(lo, ld), r = hit(ro, rd)

        // cyclopean ray through the face's lookAtPoint (face space → camera space)
        let mid = (lo + ro) * 0.5
        let target = v3(view * (faceM * simd_float4(face.lookAtPoint, 1)))
        let la = hit(mid, (target - mid).normalized)

        var raw: CGPoint? = nil
        if let l, let r { raw = CGPoint(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2) } else { raw = l ?? r ?? la }

        // head pose relative to the camera
        let fc = view * faceM
        let fwd = v3(fc.columns.2)
        let yaw = atan2(fwd.x, fwd.z), pitch = atan2(-fwd.y, (fwd.x * fwd.x + fwd.z * fwd.z).squareRoot())

        let bl = Double(face.blendShapes[.eyeBlinkLeft]?.floatValue ?? 0)
        let br = Double(face.blendShapes[.eyeBlinkRight]?.floatValue ?? 0)
        onFrame?(TrackerFrame(t: t, faceFound: true, raw: raw, rawLeft: l, rawRight: r, rawLookAt: la,
                              distance: (abs(lo.z) + abs(ro.z)) / 2, blinkLeft: bl, blinkRight: br, headYaw: yaw, headPitch: pitch))
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        onFrame?(.empty(ProcessInfo.processInfo.systemUptime * 1000))
    }
}
#endif
