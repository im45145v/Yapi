import Foundation
import AVFoundation

/// Plays one journal recording at a time. Simple on purpose.
final class JournalAudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playingID: UUID?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var errorMessage: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(id: UUID, url: URL?) {
        if playingID == id, let player {
            if player.isPlaying { pause() } else { resume() }
            return
        }
        play(id: id, url: url)
    }

    func play(id: UUID, url: URL?) {
        stop()
        guard let url else {
            errorMessage = Copy.journalAudioMissing
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
            playingID = id
            duration = p.duration
            isPlaying = true
            errorMessage = nil
            startTimer()
        } catch {
            errorMessage = Copy.journalAudioMissing
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func resume() {
        player?.play()
        isPlaying = true
        startTimer()
    }

    func seek(to fraction: Double) {
        guard let player else { return }
        player.currentTime = max(0, min(1, fraction)) * player.duration
        currentTime = player.currentTime
    }

    func skip(by seconds: TimeInterval) {
        guard let player else { return }
        player.currentTime = max(0, min(player.duration, player.currentTime + seconds))
        currentTime = player.currentTime
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingID = nil
        isPlaying = false
        currentTime = 0
    }

    var progress: Double {
        duration > 0 ? currentTime / duration : 0
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, let player = self.player else { return }
            self.currentTime = player.currentTime
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.timer?.invalidate()
            self.isPlaying = false
            self.currentTime = 0
            self.playingID = nil
            self.player = nil
        }
    }
}
