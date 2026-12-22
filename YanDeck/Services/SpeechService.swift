import Foundation
import AVFoundation
import Observation

@Observable
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()

    private var synthesizer: AVSpeechSynthesizer?
    private var audioSessionConfigured = false
    var isSpeaking = false
    var speechRate: Float = AVSpeechUtteranceDefaultSpeechRate
    static let slowMedicalRate: Float = 0.34

    override init() {
        super.init()
    }

    func speak(_ text: String, languageCode: String, slow: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        stop()
        configurePlaybackSessionIfNeeded()

        let activeSynthesizer: AVSpeechSynthesizer
        if let existing = synthesizer {
            activeSynthesizer = existing
        } else {
            let created = AVSpeechSynthesizer()
            created.delegate = self
            synthesizer = created
            activeSynthesizer = created
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = AVSpeechSynthesisVoice(language: languageCode)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        let targetRate = slow ? Self.slowMedicalRate : speechRate
        utterance.rate = min(max(targetRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        isSpeaking = true
        activeSynthesizer.speak(utterance)
    }

    func stop() {
        guard let synthesizer, isSpeaking || synthesizer.isSpeaking else {
            if isSpeaking { isSpeaking = false }
            return
        }
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        if isSpeaking {
            isSpeaking = false
        }
    }

    private func configurePlaybackSessionIfNeeded() {
        guard !audioSessionConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        audioSessionConfigured = true
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
        }
    }
}
