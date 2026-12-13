# useful

An iPad app that locks you out of every app except the ones you choose, and by default turns off the internet, for a length of time you choose (15 minutes to 8 hours). To start a lock, hold the button down for a full five seconds. The lock lifts by itself when the time is up, and the internet comes back at the same moment. Ending it sooner means typing out a passage letter by letter (see Emergency unlock).

The idea comes from Brick, which is iPhone-only and unlocks with a tap on its NFC device. Apps can't use NFC on an iPad, so useful uses a timer instead.

## Pages

- **Lock** is the main page. Hold the button for five seconds to lock. Letting go early cancels. While locked, the page shows a countdown, the unlock time and an **Emergency Unlock…** button.
- **Schedule** sets how long a lock lasts, in 15-minute steps, with presets.
- **Allowed Apps** picks the apps that stay usable during a lock. Every other app is covered by the Screen Time block screen.
- **Settings** has two sections:
  - *While locked* has two switches:
    - *Block installing apps* (off by default).
    - *Turn off the internet* (on by default). See "Going offline" below.
  - *Screen Time* shows whether the app has Screen Time access.

You can't change the schedule, allowed apps or the *While locked* switches while a lock is running.

## Going offline

With *Turn off the internet* on, the lock and the internet cut-off start and stop together:

- **Starting.** The hold button turns the internet off first and waits until it is off, then blocks apps. Both get the same end time. If the internet can't be turned off, nothing is locked and the app says why. The first lock asks you to allow useful's VPN configuration, before the end time is set.
- **Ending on time.** The app lock and the internet cut-off each end themselves at that time, even if useful is closed.
- **Emergency unlock.** This ends both.

Allowed apps work offline only during a lock.

## Emergency unlock

Brick gives each device five emergency unbricks. useful has no limit on how many times you can end a lock early, but each time you must type out this passage exactly. It is the same passage Snorkle asks for to end its focus mode early:

> The only way to get rid of a temptation is to yield to it. Resist it, and your soul grows sick with longing for the things it has forbidden to itself, with desire for what its monstrous laws have made monstrous and unlawful.

It works the way it does in Snorkle. The passage is shown greyed out, and each letter turns solid as you type it. A wrong letter shows inverted, and you must delete back to it before going on. Only one character typed at the end, or the last character deleted, counts. Pasting, dropping text, dictation, predictive text, autocorrection and moving the cursor change nothing. **Unlock Now** is enabled only when the text matches, and the app checks the match again before lifting the lock. The rules live in `Useful/PassageTyping.swift`, which has no UIKit code. The text field that enforces them on screen is `Useful/Views/PassageTypingField.swift`.

The emergency unlock also turns the internet back on.

## Building and installing

You need:

- A Mac with Xcode 16 or later.
- An iPad on iPadOS 17 or later. Screen Time and VPN features need a real device.
- A paid Apple Developer Program membership. Free Personal Teams can't use the Family Controls capability.

Steps:

1. Open `Config/Signing.xcconfig`. Set `DEVELOPMENT_TEAM` to your Team ID and `USEFUL_BUNDLE_ID_PREFIX` to a reverse-DNS prefix you own, such as `com.yourname`.
2. Open `Useful.xcodeproj`. In **Signing & Capabilities**, check each of the three targets (Useful, UsefulMonitor, UsefulOffline). Xcode should register the capabilities from the entitlements files:
   - Family Controls (Useful and UsefulMonitor)
   - App Groups with `group.<prefix>.useful` (Useful and UsefulMonitor)
   - Network Extensions with Packet Tunnel (Useful and UsefulOffline)

   If Xcode reports a provisioning error, remove the capability and add it again with **+ Capability**.
3. Select your iPad as the run destination and run the **Useful** scheme.
4. In the app, tap **Allow Screen Time Access** and confirm with your passcode or Face ID / Touch ID.

Development builds can use Family Controls without Apple's approval. To distribute the app (TestFlight or App Store), you must request the Family Controls (Distribution) entitlement from Apple for each bundle ID: the app and both extensions.

## How it works

