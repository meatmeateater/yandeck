import Foundation
import AVFoundation
import Observation

@Observable
final class AudioRecorderService: NSObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    static let shared = AudioRecorderService()

    var isRecording = false
    var isPlaying = false
    var activeFileName: String?
    var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?

    func toggleRecording(targetFileName: String? = nil, completion: @escaping (String?) -> Void) {
        if isRecording {
            let recorded = stopRecording()
            completion(recorded)
            return
        }

        SpeechService.shared.stop()
        stopPlayback()

        let fileName = targetFileName ?? MediaStore.shared.newAudioFileName()
        let url = MediaStore.shared.audioURL(for: fileName)

        let startBlock: @Sendable () -> Void = {
            Task { @MainActor in
                self.beginRecording(to: url, fileName: fileName)
            }
        }

        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                if granted {
                    startBlock()
                } else {
                    Task { @MainActor in
                        self.errorMessage = "未取得麥克風權限，請在 iOS 設定中允許 YanDeck 使用麥克風。"
                        completion(nil)
                    }
                }
            }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                if granted {
                    startBlock()
                } else {
                    Task { @MainActor in
                        self.errorMessage = "未取得麥克風權限，請在 iOS 設定中允許 YanDeck 使用麥克風。"
                        completion(nil)
                    }
                }
            }
        }
    }

    private func beginRecording(to url: URL, fileName: String) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            newRecorder.delegate = self
            newRecorder.record()

            recorder = newRecorder
            activeFileName = fileName
            isRecording = true
            errorMessage = nil
        } catch {
            errorMessage = "無法啟動錄音：\(error.localizedDescription)"
            isRecording = false
            activeFileName = nil
        }
    }

    @discardableResult
    func stopRecording() -> String? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        if isRecording {
            isRecording = false
        }
        let fileName = activeFileName
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return fileName
    }

    func play(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        if isPlaying && activeFileName == fileName {
            stopPlayback()
            return
        }

        SpeechService.shared.stop()
        if isRecording { _ = stopRecording() }

        let url = MediaStore.shared.audioURL(for: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            errorMessage = "找不到錄音檔"
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.delegate = self
            newPlayer.play()
            player = newPlayer
            activeFileName = fileName
            isPlaying = true
        } catch {
            errorMessage = "無法播放錄音：\(error.localizedDescription)"
            isPlaying = false
        }
    }

    func stopPlayback() {
        guard player != nil || isPlaying else { return }
        player?.stop()
        player = nil
        if isPlaying {
            isPlaying = false
        }
    }

    func stopAll() {
        _ = stopRecording()
        stopPlayback()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
        }
    }
}
