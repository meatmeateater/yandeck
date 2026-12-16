import Foundation
import UserNotifications

enum NotificationService {
    private static let dailyReminderID = "yandeck.daily.study.reminder"
    private static let resignReminderID = "yandeck.sixday.resign.reminder"
    static let reminderEnabledKey = "yandeck.reminder.enabled"
    static let reminderHourKey = "yandeck.reminder.hour"
    static let reminderMinuteKey = "yandeck.reminder.minute"
    static let resignReminderEnabledKey = "yandeck.resignReminder.enabled"

    static func scheduleDailyReminder(hour: Int, minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard granted else { return false }

        center.removePendingNotificationRequests(withIdentifiers: [dailyReminderID])

        let content = UNMutableNotificationContent()
        content.title = "YanDeck 每日 5 分鐘複習時間"
        content.body = "今日的 FSRS 多益與醫學卡片已準備好，花 5 分鐘維持長期記憶！"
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

    static func scheduleSixDayResignReminder() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }

        center.removePendingNotificationRequests(withIdentifiers: [resignReminderID])
        let content = UNMutableNotificationContent()
        content.title = "YanDeck 免費簽章續簽提醒"
        content.body = "距離免費 Apple ID 7 天憑證到期剩約 1 天，記得連回 Mac 按一次 Run 並順手備份。"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 6 * 86_400, repeats: true)
        let request = UNNotificationRequest(identifier: resignReminderID, content: content, trigger: trigger)
        do {
            try await center.add(request)
            UserDefaults.standard.set(true, forKey: resignReminderEnabledKey)
            return true
        } catch {
            return false
        }
    }

    static func cancelSixDayResignReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [resignReminderID])
        UserDefaults.standard.set(false, forKey: resignReminderEnabledKey)
    }
}
