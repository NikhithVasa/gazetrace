import Foundation
import GazeTraceKit

/// Sessions live as JSON files (the web schema) in the app's Documents folder, which is also
/// visible in the Files app. Nothing leaves the phone unless the user signs in or shares.
final class SessionStore {
    private let dir: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("Sessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func url(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }

    func save(_ s: Session) {
        guard let data = try? s.compacted().jsonData() else { return }
        try? data.write(to: url(s.id), options: .atomic)
    }

    func list() -> [Session] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? Session.decode(Data(contentsOf: $0)) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func delete(id: String) { try? FileManager.default.removeItem(at: url(id)) }
}
