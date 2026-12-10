# OffGrid

**Less scrolling. More living.** OffGrid is a native iPhone app that uses Apple Screen Time to shield selected distractions. It runs on-device and keeps independently configured focus profiles, recurring schedules, timed sessions, and personal focus history.

## Build and sign

Use Xcode 16 or later on macOS with an iPhone running iOS 16 or later. Use a development team enrolled in the Apple Developer Program for Family Controls.

1. Open the repository’s OFFGRID.xcodeproj and select the **OFFGRID** scheme.
2. In **Signing & Capabilities**, select the same **Team** and enable automatic signing for **OFFGRID**, **OffGridMonitor**, **OffGridShieldAppearance**, **OffGridShieldActions**, and **OffGridUsageReport**.
3. The project preserves the original bundle ID, com.wahwaeknoor.dumbiphone. If another team owns that ID, change the project-level **OFFGRID_BUNDLE_ID** in both configurations. Each extension has a suffix derived from the base ID.
4. Register the app group **group.com.wahwaeknoor.dumbiphone** in Certificates, Identifiers & Profiles. If you changed the base ID, use group. followed by your new ID. Assign it to **OFFGRID**, **OffGridMonitor**, and **OffGridShieldActions**. **OFFGRID_APP_GROUP** derives the value used by their entitlements and configuration.
5. Verify **Family Controls** is enabled on all five identifiers. If Xcode’s capability list omits it or signing reports a missing entitlement, verify your selected team and enable Family Controls on each explicit App ID in Certificates, Identifiers & Profiles. Regenerate the affected profiles if signing manually, or let Xcode update them with automatic signing.
6. Connect your iPhone, enable Developer Mode if prompted, select it as the run destination, and choose **Run**.

Simulator and unsigned iPhone builds check compilation and embedding. Apple’s installed-app picker, authorization, shield actions, and background callbacks need a signed device build. TestFlight and App Store builds require Apple’s Family Controls distribution approval for the app and each Screen Time extension.

[Configure Family Controls](https://developer.apple.com/documentation/xcode/configuring-family-controls) · [Family Controls entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.family-controls)

## Use OffGrid

- Enable Screen Time during onboarding or in **Settings**. Add individual essential apps and websites that you rely on, especially communication, medical, and authentication services. Essentials are exceptions to both individual and category shields.
- In **Modes**, edit Dumb Phone, Study, Work, or Sleep, or create your own. Choose distractions with Apple’s picker. Tap **Save** in the picker and again in the mode editor. **Cancel** discards draft changes.
- Choose a mode and duration in **Focus** to start a timed session. A strict timed session asks you to pause for 30 seconds before ending it early. **Release all OffGrid shields** ends the session and pauses schedules immediately, including during strict mode. Use **Resume schedules** when ready.
- Set start days and start/end times for a recurring mode. An overnight window belongs to the day it starts. Simultaneous modes combine their block lists. Schedule changes follow Apple’s Device Activity callbacks when the device is used.
- On an individually blocked app or website, tap **Request 5 minutes**. Open OffGrid and review the request to allow that item temporarily. Category shields give you directions to emergency release in OffGrid. Requests expire after ten minutes and only one five-minute unlock can run at a time.
- **Progress** shows timed focus history, a weekly goal, and a streak. Apple’s report extension renders available iPhone usage for today and the last seven days. Recurring schedule hours and estimated time saved are excluded from timed focus totals.
- In **Settings**, choose a theme, opt into timed-session completion alerts, and configure text shortcuts for the Focus tab. Create the actions in Apple Shortcuts, then enter their exact names in OffGrid. [Run shortcuts from a URL](https://support.apple.com/guide/shortcuts/run-a-shortcut-from-a-url-apd624386f42/ios)

If you used the prototype, OffGrid transfers individually selected apps and websites from your old keep list into essentials. Select distractions for each new profile to begin shielding. The upgrade clears the prototype’s broad allow-list shields.

## iPhone verification

1. On a fresh install, authorize Screen Time and open a mode’s picker. Confirm an installed, nonessential test app appears. Select it, tap **Cancel**, and reopen to verify the draft was discarded. Select it again and save both screens.
2. Start a timed session. Confirm the test app gets an OffGrid shield and an essential app still opens. Repeat with a blocked category containing an explicitly exempt essential app.
3. From the shield, request five minutes and approve in OffGrid. Confirm only the requested item opens, then check it is shielded again after expiry with OffGrid in the background.
4. Test a short timed session and a recurring window at least 15 minutes long, including a window that crosses midnight. Background OffGrid, use the device across the boundaries, and check shields activate and clear. Confirm the completed timed session appears exactly once.
5. End a strict session after the reflection delay, then verify that emergency release also works immediately during a strict session. Resume schedules, revoke Screen Time access in iOS Settings, and confirm shields are lifted.
6. Open **Progress** after generating normal app usage. Check Apple’s report renders and the app’s focus totals and weekly goal update. Try larger Dynamic Type and VoiceOver on the main controls.

## Project and privacy

- **OFFGRID** contains SwiftUI screens, focus models, assets, and the main app controller.
- **Shared** contains shared persistence, shield policy, schedule evaluation, and report identifiers.
- **Extensions** contains the Device Activity Monitor, Device Activity Report, Shield Appearance, and Shield Actions targets.
- **Tests** checks the recurring time-window logic. CI also builds the app and all extensions for Simulator and for iPhone without signing.

Apple’s picker supplies opaque app and website tokens. The app and shield-related extensions use a local App Group container to share selections, session state, and unlock requests. The usage report displays data within Apple’s report extension. OffGrid uses no account, server, tracker, or advertising SDK.
