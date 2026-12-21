# Bird Charge

Bird Charge is a native SwiftUI iPhone app starter for configuring a low-battery threshold and alert preferences.

## Open the project

Open `BirdCharge.xcodeproj` in Xcode and run the **BirdCharge** scheme on an iPhone simulator or device.

## Current scope

- The threshold slider is constrained to 1%-95% and moves in 1% increments.
- Threshold and alert choices are saved locally on the device.
- The bird image is included as the in-app logo asset.
- Background battery checks use `BGAppRefreshTask` when iOS grants runtime, and low-battery notifications are delivered locally.
- Battery alerts are best effort. iOS controls background refresh timing, so an alert may be delayed or may not arrive exactly when the battery reaches the threshold.
- Alert text reports the battery level at the time Bird Charge checked; iOS may deliver a background notification later.
- Low-battery reminders repeat every 5 minutes. The notification's **Snooze reminder for 15 mins** action changes the cadence to every 15 minutes; **Stop reminder** cancels reminders for the current low-battery cycle. Charging above the threshold re-arms alerts when the app next checks the battery.
- Notification vibration follows the iPhone's notification and haptics settings.
- Notification sound also depends on Bird Charge's Sounds setting in iOS, device volume, Silent mode, and Focus settings.

The app requests notification permission when the user saves alert settings. Enable Background App Refresh for Bird Charge and allow notifications in iOS Settings for best-effort alerts.

The bundle identifier is a placeholder (`com.example.BirdCharge`) and must be replaced with one registered to the developer account before App Store distribution.
