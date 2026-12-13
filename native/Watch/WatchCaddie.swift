import AVFoundation
import OSLog
import SwiftUI
import WatchConnectivity

@MainActor
final class WatchTurn: NSObject, ObservableObject, WCSessionDelegate, AVSpeechSynthesizerDelegate {
    @Published var reply = ""
    @Published var waiting = false
    @Published var reachable = false
    @Published var capability: PlayCapability?
    @Published var diagnostic = ""
    private let speaker = AVSpeechSynthesizer()
    private var requestID: UUID?
    private var timeout: Task<Void, Never>?
    private var sentAt: ContinuousClock.Instant?
    private var speechID: ObjectIdentifier?
    private nonisolated static let connectivityLog = Logger(subsystem: "com.caddie.pilot.connectivity", category: "watch")

    override init() {
        super.init()
        speaker.delegate = self
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func send(_ question: String) {
        cancel()
        guard capability != .restricted else { return }
        guard WCSession.isSupported(), WCSession.default.isReachable else {
            reply = "iPhone is unreachable. Open Caddie on iPhone and retry."
            return
        }
        let id = UUID()
        requestID = id
        sentAt = .now
        Self.connectivityLog.notice("Sent paired request")
        waiting = true
        reply = ""
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            self?.finish(id, text: "No reply. Open Caddie on iPhone and retry.", speak: false)
        }
        WCSession.default.sendMessage(["question": String(question.prefix(280))], replyHandler: { data in
            Self.connectivityLog.notice("Received paired reply")
            let text = data["reply"] as? String ?? "No reply. Try again."
            Task { @MainActor in self.finish(id, text: text, speak: true) }
        }, errorHandler: { error in
            Self.connectivityLog.notice("Paired request failed with code \((error as NSError).code)")
            Task { @MainActor in self.finish(id, text: "Connection lost. Open Caddie on iPhone and retry.", speak: false) }
        })
    }

    func cancel() {
        requestID = nil
        timeout?.cancel()
        waiting = false
        sentAt = nil
        speechID = nil
        diagnostic = ""
        speaker.stopSpeaking(at: .immediate)
    }

    private func finish(_ id: UUID, text: String, speak: Bool) {
        guard requestID == id else { return }
        let startedAt = sentAt
        cancel()
        reply = text
        if speak {
            sentAt = startedAt
            let utterance = AVSpeechUtterance(string: text)
            speechID = ObjectIdentifier(utterance)
            speaker.speak(utterance)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        sessionReachabilityDidChange(session)
        let raw = session.receivedApplicationContext[PlayCapability.watchContextKey] as? String
        Task { @MainActor in applyCapability(raw) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let current = session.isReachable
        Self.connectivityLog.notice("iPhone reachability \(current)")
        Task { @MainActor in self.reachable = current }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let raw = applicationContext[PlayCapability.watchContextKey] as? String
        Task { @MainActor in applyCapability(raw) }
    }

    private func applyCapability(_ raw: String?) {
        capability = raw.flatMap(PlayCapability.init(rawValue:))
        if capability == .restricted {
            cancel()
            reply = ""
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let prefix = "Simulated advice. "
        let firstUsefulWord = utterance.speechString.hasPrefix(prefix) ? prefix.utf16.count : 0
        guard characterRange.location == firstUsefulWord else { return }
        let callbackAt = ContinuousClock.now
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard speechID == id, let sentAt else { return }
            let elapsed = sentAt.duration(to: callbackAt).components
            let seconds = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
            diagnostic = String(format: "Send to speech callback: %.2f s", seconds)
            self.sentAt = nil
        }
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
                if turn.capability == .restricted {
                    Text("Live advice is off in restricted play.")
                } else {
                    if !turn.reply.isEmpty {
                        Text(turn.reply).accessibilityIdentifier("shot-reply")
                    }
                    if !turn.diagnostic.isEmpty { Text(turn.diagnostic).foregroundStyle(.secondary) }
                    Button("Which club?") { turn.send("What club should I hit?") }
                        .disabled(turn.waiting)
                    TextField("Dictate or type", text: $question)
                    Button(turn.waiting ? "Waiting for iPhone…" : "Ask / Retry") { turn.send(question) }
                        .disabled(turn.waiting || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Cancel audio") { turn.cancel() }
                }
            }.onDisappear { turn.cancel() }
        }
    }
}
