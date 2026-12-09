import SwiftUI
import GazeTraceKit

struct RootView: View {
    @EnvironmentObject var model: AppModel
    /// `-tab demo|history|account` launch argument (used by CI screenshots)
    @State private var tab: String = UserDefaults.standard.string(forKey: "tab") ?? "test"

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { TestHomeView() }
                .tabItem { Label("Test", systemImage: "eye") }.tag("test")
            NavigationStack { DemoView() }
                .tabItem { Label("Demo", systemImage: "play.rectangle") }.tag("demo")
            NavigationStack { HistoryView() }
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag("history")
            NavigationStack { AccountView() }
                .tabItem { Label("Account", systemImage: "person.crop.circle") }.tag("account")
        }
    }
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Start screen: device capability, passage choice, how it works.
struct TestHomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var passage = Passages.all[3]
    @State private var flow: TestFlowRequest?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Reading eye-tracking test").font(.largeTitle.bold())
                Text("Uses the iPhone's Face ID (TrueDepth) camera to follow your eyes word by word while you read, then shows where your eyes went — forward steps, look-backs and return sweeps.")
                    .foregroundStyle(Theme.muted)

                if FaceGazeTracker.isSupported {
                    Label("TrueDepth camera ready · \(Int(model.engine.frameRate)) fps face tracking", systemImage: "faceid")
                        .foregroundStyle(Theme.accent)
                } else {
                    Card(title: "This device has no TrueDepth camera") {
                        Text("Eye tracking needs an iPhone with Face ID (iPhone X or later, not SE). You can still try the full flow in **touch simulation** — trace the words with your finger — or open the Demo tab.")
                            .font(.callout).foregroundStyle(Theme.muted)
                    }
                }

                Card(title: "Passage") {
                    Picker("Passage", selection: $passage) {
                        ForEach(Passages.all) { p in Text("\(p.title) · \(p.level)").tag(p) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Card(title: "How it works") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Hold the phone like a book, 25–45 cm from your face", systemImage: "ruler")
                        Label("Follow 13 dots to calibrate, then 5 to check accuracy", systemImage: "scope")
                        Label("Read the passage silently, then answer 2 questions", systemImage: "text.alignleft")
                        Label("Camera frames never leave this iPhone", systemImage: "lock.shield")
                    }.font(.callout)
                }

                Button {
                    flow = TestFlowRequest(passage: passage, mode: FaceGazeTracker.isSupported ? .trueDepth : .touch)
                } label: {
                    Text(FaceGazeTracker.isSupported ? "Start eye-tracking test" : "Start touch simulation")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("start-test")

                if FaceGazeTracker.isSupported {
                    Button("Use touch simulation instead") { flow = TestFlowRequest(passage: passage, mode: .touch) }
                        .font(.footnote)
                }
                Text("Educational screening aid — not a medical device or diagnosis.").font(.footnote).foregroundStyle(Theme.muted)
            }
            .padding()
        }
        .background(Theme.bg)
        .navigationTitle("GazeTrace")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $flow) { req in
            TestFlowView(request: req).environmentObject(model)
        }
    }
}

struct TestFlowRequest: Identifiable {
    let id = UUID()
    var passage: Passage
    var mode: GazeEngine.Mode
}
