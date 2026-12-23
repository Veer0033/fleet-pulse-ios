# Fleet Pulse for iOS

A native SwiftUI client for Fleet Pulse: a device list with status chips, a 60-minute temperature chart drawn against the 2 to 8 degrees C safe band, and an insight card that says whether an AI model or fixed rules wrote it.

<table>
  <tr>
    <td><img src="docs/screenshots/devices-light.png" width="190" alt="Devices screen, light mode: four devices with OK, WARN and OFFLINE chips"></td>
    <td><img src="docs/screenshots/detail-light.png" width="190" alt="Device detail, light mode: current values and the temperature chart with the shaded safe band"></td>
    <td><img src="docs/screenshots/detail-insight-ai-light.png" width="190" alt="Insight card with the AI source badge, anomalies and recommended actions"></td>
    <td><img src="docs/screenshots/devices-dark.png" width="190" alt="Devices screen, dark mode"></td>
    <td><img src="docs/screenshots/detail-dark.png" width="190" alt="Device detail, dark mode"></td>
  </tr>
</table>

Screenshots are from an iPhone 17 Pro simulator (iOS 26.5). All but the third come from the app talking to the mock API over HTTP; the third uses the app's built-in fake data because the mock server only produces rules-written insights, and shows the "AI" badge. More in [`docs/screenshots/`](docs/screenshots): the same screens in the other appearance, Settings in both, and both screens at an accessibility text size.

## Why it exists

Fleet Pulse is one small product, a monitor for a fleet of simulated cold-chain sensors, built on several stacks against one API contract. This repository is the native iOS client. It is here to show how I structure a SwiftUI app: logic that can be tested without a simulator, current concurrency and observation APIs, accessibility treated as a feature, and claims that are backed by something I ran. All data is simulated. There is no real device, vendor or customer data in it.

## What it does

- **Devices.** One row per device: name, location, a status chip (OK, WARN, OFFLINE: icon, text and colour together), latest temperature, battery and signal. Pull to refresh. Refreshes itself every 30 seconds from a `.task`, so SwiftUI cancels the loop when the screen goes away (the cancellation is unit tested; I did not observe it in the running app).
- **Device detail.** Current values, a line chart of the last 60 minutes with the 2 to 8 degrees C band shaded and out-of-range readings marked with a different shape, and an insight card: summary, severity, anomalies, recommended actions, and a source badge ("AI" when the server says `claude`, "Rules" when it says `rules`). The chart and the insight load, fail and retry independently, so a slow insight never blocks the chart.
- **Settings.** The server address, validated as you type, saved on Save, with Reset to default. Stored in `UserDefaults` through `@AppStorage`. Changing it restarts the screens against the new server.
- **States.** Every screen has loading, empty and error states with a retry. If a refresh fails while data is on screen, the data stays and a banner says so.
- **Accessibility and display.** Dark mode; Dynamic Type including the accessibility sizes (rows and tiles restack); one spoken sentence per device row; the chart is a single VoiceOver element that reads a generated summary, plus an `AXChartDescriptor`; status colours checked for 4.5:1 contrast in a test. Times use the phone's local time zone and locale.

Launch arguments, for tests and screenshots: `-fakeData <sample|empty|failFirstLoad|slowInsight|refreshFails>` runs the real app on in-memory data, `-baseURL <url>` overrides the saved server address for that launch, `-resetSettings` forgets it, `-refreshIntervalSeconds <n>` changes the 30 s period.

## Architecture and key decisions

```
App/  (SwiftUI views, Settings, launch wiring)
  DevicesView, DeviceDetailView, TemperatureChartView, SettingsView
        | reads state, calls load()
        v
Packages/FleetPulseKit  (no SwiftUI, builds and tests on macOS)
  @Observable view models: DevicesViewModel, DeviceDetailViewModel
  Resource<Value>                 loading / loaded / failed / refresh-failed rules, once
  Presentation: Formatters, StatusPresentation, TemperatureSeries, DeviceRowPresentation, BaseURL
        | FleetRepository (protocol)
        +-- RemoteFleetRepository -> APIClient (protocol) -> URLSessionAPIClient -> HTTPTransport (URLSession)
        +-- FakeFleetRepository   previews, unit tests, UI tests (-fakeData)
```

- [ADR 1: generate the Xcode project with XcodeGen, built from source](docs/adr/0001-generate-the-xcode-project-with-xcodegen.md)
- [ADR 2: UI-free package, `@Observable` view models, iOS 26 as the floor](docs/adr/0002-ui-free-package-and-observable-state.md)
- [ADR 3: Swift Charts for the temperature chart](docs/adr/0003-swift-charts-for-the-temperature-chart.md)
- [`docs/findings.md`](docs/findings.md): things that surprised me, with evidence.

