import SwiftUI
import UIKit
import UniformTypeIdentifiers
import GazeTraceKit

struct OpenedSession: Hashable {
    let id = UUID()
    let session: Session
    static func == (a: OpenedSession, b: OpenedSession) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct HistoryView: View {
    @EnvironmentObject var model: AppModel
    @State private var importing = false
    @State private var opened: OpenedSession?
    @State private var error: String?

    var body: some View {
        List {
            if model.user != nil {
                Section("Your account (\(model.cloudRows.count)) — shared with the web app") {
                    if model.cloudRows.isEmpty { Text("No cloud sessions yet.").foregroundStyle(Theme.muted) }
                    ForEach(model.cloudRows) { r in
                        Button { Task { await openCloud(r.id) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.passage_title).font(.headline)
                                Text("\(ResultsView.date(r.created_at)) · \(Int(r.wpm)) wpm · \(Int(r.regression_rate))% regressions · \(SourceLabel.text(r.source))")
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    .onDelete { idx in
                        let ids = idx.map { model.cloudRows[$0].id }
                        Task {
                            for id in ids { try? await model.backend.delete(id) }
                            await model.refreshCloud()
                        }
                    }
                }
            }
            Section("On this iPhone (\(model.sessions.count))") {
                if model.sessions.isEmpty { Text("No sessions yet — take the test or open the Demo.").foregroundStyle(Theme.muted) }
                ForEach(model.sessions) { s in
                    NavigationLink(value: s.id) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.passage.title).font(.headline)
                            Text("\(ResultsView.date(s.createdAt)) · \(SourceLabel.text(s.source))\(s.cloudId != nil ? " · synced" : "")")
                                .font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
                .onDelete { idx in idx.map { model.sessions[$0] }.forEach(model.delete) }
            }
            if let error { Text(error).foregroundStyle(.red).font(.footnote) }
        }
        .navigationTitle("History")
        .navigationDestination(for: String.self) { id in
            if let s = model.sessions.first(where: { $0.id == id }) { ResultsView(session: s) }
        }
        .navigationDestination(item: $opened) { o in ResultsView(session: o.session) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { importing = true } label: { Label("Open JSON", systemImage: "square.and.arrow.down") }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do { opened = OpenedSession(session: try model.importFile(result.get())) } catch { self.error = "Couldn't open that file: \(error.localizedDescription)" }
        }
        .refreshable { await model.refreshUser() }
    }

    private func openCloud(_ id: Int) async {
        do { opened = OpenedSession(session: try await model.backend.get(id)) } catch { self.error = error.localizedDescription }
    }
}

struct AccountView: View {
    @EnvironmentObject var model: AppModel
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""
    @State private var creating = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Form {
            if let u = model.user {
                Section("Signed in") {
                    LabeledContent("Email", value: u.email)
                    Text("New sessions sync to your GazeTrace account and appear in History on gazetrace.amplify.app.").font(.footnote).foregroundStyle(Theme.muted)
                    Button("Sign out", role: .destructive) { Task { await model.backend.signOut(); model.user = nil; model.cloudRows = [] } }
                }
            } else {
                Section {
                    Picker("", selection: $creating) { Text("Sign in").tag(false); Text("Create account").tag(true) }.pickerStyle(.segmented)
                    if creating { TextField("Name (optional)", text: $name).textContentType(.name) }
                    TextField("Email", text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password (8+ characters)", text: $password).textContentType(creating ? .newPassword : .password)
                    Button(creating ? "Create account" : "Sign in") { Task { await submit() } }
                        .disabled(busy || email.isEmpty || password.count < 8)
                    if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                } header: { Text("Optional account") } footer: {
                    Text("Same account as the web app (Amplify Gen 3 backend). Without one, GazeTrace works fully offline in guest mode and keeps sessions on this iPhone.")
                }
            }
            Section("Privacy") {
                Text("Camera frames are processed in memory on this iPhone by ARKit and are never recorded, stored or uploaded. Only gaze coordinates, word boxes and metrics are saved — and they leave the phone only if you sign in or share a report.")
                    .font(.footnote)
            }
            Section("About") {
                LabeledContent("Tracking", value: FaceGazeTracker.isSupported ? "TrueDepth · \(Int(model.engine.frameRate)) fps" : "Touch simulation (no TrueDepth)")
                LabeledContent("Device", value: DeviceProfile.modelName)
                Link("Web app: gazetrace.amplify.app", destination: BackendClient.siteURL)
                Link("Source code (MIT)", destination: URL(string: "https://github.com/NikhithVasa/gazetrace")!)
            }
        }
        .navigationTitle("Account")
    }

    private func submit() async {
        busy = true; error = nil
        defer { busy = false }
        do {
            let u: BackendUser?
            if creating {
                u = try await model.backend.signUp(email: email, password: password, name: name)
            } else {
                u = try await model.backend.signIn(email: email, password: password)
            }
            model.user = u
            password = ""
            await model.refreshCloud()
        } catch { self.error = error.localizedDescription }
    }
}

struct DemoView: View {
    @State private var session: Session = DemoView.make(lookBack: true)
    @State private var lookBack = true

    static func make(lookBack: Bool) -> Session {
        let p = Passages.all[3]
        let font = UIFont.systemFont(ofSize: 17)   // real font metrics, like the reading screen
        let l = TextLayout.layout(text: p.text, width: 370, fontSize: 17, lineHeightFactor: 2.2, inset: 6) { w in
            Double((w as NSString).size(withAttributes: [.font: font]).width)
        }
        var o = SimOptions()
        o.noise = 10; o.seed = 21
        if lookBack { o.lookBack = (from: max(1, l.lines.count - 2), to: 1) }
        let r = ReadingSimulator.run(l, o)
        return Session(id: "demo", createdAt: Session.now(), passage: PassageRef(id: p.id, title: p.title, level: p.level),
                       layout: l, samples: r.samples, source: "demo", calibration: nil)
    }

    var body: some View {
        ResultsView(session: session)
            .id(lookBack)
            .safeAreaInset(edge: .top) {
                Toggle("Include a look-back (bottom → top → down)", isOn: $lookBack)
                    .font(.footnote).padding(.horizontal).padding(.vertical, 6).background(.thinMaterial)
                    .onChange(of: lookBack) { _, v in session = DemoView.make(lookBack: v) }
            }
            .navigationTitle("Demo")
    }
}
