//
//  DailyReminder.swift
//  MobileTIP
//

import Foundation
import UserNotifications

/// Reminds the user at 5 PM local time to do the daily question.
///
/// Local notifications can't check state when they fire, so instead of one repeating
/// reminder this schedules one-off reminders for the next few days and drops today's
/// for the current daily question once it is marked finished. It reschedules whenever
/// the daily question loads or a question's finished state changes.
///
/// LeetCode's daily changes at midnight UTC, so a reminder only names (or is skipped
/// for) the saved daily question if that question will still be live when it fires.
@MainActor
enum DailyReminder {
    static let reminderHour = 17
    private static let daysAhead = 7
    private static let identifierPrefix = "daily-reminder-"
    private static let dailySlugKey = "DailyReminder.dailySlug"
    private static let dailyTitleKey = "DailyReminder.dailyTitle"
    private static let dailyDateKey = "DailyReminder.dailyDate"

    /// Runs updates one at a time so two quick toggles can't interleave and leave a stale reminder.
    private static var latestUpdate: Task<Void, Never>?

    /// Records the current daily question, asks for permission the first time, and reschedules.
    static func dailyQuestionLoaded(_ daily: DailyQuestion) {
        let defaults = UserDefaults.standard
        defaults.set(daily.question.titleSlug, forKey: dailySlugKey)
        defaults.set(daily.question.title, forKey: dailyTitleKey)
        defaults.set(daily.date, forKey: dailyDateKey)

        enqueue {
            // Only prompts if the user hasn't answered before.
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await replacePendingReminders()
        }
    }

    /// Replaces the pending reminders based on the saved daily question and finished state.
    static func reschedule() {
        enqueue { await replacePendingReminders() }
    }

    private static func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = latestUpdate
        latestUpdate = Task {
            await previous?.value
            await work()
        }
    }

    private static func replacePendingReminders() async {
        let center = UNUserNotificationCenter.current()

        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let defaults = UserDefaults.standard
        let dailySlug = defaults.string(forKey: dailySlugKey)
        let dailyTitle = defaults.string(forKey: dailyTitleKey)
        let dailyDate = defaults.string(forKey: dailyDateKey)
        let dailyIsFinished = dailySlug.map(FinishedStore.isFinished) ?? false

        let utcDayFormatter = DateFormatter()
        utcDayFormatter.locale = Locale(identifier: "en_US_POSIX")
        utcDayFormatter.timeZone = TimeZone(identifier: "UTC")
        utcDayFormatter.dateFormat = "yyyy-MM-dd"

        let calendar = Calendar.current
        let now = Date()

        for dayOffset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: now),
                  let fireDate = calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: day),
                  fireDate > now else { continue }

            // Is the saved daily question the one that will be live when this fires?
            let isSavedDaily = dailyDate != nil && dailyDate == utcDayFormatter.string(from: fireDate)
            if isSavedDaily && dailyIsFinished { continue }

            let content = UNMutableNotificationContent()
            content.title = "Daily question"
            if isSavedDaily, let dailyTitle {
                content.body = "You haven't finished today's question yet: \(dailyTitle)"
            } else {
                content.body = "Today's daily question is waiting for you."
            }
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = identifierPrefix + String(Int(fireDate.timeIntervalSince1970))
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }
}