| Piece | What it does |
| --- | --- |
| `Useful/` | The SwiftUI app: a sidebar with the four pages. |
| `Shared/` | Code shared with the monitor extension. `Lock.swift` applies and lifts restrictions through a named `ManagedSettingsStore`. |
| `UsefulMonitor/` | A DeviceActivity monitor extension. When the lock's one-off schedule ends, iPadOS runs it, even if the app is closed, and it lifts the restrictions. |
| `UsefulOffline/` | A packet-tunnel extension that turns the internet off during a lock. |

- **Locking.** The app blocks apps with `shield.applicationCategories = .all(except: allowedApps)` and schedules a non-repeating `DeviceActivitySchedule` that ends at the unlock time. Apps that have Screen Time access are never blocked, so useful stays open and shows the countdown.
- **Unlocking.** The monitor extension lifts the restrictions at the end of the schedule. Apple's documentation says these callbacks run only when the device is in use. As a fallback, opening the app after the end time also lifts the lock.
- **Blocking installs.** This sets `application.denyAppInstallation` for the length of the lock.
- **Emergency unlock.** Once the passage matches, the app lifts the restrictions and stops the lock's schedule.
- **Turning the internet off.** iPadOS has no public API for turning Wi-Fi off. useful installs an on-device VPN that claims all IPv4, IPv6 and DNS routes and discards every packet, on Wi-Fi and cellular alike. The tunnel is given the lock's end time and shuts itself down then. Nothing is sent anywhere. Without an end time it refuses to start, so connecting it by hand in Settings does nothing.

## Limits of what iPadOS allows

These come from the platform, not from choices in this code.

- **The lock is not airtight.** Settings can't be blocked. Turning off useful's access under Settings › Screen Time ends the lock. Brick has comparable escape routes.
- **The internet cut-off can be switched off.** Turning the useful VPN off in Settings (VPN or General › VPN & Device Management) brings the internet back early. The app lock keeps running. Some Apple system traffic can bypass any VPN. Connections that were already open when the lock started may keep working until they close.
- **A stricter network block isn't available.** Apple's content-filter extension, which can't be bypassed this way, runs only on supervised devices or for child accounts under Family Sharing. useful authorizes as an individual, so it can't use one.
- **Whole categories can't be allowed.** The Screen Time policy can only exempt individual apps. If you select a category in the picker, useful shows a note and allows nothing from it.
- **A lock lasts at least 15 minutes.** DeviceActivity won't schedule a shorter interval.
- **Reported Screen Time bugs.** Some developers report two problems. First, apps in the allowed list still showing a generic "Restricted" screen, especially when another Screen Time app is also installed. Second, the install and removal blocks staying on after being turned off. If you hit either, report it to Apple with Feedback Assistant.

## Status

The project and source files were written without access to a Mac. Nothing has been compiled against the iPadOS SDK or run on an iPad yet. The non-UI code was type-checked against stand-ins for Apple's frameworks, built from Apple's documented signatures. The passage-typing rules were compiled and tested with Swift on Linux. Expect to fix small compile errors on the first build.

Check these on a device: typing the passage with the on-screen keyboard and a hardware keyboard, and that dictation, Apple Pencil handwriting (Scribble) and keyboard suggestions add nothing.

## Changing the project

`Useful.xcodeproj` is generated by `scripts/generate_project.rb`. Run it again after you add or remove source files:

```sh
gem install xcodeproj
ruby scripts/generate_project.rb
```

Signing settings live in `Config/Signing.xcconfig`, so regenerating the project doesn't overwrite them.

## References

- [Configuring Family Controls](https://developer.apple.com/documentation/xcode/configuring-family-controls)
- [AuthorizationCenter.authorizationStatus](https://developer.apple.com/documentation/familycontrols/authorizationcenter/authorizationstatus)
- [ShieldSettings.ActivityCategoryPolicy](https://developer.apple.com/documentation/managedsettings/shieldsettings/activitycategorypolicy)
- [ApplicationSettings](https://developer.apple.com/documentation/managedsettings/applicationsettings)
- [DeviceActivityCenter](https://developer.apple.com/documentation/deviceactivity/deviceactivitycenter)
- [TN3134: Network Extension provider deployment](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment)
- Forum report: [`.all(except:)` still shields allowed apps](https://developer.apple.com/forums/thread/766766)
- Forum report: [install and removal blocks stuck on](https://developer.apple.com/forums/thread/818905)
- Forum answer: [authorized apps are exempt from their own shields](https://developer.apple.com/forums/thread/783310)
