import Foundation

/// Tracks local backup status in Free-Signing-Safe mode and documents the CloudKit extension point.
enum SyncService {
    private static let lastBackupDateKey = "yandeck.lastBackupDate"

    static var isFreeSigningSafeMode: Bool {
        true
    }

    static var lastBackupDate: Date? {
        let ts = UserDefaults.standard.double(forKey: lastBackupDateKey)
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }

    static func markBackupExported(at date: Date = Date()) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: lastBackupDateKey)
    }
}
