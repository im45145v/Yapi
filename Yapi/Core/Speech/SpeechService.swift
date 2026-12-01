import Foundation
import Speech
import AVFoundation

/// Microphone → (optional) on-device transcription and (optional) audio file.
///
/// - macOS has no AVAudioSession (that's iOS); AVAudioEngine is used directly.
/// - Prefers on-device recognition whenever the recognizer supports it.
/// - Recording still works if speech recognition is denied: you just get audio.
final class SpeechService: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var transcribedText = ""
    /// Speech recognition permitted and the recognizer is up.
    @Published private(set) var isAvailable = false
    @Published private(set) var isOnDevice = false
    /// 0...1, a calm level meter for the UI.
    @Published private(set) var level: Float = 0

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioFile: AVAudioFile?
    private(set) var recordingStartedAt: Date?
    private let speechRecognizer: SFSpeechRecognizer?

    override init() {
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale.current) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        super.init()
        refreshAvailability()
    }

    // MARK: - Permissions

    /// Reads current permission without prompting.
    func refreshAvailability() {
        let authorized = SFSpeechRecognizer.authorizationStatus() == .authorized
        let ready = speechRecognizer?.isAvailable ?? false
        let onDevice = speechRecognizer?.supportsOnDeviceRecognition ?? false
        DispatchQueue.main.async {
            self.isAvailable = authorized && ready
            self.isOnDevice = onDevice
        }
    }

    /// Asks for speech + microphone access (macOS shows its own prompts once).
    @discardableResult
    func requestAccess() async -> Bool {
        let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        let mic = await Self.requestMicrophone()
        refreshAvailability()
        return mic && speechStatus == .authorized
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

        if let request, let recognizer = speechRecognizer {
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    DispatchQueue.main.async { self.transcribedText = text }
                }
                if error != nil || result?.isFinal == true {
                    self.recognitionTask = nil
                }
            }
        }

        DispatchQueue.main.async {
            self.transcribedText = ""
            self.isRecording = true
        }
    }

    /// Nil when speech recognition isn't allowed: then we just record audio.
    private func makeRecognitionRequest() -> SFSpeechAudioBufferRecognitionRequest? {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = speechRecognizer, recognizer.isAvailable else { return nil }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.addsPunctuation = true
        return request
    }

    /// Stops listening and closes the audio file. Returns the recorded length.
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
        DispatchQueue.main.async {
            self.isRecording = false
            self.level = 0
        }
        return length
    }

    /// Cancels transcription too (used when a panel closes mid-sentence).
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
}

enum SpeechError: Error {
    case notAvailable
    case noMicrophone
    case requestFailed
    case audioEngineFailed
}
