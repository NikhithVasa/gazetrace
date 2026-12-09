import SwiftUI
import GazeTraceKit

/// App-wide state: local sessions, the optional cloud account, and the shared gaze engine.
@MainActor
final class AppModel: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var user: BackendUser?
    @Published var cloudRows: [CloudRow] = []
    @Published var lastSyncMessage: String?

    let store = SessionStore()
    let backend = BackendClient()
    let engine = GazeEngine()

    init() { sessions = store.list() }

    func refreshUser() async {
        user = try? await backend.currentUser()
        if user != nil { await refreshCloud() }
    }

    func refreshCloud() async {
        guard user != nil else { cloudRows = []; return }
        cloudRows = (try? await backend.list()) ?? []
    }

    /// Save locally (always) and to the Amplify backend when signed in.
    func save(_ s: Session) async -> Session {
        var s = s
        store.save(s)
        if user != nil {
            do {
                let id = try await backend.insert(s)
                s.cloudId = id
                store.save(s)
                lastSyncMessage = "Synced to your account — it also shows up in History on gazetrace.amplify.app."
                await refreshCloud()
            } catch {
                lastSyncMessage = "Saved on this iPhone. Cloud sync failed: \(error.localizedDescription)"
            }
        } else {
            lastSyncMessage = "Saved on this iPhone (guest mode). Sign in under Account to sync with the web app."
        }
        sessions = store.list()
        return s
    }

    func delete(_ s: Session) {
        store.delete(id: s.id)
        sessions = store.list()
    }

    func importFile(_ url: URL) throws -> Session {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        let s = try Session.decode(Data(contentsOf: url))
        store.save(s)
        sessions = store.list()
        return s
    }
}