**Language and concurrency.** Swift 6 language mode with strict concurrency "complete" in the package and the app. `async`/`await` throughout, no Combine, no third-party dependencies.

**Minimum iOS 26.0.** Only the iOS 26.5 and 27.0 simulator runtimes were installed, so 26.0 is the lowest major version I could run. A scratch build with the floors set to iOS 17 / macOS 14 compiled, so the floor could go lower, but I did not run on anything older than 26.5 and the app was not run on 27.0 either.

**Contract.** `api/openapi.yaml` and `api/fixtures/` are copies of contract version 1.0.0 from the Fleet Pulse contract (see [`api/README.md`](api/README.md)). Decoding tests use those fixtures, never the network. Dates decode with or without fractional seconds and with numeric offsets. `application/problem+json` errors become a typed `FleetError.problem`; every other failure (no connection, timeout, bad status, wrong shape) is also a `FleetError` case with a user-facing message.

**Security notes.**
- No secrets, tokens or personal data in the source; none are needed. No third-party code at run time.
- Cleartext http is accepted only for `localhost`, `127.0.0.1` and `[::1]`; anything else must be https. This is enforced in `BaseURL.validate`, which runs in the Settings screen and again when the app builds its client from the saved value, so a hand-edited default is rejected too (tested).
- `Info.plist` has one App Transport Security entry: `NSExceptionDomains` for `localhost` with `NSExceptionAllowsInsecureHTTPLoads`, `NSIncludesSubdomains` false. There is no `NSAllowsArbitraryLoads` and no `NSAllowsLocalNetworking`. I measured that iOS 26.5 does not actually need this entry: with no ATS keys at all, http to localhost, 127.0.0.1, a LAN address and a `.local` name all loaded, and only http to a fully qualified domain was blocked ([finding 1](docs/findings.md)). I kept the entry so that the intended policy is explicit and narrow in the plist, but it is the validator, not ATS, that limits cleartext to the local machine.
- Device ids are checked against the contract's `dev-NNN` pattern and the readings window against 1 to 1440 before any request is built.
- The URL session is ephemeral: no disk cache, no cookies.

## Results

Machine: Apple M5 Pro, 24 GB, macOS 26.6.2, Xcode 27.3 (27C47), Swift 6.4.4, iPhone 17 Pro simulator on iOS 26.5. Other builds were running on the same Mac at the time, so timings are indicative. Everything below was run from a fresh `git clone` of this repository.

| What | Result | Command |
|---|---|---|
| Package tests, Mac host, no simulator | 88 tests passed | `swift test --package-path Packages/FleetPulseKit` (10 s wall including the build) |
| All tests on the simulator | 111 passed, 0 failed: 88 package, 15 app unit, 8 UI | `scripts/test.sh` (2 min 5 s wall including the build) |
| Clean Debug build | 11 s wall | `xcodebuild build ... -derivedDataPath build` with an empty DerivedData folder (the system module cache was warm) |
| Compiler warnings | none from the project (one `appintentsmetadataprocessor` note about AppIntents.framework) | same build |
| App size, Release, simulator, arm64, unsigned | 1.7 MB bundle, 1.5 MB executable | `xcodebuild build -configuration Release`, `du -sk` on the `.app` |
| Project regeneration from a fresh clone | 54 s including cloning and building XcodeGen; no diff against the committed project | `scripts/regenerate-project.sh`, then `git diff --exit-code` |
| Source size | 2,370 lines of Swift (app 1,068, package 1,302); tests 1,341 lines | `find App Packages/FleetPulseKit/Sources -name '*.swift' \| xargs cat \| wc -l` |

The tests, in short:
- Package (88): decoding of every vendored fixture, date variants, problem+json, URL building and validation, error mapping, repository normalisation, the `Resource` state rules, both view models (including "chart is drawn while the insight is still pending" with a gated fake, and the auto-refresh loop driven by a scripted sleeper), formatters (two locales, three time zones), status and badge mapping, the temperature series maths, base URL validation, the fake repository.
- App unit (15): launch-argument parsing, environment wiring (a bad saved URL yields an error repository, not a crash), the chart accessibility descriptor, WCAG contrast of every status colour in light and dark.
- UI (8, XCUITest, real app, no server): list to detail to settings walk; Rules badge; error state then Retry; empty state; slow insight not blocking the chart; settings saved and surviving a relaunch; auto refresh; pull to refresh with a failed refresh keeping the list.

Tests I saw fail when I broke the behaviour (each change reverted afterwards): WARN chip given the OK icon; a failed refresh replacing the list; auto-refresh loop that never reloads (unit test and UI test); excursion detection inverted; validator accepting cleartext to any host; date parser rejecting fractional seconds (crashed the test helper); caution colour lightened (contrast test); insight card never rendered (UI test); pull to refresh removed (UI test). I did not break every test individually.

