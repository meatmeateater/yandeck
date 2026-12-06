import Foundation
import UserNotifications

enum NotificationService {
    private static let dailyReminderID = "yandeck.daily.study.reminder"
    static let reminderEnabledKey = "yandeck.reminder.enabled"
    static let reminderHourKey = "yandeck.reminder.hour"
    static let reminderMinuteKey = "yandeck.reminder.minute"

    static func scheduleDailyReminder(hour: Int, minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return false }

        center.removePendingNotificationRequests(withIdentifiers: [dailyReminderID])

        let content = UNMutableNotificationContent()
        content.title = "YanDeck 每日複習時間到啦！"
        content.body = "花 3 分鐘複習一下今天的圖文單字卡，維持連續打卡紀錄。"
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: dailyReminderID, content: content, trigger: trigger)

        do {
            try await center.add(request)
            UserDefaults.standard.set(true, forKey: reminderEnabledKey)
            UserDefaults.standard.set(hour, forKey: reminderHourKey)
            UserDefaults.standard.set(minute, forKey: reminderMinuteKey)
            return true
        } catch {
            return false
        }
    }

    static func cancelDailyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [dailyReminderID])
        UserDefaults.standard.set(false, forKey: reminderEnabledKey)
    }
}
