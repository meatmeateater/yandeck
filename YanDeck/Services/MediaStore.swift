import Foundation
import UIKit

enum MediaStoreError: LocalizedError {
    case invalidImageData
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "無法解析圖片資料"
        case .encodingFailed:
            return "圖片或音訊編碼失敗"
        }
    }
}

/// Manages local image, thumbnail, and audio files outside SwiftData to keep database queries fast.
final class MediaStore {
    static let shared = MediaStore()

    let baseDirectory: URL
    let imagesDirectory: URL
    let thumbsDirectory: URL
    let audioDirectory: URL

    private let fileManager: FileManager
    private let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        return cache
    }()
    private let thumbCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    init(baseDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let root = baseDirectory ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YanDeckMedia", isDirectory: true)
        self.baseDirectory = root
        self.imagesDirectory = root.appendingPathComponent("Images", isDirectory: true)
        self.thumbsDirectory = root.appendingPathComponent("Thumbs", isDirectory: true)
        self.audioDirectory = root.appendingPathComponent("Audio", isDirectory: true)
        ensureDirectories()
    }

    private func ensureDirectories() {
        for dir in [baseDirectory, imagesDirectory, thumbsDirectory, audioDirectory] {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    @discardableResult
    func saveImage(_ image: UIImage) throws -> String {
        ensureDirectories()
        let fileName = "\(UUID().uuidString).jpg"
        let fullImage = resize(image, maxDimension: 1600)
        guard let fullData = fullImage.jpegData(compressionQuality: 0.82) else {
            throw MediaStoreError.encodingFailed
        }
        try fullData.write(to: imageURL(for: fileName), options: .atomic)

        let thumbImage = resize(image, maxDimension: 300)
        if let thumbData = thumbImage.jpegData(compressionQuality: 0.75) {
            try thumbData.write(to: thumbURL(for: fileName), options: .atomic)
        }
        let key = fileName as NSString
        imageCache.setObject(fullImage, forKey: key)
        thumbCache.setObject(thumbImage, forKey: key)
        return fileName
    }

    @discardableResult
    func saveImageData(_ data: Data) throws -> String {
        guard let image = UIImage(data: data) else {
            throw MediaStoreError.invalidImageData
        }
        return try saveImage(image)
    }

    func imageURL(for fileName: String) -> URL {
        imagesDirectory.appendingPathComponent(fileName)
    }

    func thumbURL(for fileName: String) -> URL {
        thumbsDirectory.appendingPathComponent(fileName)
    }

    func audioURL(for fileName: String) -> URL {
        audioDirectory.appendingPathComponent(fileName)
    }

    func newAudioFileName() -> String {
        ensureDirectories()
        return "\(UUID().uuidString).m4a"
    }

    @discardableResult
    func saveAudioData(_ data: Data, fileName: String? = nil) throws -> String {
        ensureDirectories()
        let targetName = fileName ?? newAudioFileName()
        try data.write(to: audioURL(for: targetName), options: .atomic)
        return targetName
    }

    func loadImage(fileName: String?) -> UIImage? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let key = fileName as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        guard let image = UIImage(contentsOfFile: imageURL(for: fileName).path) else {
            return nil
        }
        imageCache.setObject(image, forKey: key)
        return image
    }

    func loadThumbnail(fileName: String?) -> UIImage? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let key = fileName as NSString
        if let cached = thumbCache.object(forKey: key) {
            return cached
        }
        if let thumb = UIImage(contentsOfFile: thumbURL(for: fileName).path) {
            thumbCache.setObject(thumb, forKey: key)
            return thumb
        }
        if let full = loadImage(fileName: fileName) {
            thumbCache.setObject(full, forKey: key)
            return full
        }
        return nil
    }

    func readMediaData(fileName: String?) -> Data? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let imagePath = imageURL(for: fileName)
        if fileManager.fileExists(atPath: imagePath.path) {
            return try? Data(contentsOf: imagePath)
        }
        let audioPath = audioURL(for: fileName)
        if fileManager.fileExists(atPath: audioPath.path) {
            return try? Data(contentsOf: audioPath)
        }
        return nil
    }

    func deleteMedia(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        let key = fileName as NSString
        imageCache.removeObject(forKey: key)
        thumbCache.removeObject(forKey: key)
        for url in [imageURL(for: fileName), thumbURL(for: fileName), audioURL(for: fileName)] {
            if fileManager.fileExists(atPath: url.path) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    @discardableResult
    func cleanupOrphanedMedia(referencedFiles: Set<String>) -> Int {
        var removedCount = 0
        for dir in [imagesDirectory, thumbsDirectory, audioDirectory] {
            guard let contents = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                continue
            }
            for fileURL in contents {
                let name = fileURL.lastPathComponent
                if !referencedFiles.contains(name) {
                    if (try? fileManager.removeItem(at: fileURL)) != nil {
                        let key = name as NSString
                        imageCache.removeObject(forKey: key)
                        thumbCache.removeObject(forKey: key)
                        removedCount += 1
                    }
                }
            }
        }
        return removedCount
    }

    func totalStorageBytes() -> Int64 {
        var total: Int64 = 0
        for dir in [imagesDirectory, thumbsDirectory, audioDirectory] {
            guard let contents = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else {
                continue
            }
            for url in contents {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                total += Int64(size)
            }
        }
        return total
    }

    private func resize(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let longest = max(size.width, size.height)
        guard longest > maxDimension else {
            return normalizedOrientationImage(image, targetSize: size)
        }
        let scale = maxDimension / longest
        let targetSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        return normalizedOrientationImage(image, targetSize: targetSize)
    }

    private func normalizedOrientationImage(_ image: UIImage, targetSize: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