CI: `.github/workflows/ci.yml` exists and has never run. CI has not run yet.

## Run it

Prerequisites: macOS 26 or later; Xcode 26 or later with an iOS 26 simulator runtime (built and tested with Xcode 27.3 and iOS 26.5); `git`. To see live data you also need Node (I used 26.3.0) to run the mock server from the Fleet Pulse contract repository (`node tools/mock-server.mjs 8099`, run from that repository). Without it, use `-fakeData sample`. No other installs.

```sh
git clone https://github.com/Veer0033/fleet-pulse-ios.git && cd fleet-pulse-ios

# Logic tests on the Mac, no simulator
swift test --package-path Packages/FleetPulseKit

# Everything: package tests, then app, UI and package tests on an iPhone 17 Pro simulator
scripts/test.sh                       # SIMULATOR_NAME="iPhone 17" or SIMULATOR_UDID=... to choose another

# Build, install and launch on a simulator
UDID=$(xcrun simctl list devices available | grep -E "^ +iPhone 17 Pro \(" | tail -1 | grep -Eo '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}')
xcrun simctl boot "$UDID" 2>/dev/null || true
xcodebuild build -project FleetPulse.xcodeproj -scheme FleetPulse -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build
xcrun simctl install "$UDID" build/Build/Products/Debug-iphonesimulator/FleetPulse.app
xcrun simctl launch "$UDID" io.github.veer0033.fleetpulse -fakeData sample                    # in-memory data, no server
xcrun simctl launch "$UDID" io.github.veer0033.fleetpulse -baseURL http://localhost:8099      # the mock server
```

Or `open FleetPulse.xcodeproj` and run the `FleetPulse` scheme. Simulator builds need no signing team. The default server address is `http://localhost:8080` (the real backend); change it in Settings, or with `-baseURL` for one launch. (Writing the key with `simctl spawn ... defaults write` did not override a value the app had already stored, see finding 6.)

To change the project definition, edit `project.yml` and run `scripts/regenerate-project.sh`. The first run clones XcodeGen at tag 2.49.1 and builds it with SwiftPM into `.tools/` (about a minute, needs network); nothing is installed system-wide.

On a physical device you would need a signing team, and the server must be https or the Mac's address must be added to `BaseURL.cleartextHosts`. I did not run on a device.

## Built with AI

I used Claude Code to draft most of this code, the tests and the documents, working from the contract and a written brief. What I checked by running: package and app tests (counts above), the app on a simulator against the mock server in light and dark mode and at an accessibility text size, the accessibility tree of the detail screen through the simulator's inspector, and a fresh clone built and tested end to end. I read the screenshots myself to confirm the chart, the chips and the source badge actually render.

Misses it made that running caught:
- It planned the App Transport Security exception as the thing that limits cleartext traffic. A build with no ATS keys showed that iOS 26.5 allows http to localhost, a LAN address and `.local` anyway. The restriction now lives in tested code (`BaseURL.validate`) and the plist entry is documented as optional ([finding 1](docs/findings.md)).
- The first status chips and metric labels used `Label` with `.fixedSize()` and rendered as bare icons in the list; found in the first screenshot ([finding 2](docs/findings.md)).
- The first fake insight said the excursion started 10 minutes ago while the chart showed 15; found by comparing the two on screen.

The owner has not yet read this code line by line.

## Limitations and what I would do next

- Run on one simulator (iPhone 17 Pro, iOS 26.5), iPhone only. Not run on a device, on iOS 27.0, on iPad, or in landscape.
- CI has never run. The runner label (`macos-26`) and the Xcode version (27.3) in the workflow are what I used locally and were not checked against GitHub's runner images.
- VoiceOver was not used. The chart's audio graph (`AXChartDescriptor`) is unit tested for its content but not exercised; only the single chart element's label and value were read from the accessibility tree.
- English only: strings are literals, not localised. Numbers and times do follow the locale.
- The decoder is strict about the contract's enums (status, severity, source, anomaly kind). A new value on the server makes that response fail to decode instead of degrading; a forward-compatible `unknown` case would be the next change.
- A device that reports `latest: null` shows "No reading", but there is no fixture for it in the contract; the case is covered by a hand-written test only.
- No ingest, no history beyond the last hour, no notifications, no charts for humidity, battery or signal. The status chip is whatever the server says; the client does not recompute it.
- Next: snapshot tests for the views, a localisation pass, a real-device run against the real backend over https, and VoiceOver testing with the audio graph.

## License

MIT. See [LICENSE](LICENSE).
