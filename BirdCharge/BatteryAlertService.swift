import BackgroundTasks
import Foundation
import OSLog
import UIKit
import UserNotifications

@MainActor
final class BatteryAlertService {
    static let shared = BatteryAlertService()
    static let refreshTaskIdentifier = "com.example.BirdCharge.battery-refresh"
    static let reminderCategoryIdentifier = "battery-threshold-actions"
    static let stopReminderActionIdentifier = "stop-battery-reminder"
    static let snoozeReminderActionIdentifier = "snooze-battery-reminder"

    private let defaults = UserDefaults.standard
    private let notificationCenter = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "com.example.BirdCharge", category: "BatteryAlerts")
    private var batteryLevelObserver: NSObjectProtocol?
    private let immediateReminderIdentifier = "battery-threshold"
    private let repeatingReminderIdentifier = "battery-threshold-repeating"
    private let stoppedReminderKey = "remindersStoppedForCurrentLowBatteryCycle"
    private let reminderIntervalKey = "batteryReminderInterval"

    private init() {}

    func requestNotificationAuthorization() async throws -> Bool {
        try await notificationCenter.requestAuthorization(options: [.alert, .sound])
    }

    func notificationSoundsEnabled() async -> Bool {
        let settings = await notificationCenter.notificationSettings()
        return settings.soundSetting == .enabled
    }

    func sendTestNotification() async throws -> Bool {
        let settings = await notificationCenter.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "Bird Charge test alert"
        content.body = "Notifications are working on this device."
        content.sound = .default

        try await notificationCenter.add(
            UNNotificationRequest(
                identifier: "test-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
        )
        return true
    }

    func saveSettings(threshold: Double, vibration: Bool, sound: Bool) async {
        defaults.set(threshold, forKey: "batteryThreshold")
        defaults.removeObject(forKey: "textMessageEnabled")
        defaults.set(vibration, forKey: "vibrationEnabled")
        defaults.set(sound, forKey: "soundEnabled")
        defaults.set(false, forKey: "hasAlertedForCurrentLowBatteryCycle")
        defaults.set(false, forKey: stoppedReminderKey)
        defaults.set(5 * 60, forKey: reminderIntervalKey)
        clearReminderNotifications()
    }

    func beginForegroundMonitoring() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        observeBatteryChanges()
        scheduleBackgroundCheck()
        Task {
            _ = await checkBatteryLevel()
        }
    }

    func refreshBackgroundSchedule() {
        scheduleBackgroundCheck()
    }

    func checkBatteryLevel(forceReminderReschedule: Bool = false) async -> Bool {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryLevel = UIDevice.current.batteryLevel
        guard batteryLevel >= 0 else {
            return true
        }

        let percentage = Int((Double(batteryLevel) * 100).rounded())
        let threshold = Int(defaults.object(forKey: "batteryThreshold") as? Double ?? 25)
        let hasAlerted = defaults.bool(forKey: "hasAlertedForCurrentLowBatteryCycle")

        guard percentage <= threshold else {
            defaults.set(false, forKey: "hasAlertedForCurrentLowBatteryCycle")
            defaults.set(false, forKey: stoppedReminderKey)
            defaults.set(5 * 60, forKey: reminderIntervalKey)
            clearReminderNotifications()
            return true
        }

        guard !defaults.bool(forKey: stoppedReminderKey),
              defaults.bool(forKey: "vibrationEnabled") || defaults.bool(forKey: "soundEnabled") else {
            return true
        }

        let settings = await notificationCenter.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return true
        }

        let content = reminderContent(
            body: "Battery was \(percentage)% when Bird Charge checked (alert level: \(threshold)%). iOS may deliver this notification later."
        )

        do {
            if !hasAlerted {
                try await notificationCenter.add(
                    UNNotificationRequest(
                        identifier: immediateReminderIdentifier,
                        content: content,
                        trigger: nil
                    )
                )
                defaults.set(true, forKey: "hasAlertedForCurrentLowBatteryCycle")
            }

            try await ensureRepeatingReminder(
                threshold: threshold,
                replacingExisting: forceReminderReschedule
            )
            return true
        } catch {
            logger.error("Could not schedule low-battery reminder: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func handleReminderAction(_ actionIdentifier: String) async {
        switch actionIdentifier {
        case Self.stopReminderActionIdentifier:
            defaults.set(true, forKey: stoppedReminderKey)
            clearReminderNotifications()
        case Self.snoozeReminderActionIdentifier:
            defaults.set(true, forKey: "hasAlertedForCurrentLowBatteryCycle")
            defaults.set(15 * 60, forKey: reminderIntervalKey)
            clearReminderNotifications()
            _ = await checkBatteryLevel(forceReminderReschedule: true)
        default:
            break
        }
    }

    private func reminderContent(body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Battery level is low"
        content.body = body
        content.categoryIdentifier = Self.reminderCategoryIdentifier
        content.sound = defaults.bool(forKey: "soundEnabled") ? .default : nil
        return content
    }

    private func ensureRepeatingReminder(threshold: Int, replacingExisting: Bool) async throws {
        let pendingRequests = await notificationCenter.pendingNotificationRequests()
        guard replacingExisting
                || !pendingRequests.contains(where: { $0.identifier == repeatingReminderIdentifier }) else {
            return
        }

        let content = reminderContent(
            body: "Bird Charge last checked your battery at or below \(threshold)%. Please charge your phone."
        )
        let interval = defaults.object(forKey: reminderIntervalKey) as? TimeInterval ?? 5 * 60
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)
        try await notificationCenter.add(
            UNNotificationRequest(
                identifier: repeatingReminderIdentifier,
                content: content,
                trigger: trigger
            )
        )
    }

    private func clearReminderNotifications() {
        notificationCenter.removePendingNotificationRequests(
            withIdentifiers: [immediateReminderIdentifier, repeatingReminderIdentifier]
        )
        notificationCenter.removeDeliveredNotifications(
            withIdentifiers: [immediateReminderIdentifier, repeatingReminderIdentifier]
        )
    }

    func scheduleBackgroundCheck() {
        guard defaults.bool(forKey: "vibrationEnabled") || defaults.bool(forKey: "soundEnabled") else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskIdentifier)
            return
        }

        #if targetEnvironment(simulator)
        return
        #else
        guard UIApplication.shared.backgroundRefreshStatus == .available else {
            return
        }

        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Could not schedule a background battery check: \(error.localizedDescription, privacy: .public)")
        }
        #endif
    }

    private func observeBatteryChanges() {
        guard batteryLevelObserver == nil else {
            return
        }

        batteryLevelObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                _ = await self?.checkBatteryLevel()
            }
        }
    }
}
