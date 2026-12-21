import SwiftUI

@main
struct BirdChargeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            AlertSetupView()
        }
    }
}
