import Foundation
import Vision
import UIKit

enum OCRServiceError: LocalizedError {
    case invalidImage

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "無法讀取圖片進行文字辨識"
        }
    }
}

enum OCRService {
    static func recognizeLines(from image: UIImage) async throws -> [String] {
        guard let cgImage = image.cgImage else {
            throw OCRServiceError.invalidImage
        }

        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hant", "en-US", "ja-JP", "ko-KR"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try handler.perform([request])

            let observations = request.results ?? []
            return observations.compactMap { observation in
                observation.topCandidates(1).first?.string
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
        }.value
    }
}
