import BackgroundTasks
import UIKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.delegate = self
        notificationCenter.setNotificationCategories([
            UNNotificationCategory(
                identifier: BatteryAlertService.reminderCategoryIdentifier,
                actions: [
                    UNNotificationAction(
                        identifier: BatteryAlertService.stopReminderActionIdentifier,
                        title: "Stop reminder",
                        options: [.destructive]
                    ),
                    UNNotificationAction(
                        identifier: BatteryAlertService.snoozeReminderActionIdentifier,
                        title: "Snooze reminder for 15 mins",
                        options: []
                    )
                ],
                intentIdentifiers: [],
                options: []
            )
        ])

        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BatteryAlertService.refreshTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }

            self.handle(refreshTask)
        }
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            await BatteryAlertService.shared.handleReminderAction(response.actionIdentifier)
            completionHandler()
        }
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        BatteryAlertService.shared.beginForegroundMonitoring()
    }

    private func handle(_ task: BGAppRefreshTask) {
        let completion = BackgroundRefreshCompletion(task: task)
        task.expirationHandler = {
            completion.finish(success: false)
        }

        Task { @MainActor in
            let success = await BatteryAlertService.shared.checkBatteryLevel()
            completion.finish(success: success)
            BatteryAlertService.shared.scheduleBackgroundCheck()
        }
    }
}

private final class BackgroundRefreshCompletion: @unchecked Sendable {
    private let task: BGTask
    private let lock = NSLock()
    private var isFinished = false

    init(task: BGTask) {
        self.task = task
    }

    func finish(success: Bool) {
        lock.lock()
        defer { lock.unlock() }

        guard !isFinished else {
            return
        }
        isFinished = true
        task.setTaskCompleted(success: success)
    }
}
