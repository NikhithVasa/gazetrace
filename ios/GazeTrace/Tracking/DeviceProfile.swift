import UIKit
import GazeTraceKit

/// Physical screen geometry for the current iPhone, used to turn metres on the camera plane into
/// screen points. Pixel density comes from the native resolution; the camera sits centred
/// ~4 mm above the active display area on every Face ID iPhone (Dynamic Island / notch).
enum DeviceProfile {
    static func ppi(nativeHeight h: CGFloat, idiom: UIUserInterfaceIdiom) -> Double {
        if idiom == .pad { return 264 }
        switch Int(h) {
        case 1792: return 326          // iPhone XR / 11
        case 2340: return 476          // 12 mini / 13 mini
        case 2436, 2688: return 458    // X, XS, 11 Pro, XS Max, 11 Pro Max
        case 2778: return 458          // 12/13 Pro Max
        default: return 460            // 12–16 and Pro/Pro Max, 16e, Air, 17 family
        }
    }

    @MainActor
    static func screen() -> DeviceScreen {
        let s = UIScreen.main
        let native = s.nativeBounds  // always portrait pixels
        let portraitW = Double(min(s.bounds.width, s.bounds.height))
        let portraitH = Double(max(s.bounds.width, s.bounds.height))
        return DeviceScreen(widthPt: portraitW, heightPt: portraitH,
                            ppi: ppi(nativeHeight: native.height, idiom: UIDevice.current.userInterfaceIdiom),
                            scale: Double(s.nativeScale))
    }

    /// Camera position in window points for the current interface orientation.
    static func cameraPoint(_ o: UIInterfaceOrientation, screen: DeviceScreen) -> CGPoint {
        let w = screen.widthPt, h = screen.heightPt, c = -screen.cameraYPt // c > 0: distance above the display
        switch o {
        case .portraitUpsideDown: return CGPoint(x: w / 2, y: h + c)
        case .landscapeLeft: return CGPoint(x: h + c, y: w / 2)   // camera on the right
        case .landscapeRight: return CGPoint(x: -c, y: w / 2)     // camera on the left
        default: return CGPoint(x: w / 2, y: -c)
        }
    }

    @MainActor
    static var modelName: String {
        var info = utsname()
        uname(&info)
        let id = withUnsafeBytes(of: &info.machine) { buf in String(decoding: buf.prefix(while: { $0 != 0 }), as: UTF8.self) }
        return id.isEmpty ? UIDevice.current.model : id
    }

    static func orientationName(_ o: UIInterfaceOrientation) -> String {
        switch o {
        case .landscapeLeft, .landscapeRight: return "landscape"
        case .portraitUpsideDown: return "portrait-upside-down"
        default: return "portrait"
        }
    }
}
