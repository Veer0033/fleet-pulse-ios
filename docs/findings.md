# Findings

Things I measured or got wrong while building this, with the evidence. Environment for all of them: Xcode 27.3
(Swift 6.4.4), iOS Simulator "iPhone 17 Pro" on iOS 26.5, macOS 26.6. I did not repeat them on a device or on the
iOS 27.0 runtime.

## 1. ATS did not block cleartext http to localhost, an IP address or a `.local` name

**What I expected.** From experience, `http://localhost` from an iOS app needs an App Transport Security
exception. The task asked for a narrow one for localhost, so I planned for it.

**What I measured.** I built a copy of the app with no `NSAppTransportSecurity` key at all and with the
base-URL validator switched off, installed it with a different bundle id, and pointed it at the mock server
with `xcrun simctl spawn booted defaults write <bundle id> baseURL <url>`:

| Base URL (no ATS keys in Info.plist) | Result |
|---|---|
| `http://localhost:8099` | devices loaded |
| `http://127.0.0.1:8099` | devices loaded |
| `http://<the Mac's LAN address>:8099` | devices loaded |
| `http://<the Mac's hostname>.local:8099` | devices loaded |
| `http://example.com` | blocked, `URLError.appTransportSecurityRequiresSecureConnection` (-1022); the app shows "iOS blocked an insecure (http) connection to this host." |
| `http://localhost:9` (nothing listening) | "Cannot reach the server", so the app was really using the saved URL |

Screenshots: [loaded](screenshots/findings/ats-http-localhost-without-exception-loads.png) (the status chips show
only their icons: that is finding 2), [blocked](screenshots/findings/ats-http-example-com-blocked.png).

**So.** On iOS 26.5, ATS exempts unqualified host names, IP literals and `.local` by default and only blocks
cleartext to fully qualified domains. The `localhost` entry in `NSExceptionDomains` is not needed to reach the
mock server. I kept it, because it states the intended policy in the plist and keeps working if a future OS
tightens the default, but the README says plainly that it is not what restricts traffic. What actually keeps
cleartext traffic to the local machine is `BaseURL.validate`, which `AppEnvironment.make` applies to the saved
value on every launch (so a hand-edited default cannot bypass the Settings screen). A skeptical reader should
not credit the plist entry with more than that.

Not verified: a physical device, and the iOS 27.0 runtime.

## 2. `Label` plus `.fixedSize()` lost its title inside a List row

The first version of the status chip was `Label(text, systemImage:)` with `.fixedSize()`, and the metric line
(temperature, battery, signal) used `Label`s. Inside a `List` row (a `NavigationLink`) the chips rendered as
tall capsules with the icon only and no text, growing with the length of the hidden text (OK short, OFFLINE
tallest). The metric labels were fine until I added `.fixedSize(horizontal: true, vertical: false)` to stop
"-71 dBm" wrapping; then their text vanished too and each row became roughly twice as tall.
[Screenshot of the second state](screenshots/findings/label-fixedsize-drops-title.png): chips already replaced,
metric text missing.

Replacing the `Label`s with `HStack { Image; Text }` plus `.fixedSize` fixed both. I saw it in two places, both
in list rows; I did not isolate it further (outside a List, with another label style), so I will not claim a
root cause.

## 3. English time strings contain U+202F, not a space

My first formatter tests compared `Formatters.time(...)` to `"10:00 AM"` and failed. The string is
`10:00` + U+202F (narrow no-break space) + `AM`, hex `31 30 3a 30 30 202f 41 4d`. Any assertion, snapshot or
log search typed with a normal space fails. The tests now either normalise it or assert the U+202F explicitly
(`englishTimesUseANarrowNoBreakSpaceBeforeTheMeridiem`). Related: `RelativeDateTimeFormatter` with
`unitsStyle = .abbreviated` gives "38m ago", not "38 min. ago", so VoiceOver text uses `.full`
("38 minutes ago") through a separate method.

