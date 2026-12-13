import Foundation
import Speech
import AVFoundation

/// Whether hands-free voice capture can run right now.
enum VoiceAccess: Equatable {
    case ready
    /// Microphone or Speech Recognition was declined in System Settings.
    case denied
    /// The recognizer for this language can't run on this Mac. Yapi never
    /// falls back to server dictation, so voice is off in that case.
    case noOnDevice
}

/// Microphone → on-device transcription and (optional) audio file.
///
/// - On-device only: a recognition request is created only when
///   `supportsOnDeviceRecognition` is true, and it sets
///   `requiresOnDeviceRecognition = true`. Audio never goes to a server.
/// - macOS has no AVAudioSession (that's iOS); AVAudioEngine is used directly.
/// - Recording still works without speech permission: you just get audio.
final class SpeechService: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var transcribedText = ""
    /// Speech permitted, recognizer up, and it runs on this Mac.
    @Published private(set) var isAvailable = false
    @Published private(set) var isOnDevice = false
    /// 0...1, a calm level meter for the UI.
    @Published private(set) var level: Float = 0
    /// Last time the transcript changed. Nil until the first word is heard.
    /// Used for "stop after a short silence".
    @Published private(set) var lastHeardAt: Date?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioFile: AVAudioFile?
    private(set) var recordingStartedAt: Date?
    private let speechRecognizer: SFSpeechRecognizer?

    /// Words to bias recognition toward (his spellings, known people).
    var contextualHints: [String] = []
    /// The language this service listens in.
    let locale: Locale

    override init() {
        let locale = Self.captureLocale()
        self.locale = locale
        self.speechRecognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        super.init()
        refreshAvailability()
    }

    // MARK: - Language

    /// Settings key. Empty means "same as this Mac".
    static let languageKey = "yapi.capture.language"

    static func captureLocale() -> Locale {
        let id = UserDefaults.standard.string(forKey: languageKey) ?? ""
        return id.isEmpty ? Locale.current : Locale(identifier: id)
    }

    /// Languages this Mac can transcribe without a server. English, Hindi and
    /// Telugu first when present, then the rest by name. Checked live: the
    /// list depends on what macOS has downloaded.
    static func onDeviceLanguages() -> [Locale] {
        let preferred = ["en", "hi", "te"]
        let locales = SFSpeechRecognizer.supportedLocales().filter { locale in
            SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true
        }
        func rank(_ l: Locale) -> Int {
            let code = l.language.languageCode?.identifier ?? ""
            return preferred.firstIndex(of: code) ?? preferred.count
        }
        return locales.sorted { a, b in
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return displayName(a) < displayName(b)
        }
    }

    static func displayName(_ locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    // MARK: - Permissions

    /// Reads current permission without prompting.
    func refreshAvailability() {
        let authorized = SFSpeechRecognizer.authorizationStatus() == .authorized
        let ready = speechRecognizer?.isAvailable ?? false
        let onDevice = speechRecognizer?.supportsOnDeviceRecognition ?? false
        onMain {
            self.isAvailable = authorized && ready && onDevice
            self.isOnDevice = onDevice
        }
    }

    /// Asks for speech + microphone access (macOS shows its own prompts once).
    @discardableResult
    func requestAccess() async -> Bool {
        await ensureAccess() == .ready
    }

    /// Prompts only if the person hasn't decided yet, then says whether
    /// hands-free listening can start.
    func ensureAccess() async -> VoiceAccess {
        var speechStatus = SFSpeechRecognizer.authorizationStatus()
        if speechStatus == .notDetermined {
            speechStatus = await withCheckedContinuation { cont in
                SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
            }
        }
        let mic = await Self.requestMicrophone()
        refreshAvailability()
        guard speechStatus == .authorized, mic else { return .denied }
        guard let recognizer = speechRecognizer, recognizer.supportsOnDeviceRecognition else { return .noOnDevice }
        return .ready
    }

    static func requestMicrophone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                AVCaptureDevice.requestAccess(for: .audio) { cont.resume(returning: $0) }
            }
        default: return false
        }
    }

    // MARK: - Recording

    /// Starts listening. Pass a file URL to also keep the audio (voice journal).
    func startRecording(writingTo fileURL: URL? = nil) throws {
        stopRecording()

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw SpeechError.noMicrophone }

        if let fileURL {
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: Int(format.channelCount),
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            audioFile = try AVAudioFile(
                forWriting: fileURL,
                settings: settings,
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
        }

        let request = makeRecognitionRequest()
        recognitionRequest = request

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            request?.append(buffer)
            try? self?.audioFile?.write(from: buffer)
            self?.updateLevel(buffer)
        }

        engine.prepare()
        try engine.start()
        audioEngine = engine
        recordingStartedAt = Date()

        // Set synchronously when we're on main, so callers can rely on it at once.
        onMain {
            self.transcribedText = ""
            self.lastHeardAt = nil
            self.isRecording = true
        }

        if let request, let recognizer = speechRecognizer {
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.onMain {
                        if text != self.transcribedText {
                            self.transcribedText = text
                            self.lastHeardAt = Date()
                        }
                    }
                }
                if error != nil || result?.isFinal == true {
                    self.recognitionTask = nil
                }
            }
        }
    }

    /// Nil when speech isn't allowed or can't run on this Mac: then we only
    /// record audio (journal) or the capture panel falls back to typing.
    private func makeRecognitionRequest() -> SFSpeechAudioBufferRecognitionRequest? {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = speechRecognizer, recognizer.isAvailable,
              recognizer.supportsOnDeviceRecognition else { return nil }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        if !contextualHints.isEmpty { request.contextualStrings = Array(contextualHints.prefix(100)) }
        return request
    }

    /// Stops listening and closes the audio file. Returns the recorded length.
    /// The recognizer may still deliver its final words shortly after.
    @discardableResult
    func stopRecording() -> TimeInterval {
        let length = recordingStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioEngine = nil
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        audioFile = nil // closes and finalises the file
        recordingStartedAt = nil
        onMain {
            self.isRecording = false
            self.level = 0
        }
        return length
    }

    /// Stops and throws away any pending transcription.
    func cancel() {
        recognitionTask?.cancel()
        recognitionTask = nil
        stopRecording()
    }

    private func updateLevel(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        var sum: Float = 0
        for i in 0..<count { sum += data[i] * data[i] }
        let rms = (sum / Float(count)).squareRoot()
        let normalized = min(1, rms * 12)
        DispatchQueue.main.async { self.level = self.level * 0.6 + normalized * 0.4 }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
}

enum SpeechError: Error {
    case notAvailable
    case noMicrophone
    case requestFailed
    case audioEngineFailed
}
