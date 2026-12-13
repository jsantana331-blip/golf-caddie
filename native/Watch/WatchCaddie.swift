import AVFoundation
import SwiftUI
import WatchConnectivity

@MainActor
final class WatchTurn: NSObject, ObservableObject, WCSessionDelegate {
    @Published var reply = ""
    @Published var waiting = false
    @Published var reachable = false
    private let speaker = AVSpeechSynthesizer()
    private var requestID: UUID?
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func send(_ question: String) {
        cancel()
        guard WCSession.isSupported(), WCSession.default.isReachable else {
            reply = "iPhone is unreachable. Open Caddie on iPhone and retry."
            return
        }
        let id = UUID()
        requestID = id
        waiting = true
        reply = ""
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            self?.finish(id, text: "No reply. Open Caddie on iPhone and retry.", speak: false)
        }
        WCSession.default.sendMessage(["question": String(question.prefix(280))], replyHandler: { data in
            let text = data["reply"] as? String ?? "No reply. Try again."
            Task { @MainActor in self.finish(id, text: text, speak: true) }
        }, errorHandler: { _ in
            Task { @MainActor in self.finish(id, text: "Connection lost. Open Caddie on iPhone and retry.", speak: false) }
        })
    }

    func cancel() {
        requestID = nil
        timeout?.cancel()
        waiting = false
        speaker.stopSpeaking(at: .immediate)
    }

    private func finish(_ id: UUID, text: String, speak: Bool) {
        guard requestID == id else { return }
        cancel()
        reply = text
        if speak {
            speaker.speak(AVSpeechUtterance(string: text.replacingOccurrences(of: "Simulated advice. ", with: "", options: .anchored)))
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        sessionReachabilityDidChange(session)
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let current = session.isReachable
        Task { @MainActor in self.reachable = current }
    }
}

@main
@MainActor
struct WatchCaddie: App {
    @StateObject private var turn = WatchTurn()
    @State private var question = ""

    var body: some Scene {
        WindowGroup {
            ScrollView {
                Text("Caddie")
                    .font(.headline)
                Text(turn.reachable ? "iPhone reachable" : "Open Caddie on iPhone")
                    .foregroundStyle(.secondary)
                TextField("Dictate or type", text: $question)
                Button(turn.waiting ? "Waiting for iPhone…" : "Ask / Retry") { turn.send(question) }
                    .disabled(turn.waiting || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel audio") { turn.cancel() }
                if !turn.reply.isEmpty { Text(turn.reply) }
            }.onDisappear { turn.cancel() }
        }
    }
}
