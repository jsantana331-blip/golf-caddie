import AVFoundation
import OSLog
import Speech
import SwiftUI
import WatchConnectivity

@MainActor
final class PhoneTurn: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, WCSessionDelegate {
    @Published var transcript = ""
    @Published var status = ""
    @Published var listening = false
    @Published var requesting = false

    var answerWatch: ((String) -> String)?
    private let engine = AVAudioEngine()
    private let speaker = AVSpeechSynthesizer()
    private let recognizer = SFSpeechRecognizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var sessionID = UUID()
    private var stoppedAt: ContinuousClock.Instant?
    private var speechID: ObjectIdentifier?
    private var hasTap = false
    private var capability: PlayCapability = .restricted
    private nonisolated static let connectivityLog = Logger(subsystem: "com.caddie.pilot.connectivity", category: "phone")

    override init() {
        super.init()
        speaker.delegate = self
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)),
            name: AVAudioSession.interruptionNotification, object: nil)
    }

    func start() {
        cancel()
        requesting = true
        let id = sessionID
        SFSpeechRecognizer.requestAuthorization { [weak self] permission in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                guard permission == .authorized, await AVAudioApplication.requestRecordPermission() else {
                    if self.sessionID == id {
                        self.requesting = false
                        self.status = "Microphone or speech access unavailable. You can type instead."
                    }
                    return
                }
                guard self.sessionID == id else { return }
                self.requesting = false
                self.begin(id: id)
            }
        }
    }

    func publishCapability(_ capability: PlayCapability) {
        self.capability = capability
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        do {
            try WCSession.default.updateApplicationContext([PlayCapability.watchContextKey: capability.rawValue])
        } catch {
            // The phone still checks the capability for every arriving request.
        }
    }

    private func begin(id: UUID) {
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            status = "On-device speech is unavailable for this language. You can type instead."
            return
        }
        let bufferRequest = SFSpeechAudioBufferRecognitionRequest()
        bufferRequest.requiresOnDeviceRecognition = true
        bufferRequest.shouldReportPartialResults = true
        request = bufferRequest
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
            try audio.setActive(true)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceError.noInput }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in bufferRequest.append(buffer) }
            hasTap = true
            transcript = ""
            engine.prepare()
            try engine.start()
            listening = true
            status = "Listening. Tap Stop when finished."
            task = recognizer.recognitionTask(with: bufferRequest) { [weak self] result, error in
                Task { @MainActor in
                    guard let self, self.sessionID == id else { return }
                    if let result { self.transcript = result.bestTranscription.formattedString }
                    if error != nil || result?.isFinal == true {
                        self.stop()
                        if error != nil { self.status = "Speech ended. Check the text or try again." }
                    }
                }
            }
        } catch {
            cancel()
            status = "Recording could not start. You can type instead."
        }
    }

    private enum VoiceError: Error { case noInput }

    func stop() {
        guard listening else { return }
        stoppedAt = .now
        stopInput()
        request?.endAudio()
        status = "Check the question, then ask."
    }

    private func stopInput() {
        if hasTap {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        listening = false
    }

    func cancel() {
        sessionID = UUID()
        requesting = false
        stopInput()
        task?.cancel()
        task = nil
        request = nil
        speaker.stopSpeaking(at: .immediate)
        speechID = nil
        stoppedAt = nil
        status = ""
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    @objc nonisolated private func interrupted(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        Task { @MainActor in
            cancel()
            status = "Audio interrupted. Tap the microphone to retry."
        }
    }

    func speak(_ text: String) {
        stop()
        sessionID = UUID()
        task?.cancel()
        task = nil
        request = nil
        speaker.stopSpeaking(at: .immediate)
        let audio = AVAudioSession.sharedInstance()
        do {
            try audio.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try audio.setActive(true)
            let utterance = AVSpeechUtterance(string: text)
            speechID = ObjectIdentifier(utterance)
            speaker.speak(utterance)
        } catch {
            status = "Audio unavailable. Read the reply below."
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
            if speechID == id, let stoppedAt {
                let elapsed = stoppedAt.duration(to: callbackAt).components
                let seconds = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
                status = String(format: "Stop to useful speech callback: %.2f s", seconds)
                self.stoppedAt = nil
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !listening && !speaker.isSpeaking {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Self.connectivityLog.notice("Session activation \(activationState.rawValue), paired \(session.isPaired), watch installed \(session.isWatchAppInstalled)")
        guard activationState == .activated else { return }
        Task { @MainActor in publishCapability(capability) }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        guard session.activationState == .activated else { return }
        Task { @MainActor in publishCapability(capability) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                            replyHandler: @escaping ([String: Any]) -> Void) {
        Self.connectivityLog.notice("Received paired request")
        let question = String((message["question"] as? String ?? "").prefix(280))
        Task { @MainActor in
            guard capability.allowsLiveAdvice else {
                replyHandler(["reply": AdviceOutput.restricted.spokenText])
                return
            }
            let reply = answerWatch?(question) ?? "Open Caddie on iPhone and retry."
            replyHandler(["reply": reply])
        }
    }
}
