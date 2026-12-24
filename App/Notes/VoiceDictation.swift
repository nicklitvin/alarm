import AVFoundation
import Observation
import Speech
import UIKit

/// Turns speech into text for a note: listens to the microphone and reports what's been said so
/// far, again and again, until stopped. Recognition happens on the device when it can (no audio
/// leaves it), with punctuation added.
@MainActor
@Observable
final class VoiceDictation {
    enum Problem: Equatable {
        /// Microphone or speech recognition was turned off for Swiss Alarm.
        case notAllowed
        /// Speech recognition isn't available right now (no network for a language without
        /// on-device support, or not supported here).
        case unavailable
    }

    private(set) var isListening = false
    /// How loud it is now, 0…1 (for the button's animation).
    private(set) var level: Double = 0
    var problem: Problem?

    @ObservationIgnored private let engine = AVAudioEngine()
    /// The current request, read on the audio thread too.
    @ObservationIgnored private let current = CurrentRequest()
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    /// A new stretch of text begins (a fresh start, or recognition restarting after a pause).
    @ObservationIgnored private var onBegin: (() -> Void)?
    /// What's been said in this stretch so far. Returns false if the note changed underneath, which stops.
    @ObservationIgnored private var onText: ((String) -> Bool)?
    /// Which recognition the callbacks belong to (ones from a finished recognition are ignored).
    @ObservationIgnored private var generation = 0

    func toggle(onBegin: @escaping () -> Void, onText: @escaping (String) -> Bool) {
        if isListening { stop() } else { Task { await start(onBegin: onBegin, onText: onText) } }
    }

    func start(onBegin: @escaping () -> Void, onText: @escaping (String) -> Bool) async {
        guard !isListening else { return }
        guard await Self.authorize() else { problem = .notAllowed; return }
        let recognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer, recognizer.isAvailable else { problem = .unavailable; return }
        self.recognizer = recognizer
        self.onBegin = onBegin
        self.onText = onText

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            let current = self.current
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                // Audio thread: hand the sound straight to whichever request is current.
                current.request?.append(buffer)
                let level = Self.level(of: buffer)
                Task { @MainActor [weak self] in self?.level = level }
            }
            engine.prepare()
            try engine.start()
        } catch {
            cleanUp()
            problem = .unavailable
            return
        }
        isListening = true
        UIApplication.shared.isIdleTimerDisabled = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        beginRecognition()
    }

    func stop() {
        guard isListening else { return }
        current.request?.endAudio()
        cleanUp()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// One recognition. Server recognition ends by itself after about a minute and on-device after
    /// a long pause; while still listening, the next one picks up where it left off.
    private func beginRecognition() {
        guard let recognizer else { return }
        generation += 1
        let thisGeneration = generation
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        self.current.request = request
        onBegin?()

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            Task { @MainActor [weak self] in
                guard let self, self.generation == thisGeneration, self.isListening else { return }
                if let text, self.onText?(text) == false {
                    self.stop()
                    return
                }
                if isFinal || error != nil {
                    // Said nothing at all before it gave up: nothing to continue, so stop.
                    if text == nil, error != nil { self.stop(); return }
                    self.beginRecognition()
                }
            }
        }
    }

    private func cleanUp() {
        generation += 1
        task?.cancel()
        task = nil
        current.request = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isListening = false
        level = 0
        onBegin = nil
        onText = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: - Permissions

    private static func authorize() async -> Bool {
        let speech: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    // MARK: - Level

    private nonisolated static func level(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
        let rms = sqrt(sum / Float(buffer.frameLength))
        // About -50 dB (quiet room) → 0, -10 dB (speaking up close) → 1.
        let db = 20 * log10(max(rms, 0.000_001))
        return Double(min(max((db + 50) / 40, 0), 1))
    }
}

/// The request the microphone's sound goes to, shared with the audio thread.
private final class CurrentRequest: @unchecked Sendable {
    private let lock = NSLock()
    private var value: SFSpeechAudioBufferRecognitionRequest?
    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}
