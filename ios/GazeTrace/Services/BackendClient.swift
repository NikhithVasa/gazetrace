import Foundation
import GazeTraceKit

struct BackendUser: Codable, Equatable {
    var id: String
    var email: String
    var name: String?
}

struct CloudRow: Codable, Identifiable, Equatable {
    var id: Int
    var passage_title: String
    var wpm: Double
    var regression_rate: Double
    var fixations_per_100: Double
    var created_at: String
    var source: String
}

enum BackendError: LocalizedError {
    case notConfigured
    case http(Int, String)
    case signedOut

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Couldn't reach gazetrace.amplify.app to load the backend settings. Check your connection."
        case .http(let code, let msg): return "Server error \(code): \(msg)"
        case .signedOut: return "Please sign in again."
        }
    }
}

/// Talks to the same Amplify Gen 3 backend as the web app, over plain HTTPS:
/// Better Auth email sign-in under `/auth`, PostgREST Data API under `/rest`, with row-level
/// security limiting every row to its owner. The app ships with only the public site URL; the
/// backend URL and publishable key are read from `<site>/backend-config.json`, which the web
/// build publishes (both are already public in the web bundle). No secrets live in this repo.
actor BackendClient {
    static let siteURL = URL(string: "https://gazetrace.amplify.app")!

    private struct Config: Codable { var url: String; var publishableKey: String }
    private var config: Config?
    private var jwt: (token: String, expires: Date)?
    private let http: URLSession

    init() {
        let c = URLSessionConfiguration.default
        c.httpCookieStorage = .shared          // Better Auth session cookie (persists across launches)
        c.httpCookieAcceptPolicy = .always
        c.timeoutIntervalForRequest = 20
        http = URLSession(configuration: c)
        if let d = UserDefaults.standard.data(forKey: "gt.backendConfig") { config = try? JSONDecoder().decode(Config.self, from: d) }
    }

    private func loadConfig() async throws -> Config {
        if let config { return config }
        let (d, r) = try await http.data(from: Self.siteURL.appendingPathComponent("backend-config.json"))
        guard (r as? HTTPURLResponse)?.statusCode == 200, let c = try? JSONDecoder().decode(Config.self, from: d) else { throw BackendError.notConfigured }
        UserDefaults.standard.set(d, forKey: "gt.backendConfig")
        config = c
        return c
    }

    private func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
                         auth: Bool = false, extraHeaders: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        let c = try await loadConfig()
        var comps = URLComponents(string: c.url + path)!
        if !query.isEmpty { comps.queryItems = query }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        req.setValue(c.publishableKey, forHTTPHeaderField: "apikey")
        // the auth server only accepts trusted origins; the app acts on behalf of the site
        req.setValue(Self.siteURL.absoluteString, forHTTPHeaderField: "Origin")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body { req.httpBody = body; req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if auth { req.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization") }
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        let (d, r) = try await http.data(for: req)
        let hr = r as! HTTPURLResponse
        if hr.statusCode == 401 && auth { jwt = nil }
        guard (200..<300).contains(hr.statusCode) else {
            let msg = (try? JSONSerialization.jsonObject(with: d) as? [String: Any]).flatMap { $0["message"] as? String } ?? String(decoding: d.prefix(200), as: UTF8.self)
            throw BackendError.http(hr.statusCode, msg)
        }
        return (d, hr)
    }

    /// Short-lived JWT for the Data API, minted from the session cookie (cached < 15 min).
    private func token() async throws -> String {
        if let jwt, jwt.expires > Date() { return jwt.token }
        let (d, _) = try await request("/auth/token")
        guard let t = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["token"] as? String else { throw BackendError.signedOut }
        jwt = (t, Date().addingTimeInterval(10 * 60))
        return t
    }

    private func json(_ o: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: o) }

    func signUp(email: String, password: String, name: String) async throws -> BackendUser? {
        _ = try await request("/auth/sign-up/email", method: "POST", body: json(["email": email, "password": password, "name": name.isEmpty ? String(email.split(separator: "@").first ?? "") : name]))
        jwt = nil
        return try await currentUser()
    }

    func signIn(email: String, password: String) async throws -> BackendUser? {
        _ = try await request("/auth/sign-in/email", method: "POST", body: json(["email": email, "password": password]))
        jwt = nil
        return try await currentUser()
    }

    func signOut() async {
        _ = try? await request("/auth/sign-out", method: "POST", body: json([:]))
        jwt = nil
        for c in HTTPCookieStorage.shared.cookies ?? [] where c.name.contains("amplifygen3") { HTTPCookieStorage.shared.deleteCookie(c) }
    }

    func currentUser() async throws -> BackendUser? {
        let (d, _) = try await request("/auth/get-session")
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any], let u = o["user"] as? [String: Any],
              let id = u["id"] as? String else { return nil }
        return BackendUser(id: id, email: u["email"] as? String ?? "", name: u["name"] as? String)
    }

    /// Insert one row in `reading_sessions` exactly like the web app (metric columns + payload).
    func insert(_ s: Session) async throws -> Int {
        let a = Analyzer.analyze(s.samples, s.layout)
        let m = a.metrics
        func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        var payload = s.compacted()
        payload.cloudId = nil
        let payloadObj = try JSONSerialization.jsonObject(with: payload.jsonData())
        var row: [String: Any] = [
            "passage_id": s.passage.id, "passage_title": s.passage.title, "word_count": m.wordCount,
            "wpm": r1(m.wpm), "fixations_per_100": r1(m.fixationsPer100), "regression_rate": r1(m.regressionRate),
            "avg_fixation_ms": r1(m.avgFixationMs), "source": s.source, "payload": payloadObj,
        ]
        if let c = s.calibration { row["accuracy_deg"] = (c.accuracyDeg * 100).rounded() / 100 } else { row["accuracy_deg"] = NSNull() }
        let (d, _) = try await request("/rest/reading_sessions", method: "POST", query: [URLQueryItem(name: "select", value: "id")],
                                       body: json(row), auth: true, extraHeaders: ["Prefer": "return=representation"])
        let rows = try JSONSerialization.jsonObject(with: d) as? [[String: Any]]
        return rows?.first?["id"] as? Int ?? 0
    }

    func list() async throws -> [CloudRow] {
        let (d, _) = try await request("/rest/reading_sessions", query: [
            URLQueryItem(name: "select", value: "id,passage_title,wpm,regression_rate,fixations_per_100,created_at,source"),
            URLQueryItem(name: "order", value: "created_at.desc"), URLQueryItem(name: "limit", value: "50"),
        ], auth: true)
        return try JSONDecoder().decode([CloudRow].self, from: d)
    }

    func get(_ id: Int) async throws -> Session {
        struct Row: Decodable { var id: Int; var payload: Session }
        let (d, _) = try await request("/rest/reading_sessions", query: [
            URLQueryItem(name: "select", value: "id,payload"), URLQueryItem(name: "id", value: "eq.\(id)"),
        ], auth: true)
        guard let row = try JSONDecoder().decode([Row].self, from: d).first else { throw BackendError.http(404, "Session not found") }
        var s = row.payload
        s.cloudId = row.id
        return s
    }

    func delete(_ id: Int) async throws {
        _ = try await request("/rest/reading_sessions", method: "DELETE", query: [URLQueryItem(name: "id", value: "eq.\(id)")], auth: true)
    }
}