## 4. `Date.ISO8601FormatStyle` is lenient where `ISO8601DateFormatter` is not

```
ISO8601DateFormatter [.withInternetDateTime]   "2026-12-22T10:00:00.123Z"  -> nil
Date.ISO8601FormatStyle()                      "2026-12-22T10:00:00.123Z"  -> 2026-12-22 10:00:00.123
Date.ISO8601FormatStyle()                      "2026-12-22T10:00:00+05:30" -> 2026-12-22 04:30:00 UTC
Date.ISO8601FormatStyle()                      "2026-12-22T10:00:00"       -> error (no offset)
```

The contract sends no fractional seconds, so the old formatter works for today's server and breaks the day a
backend serialises milliseconds. I first wrote four parse strategies to be safe. A mutation run (replace them
with a plain-UTC-only style) still passed all tests, which showed the extra three were dead code. The
code now has one style and the decoding tests pin the variants it must accept.

## 5. Swift Charts exposes one accessibility element per mark

With the chart descriptor attached, the accessibility tree still listed an element per data point, labelled
with bin ranges such as `22 Dec 2026 at 9:22:00 PM to 22 Dec 2026 at 9:27:00 PM` and values like `5.1, 2 Safe
minimums to Safe maximum`: the shaded band leaked into every element. After collapsing the chart with
`.accessibilityElement(children: .ignore)` plus an explicit label and value, the tree shows one element:
"Temperature chart, last 60 minutes", value "Temperature over the last hour, 12 readings from 9:23 PM to 10:18
PM. Lowest 5.0 degrees Celsius, highest 8.9 degrees Celsius. Latest 8.9 degrees Celsius, above the safe range of
2 to 8 degrees Celsius since 10:08 PM." I read both trees with the simulator's accessibility inspector; I did
not listen to it with VoiceOver, and I do not know whether the audio-graph rotor survives the collapse.

## 6. Smaller things

- **An accessibility identifier on a container replaces its children's.** `ContentUnavailableView` with
  `.accessibilityIdentifier("error-state")` hid the Retry button's own identifier from XCUITest (`retry-button
  did not appear`). Put the identifier on the label inside the container instead.
- **`defaults write` through `simctl spawn` did not override a value the app had already stored.** The app kept
  showing `http://localhost:8080` after `simctl spawn ... defaults write ... baseURL http://localhost:8099`
  had printed the new value back. A launch argument (`-baseURL http://localhost:8099`) lands in the argument
  domain, which always wins, and worked every time. The README uses that.
- **Contract fixtures disagree slightly.** `devices.json` gives dev-002 `latest.humidityPct` 47.5 while the
  last reading in `readings-dev-002.json` has 46.9; the readings file says `from` 09:00 but starts at 09:05.
  Neither affects the client, but a test that compared the two would fail. Reported, not changed (the
  contract is not mine to edit).
- **Package tests on the Mac host ran without any extra work** and found nothing platform-specific: the same
  package tests also pass inside `xcodebuild test` on the simulator. That was uneventful, and a good reason to
  keep the logic out of the app target.

## 7. `-destination 'name=iPhone 17 Pro'` failed with two runtimes installed

```
xcodebuild: error: Unable to find a device matching the provided destination specifier:
		{ platform:iOS Simulator, OS:latest, name:iPhone 17 Pro }
```

Both iOS 26.5 and 27.0 runtimes are installed here. `OS:latest` resolves to 27.0, which has no "iPhone 17 Pro"
(it has the iPhone 18 line; the iPhone 17 Pro exists only on 26.5), so a by-name destination fails even though the
device exists and is booted. `scripts/test.sh` therefore looks the device up with `xcrun simctl list devices
available` and passes `-destination id=<udid>`. Anyone copying a by-name destination into CI will hit this
whenever the runner image carries a newer runtime than the device list.
