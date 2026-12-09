import SwiftUI
import GazeTraceKit

@main
struct GazeTraceApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { await model.refreshUser() }
        }
    }
}

enum Theme {
    static let accent = Color(red: 0.18, green: 0.83, blue: 0.75)
    static let bg = Color(red: 0.04, green: 0.07, blue: 0.11)
    static let card = Color(red: 0.08, green: 0.12, blue: 0.18)
    static let muted = Color(white: 0.62)

    static func color(_ k: SaccadeKind?) -> Color {
        switch k {
        case .none, .progressive?: return Color(hex: 0x2dd4bf)
        case .refixation?: return Color(hex: 0x5eead4)
        case .regression?: return Color(hex: 0xf43f5e)
        case .lineRegression?: return Color(hex: 0xf59e0b)
        case .returnSweep?: return Color(hex: 0x94a3b8)
        case .lineSkip?: return Color(hex: 0xa78bfa)
        case .offText?: return Color(hex: 0x475569)
        }
    }

    static func band(_ b: Band) -> Color {
        switch b { case .typical: return Color(hex: 0x22c55e); case .low: return Color(hex: 0x38bdf8); case .high: return Color(hex: 0xf59e0b) }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

enum SourceLabel {
    static func text(_ s: String) -> String {
        switch s {
        case "truedepth": return "iPhone TrueDepth (Face ID camera)"
        case "touch": return "Touch simulation"
        case "demo": return "Demo (simulated reader)"
        case "mouse": return "Mouse simulation (web)"
        case "webcam": return "Webcam (web)"
        default: return s
        }
    }
}
