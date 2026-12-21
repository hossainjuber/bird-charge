import SwiftUI

private enum BirdChargeColor {
    static let olive = Color(red: 0.57, green: 0.48, blue: 0.24)
    static let orange = Color(red: 0.93, green: 0.51, blue: 0.18)
    static let teal = Color(red: 0.21, green: 0.42, blue: 0.44)
    static let sand = Color(red: 0.98, green: 0.96, blue: 0.91)
}

struct AlertSetupView: View {
    @AppStorage("batteryThreshold") private var batteryThreshold = 25.0
    @AppStorage("vibrationEnabled") private var vibrationEnabled = true
    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("hasConfiguredAlert") private var hasConfiguredAlert = false

    @State private var showSavedConfirmation = false
    @State private var showNotificationSettingsPrompt = false
    @State private var notificationSettingsMessage = "Notifications are turned off for Bird Charge. Enable them in Settings to receive low-battery alerts."
    @State private var showSaveError = false
    @State private var saveErrorMessage = ""
    @State private var currentBatteryLevel: Float = -1
    @State private var showTestNotificationConfirmation = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    brandHeader

                    VStack(alignment: .leading, spacing: 8) {
                        Text(hasConfiguredAlert ? "YOUR ALERT" : "GET STARTED")
                            .font(.caption.weight(.bold))
                            .tracking(1.3)
                            .foregroundStyle(BirdChargeColor.olive)

                        Text(hasConfiguredAlert ? "Update your alert" : "Set your alert")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text("Choose a battery level and how you’d like to be notified.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    thresholdControl
                    alertOptions
                    deliveryLimitations
                    saveButton
                }
                .padding(24)
                .frame(maxWidth: 480, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(BirdChargeColor.sand.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear(perform: updateBatteryReading)
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                updateBatteryReading()
            }
            .alert("Settings saved", isPresented: $showSavedConfirmation) {
                Button("Done", role: .cancel) {}
            } message: {
                Text("Your preferences are saved. Battery alerts are best effort: iOS controls when background checks run, so an alert may be delayed or may not arrive exactly when your battery reaches the threshold.")
            }
            .alert("Allow notifications", isPresented: $showNotificationSettingsPrompt) {
                Button("Not now", role: .cancel) {}
                Button("Open Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else {
                        return
                    }
                    UIApplication.shared.open(url)
                }
            } message: {
                Text(notificationSettingsMessage)
            }
            .alert("Couldn’t save alert settings", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveErrorMessage)
            }
            .alert("Test alert sent", isPresented: $showTestNotificationConfirmation) {
                Button("Done", role: .cancel) {}
            } message: {
                Text("If notification banners are enabled, the test alert should appear while Bird Charge is open.")
            }
        }
        .tint(BirdChargeColor.teal)
    }

    private var brandHeader: some View {
        HStack(spacing: 12) {
            Image("BirdLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("BirdCharge logo")

            Text("Bird Charge")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(BirdChargeColor.teal)
        }
        .padding(.bottom, 4)
    }

    private var thresholdControl: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Alert me at or below")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(batteryThreshold))%")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(BirdChargeColor.teal)
                    .contentTransition(.numericText())
                    .accessibilityLabel("Threshold: \(Int(batteryThreshold)) percent")
            }

            Slider(value: $batteryThreshold, in: 1...95, step: 1)
                .tint(BirdChargeColor.orange)
                .accessibilityLabel("Battery threshold")
                .accessibilityValue("\(Int(batteryThreshold)) percent")

            HStack {
                Text("1%")
                Spacer()
                Text("95%")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 20))
    }

    private var alertOptions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("ALERT OPTIONS")
                .font(.caption.weight(.bold))
                .tracking(1.3)
                .foregroundStyle(BirdChargeColor.olive)
                .padding(.bottom, 4)

            Toggle("Vibration", isOn: $vibrationEnabled)
            Divider()
            Toggle("Sound notification", isOn: $soundEnabled)
        }
        .font(.body)
        .padding(.horizontal, 4)
    }

    private var deliveryLimitations: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(batteryReadingDescription)
            Text("Battery alerts are best effort. iOS controls background check timing, so alerts may be delayed and charging may not be detected immediately.")
            Text("Low-battery reminders repeat every 5 minutes. Expand or press and hold a notification to choose Stop reminder or Snooze reminder for 15 mins. Snoozing changes the reminder cadence to every 15 minutes until the battery rises above the threshold.")
            Text("Vibration follows your iPhone’s notification and haptics settings.")
            #if DEBUG
            #if targetEnvironment(simulator)
            Text("Background battery checks aren’t available in the Simulator. Use an iPhone to test them.")
            #endif
            Button("Send test notification") {
                Task {
                    do {
                        let sent = try await BatteryAlertService.shared.sendTestNotification()
                        if sent {
                            showTestNotificationConfirmation = true
                        } else {
                            showNotificationSettingsPrompt = true
                        }
                    } catch {
                        saveErrorMessage = error.localizedDescription
                        showSaveError = true
                    }
                }
            }
            .font(.footnote.weight(.semibold))
            #endif
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private var batteryReadingDescription: String {
        guard currentBatteryLevel >= 0 else {
            return "Current battery reading is unavailable. The iOS Simulator may not provide battery data."
        }
        return "Current battery: \(Int((Double(currentBatteryLevel) * 100).rounded()))%."
    }

    private func updateBatteryReading() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        currentBatteryLevel = UIDevice.current.batteryLevel
    }

    private var saveButton: some View {
        Button {
            Task {
                await BatteryAlertService.shared.saveSettings(
                    threshold: batteryThreshold,
                    vibration: vibrationEnabled,
                    sound: soundEnabled
                )

                do {
                    if vibrationEnabled || soundEnabled {
                        let authorized = try await BatteryAlertService.shared.requestNotificationAuthorization()
                        guard authorized else {
                            hasConfiguredAlert = true
                            BatteryAlertService.shared.refreshBackgroundSchedule()
                            notificationSettingsMessage = "Notifications are turned off for Bird Charge. Enable them in Settings to receive low-battery alerts."
                            showNotificationSettingsPrompt = true
                            return
                        }

                        if soundEnabled,
                           !(await BatteryAlertService.shared.notificationSoundsEnabled()) {
                            hasConfiguredAlert = true
                            BatteryAlertService.shared.refreshBackgroundSchedule()
                            notificationSettingsMessage = "Notification sounds are turned off for Bird Charge. Enable Sounds in Settings > Notifications > Bird Charge. Silent mode, Focus, or low volume can still mute alerts."
                            showNotificationSettingsPrompt = true
                            return
                        }
                    }

                    hasConfiguredAlert = true
                    BatteryAlertService.shared.refreshBackgroundSchedule()
                    _ = await BatteryAlertService.shared.checkBatteryLevel()
                    showSavedConfirmation = true
                } catch {
                    saveErrorMessage = error.localizedDescription
                    showSaveError = true
                }
            }
        } label: {
            Text(hasConfiguredAlert ? "Save changes" : "Finish setup")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundStyle(.white)
                .background(BirdChargeColor.teal, in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
    }
}
