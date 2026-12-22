# 2. A UI-free local package, `@Observable` view models, iOS 26 as the floor

Status: accepted, 2026-12-22

## Context

The brief asks for data, domain and UI layers, unidirectional state, dependency injection and a fake data source,
with tests that do not need a server or a simulator where possible.

## Decision

**Layers.** `Packages/FleetPulseKit` holds everything that is not a SwiftUI view: contract models, the
`APIClient` protocol and its `URLSession` implementation, the repository, the view models, formatters and
presentation mappings, and the fake repository. The app target holds only views, the Settings screen and launch
wiring. The package imports Foundation and Observation, never SwiftUI or UIKit.
Result: `swift test --package-path Packages/FleetPulseKit` runs the 87 package tests on the Mac host, no
simulator. (That works because the package declares `.macOS(.v26)` next to `.iOS(.v26)`.)

**State.** Each screen has one `@MainActor @Observable` view model. A small generic `Resource<Value>` owns the
loading/loaded/failed rules once: stale-while-revalidate, "newest load wins", cancellation is not an error. The
detail screen has two independent resources, so a slow insight never holds the chart back. Views read state and
call `load()`; nothing writes state back into a view model from a view. Auto refresh is a loop in the view
model, driven by `.task`, so SwiftUI cancels it when the screen is covered.

**Injection.** Initialisers take a `FleetRepository`. The app builds one per base URL; previews, unit tests and
the UI tests pass `FakeFleetRepository` (launch argument `-fakeData`). No container library.

**No Combine.** `async`/`await` and `Observation` cover every case here. There is no stream that needs operators.

**No third-party dependencies.** Swift Charts, Observation and Swift Testing ship with the SDK.

**Swift 6 language mode, strict concurrency "complete"**, in both package and app. The app target defaults to
main-actor isolation; the package does not, and marks its view models `@MainActor` explicitly.

**Minimum iOS 26.0.** `xcrun simctl list runtimes` on the build machine showed iOS 26.5 and 27.0 only. In a
scratch copy with the package and project floors set to iOS 17 / macOS 14 the code still compiled (the
availability checks passed), so the floor could go lower. A floor I cannot run is a floor I cannot claim. 26.0 is the lowest major version that was
actually run (26.5), and it gives the current design language without extra code. The app was not run on the
27.0 runtime.

## Consequences

- Cheap, fast view-model tests; the cost is a second module boundary (`public` on everything the app uses).
- Moving to a lower iOS floor means installing an older runtime, changing three numbers and rerunning the tests.
- `Resource` is generic code that must stay small. If it grows retries or caching, it should be revisited.
