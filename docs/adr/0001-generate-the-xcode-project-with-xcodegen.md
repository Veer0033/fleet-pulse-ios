# 1. Generate the Xcode project with XcodeGen, built from source

Status: accepted, 2026-12-22

## Context

The repository must open and build in Xcode from a fresh clone, and the project definition must be reviewable.
A hand-edited `project.pbxproj` is neither. Nothing may be installed system-wide and no prebuilt binary may be
downloaded.

Options considered:

| Option | Why not (or why) |
|---|---|
| Hand-written `.xcodeproj` using Xcode's folder-synchronised groups | Smaller than it used to be, but still no declarative spec: targets, settings and schemes live in a file humans do not review. |
| Swift package only (`.iOSApplication` product) | No UI-test target, no custom Info.plist keys such as the ATS entry, and `xcodebuild` support is thin. |
| Tuist | Does the job, but brings a manifest DSL, a cache and a much larger toolchain for a project with three targets. |
| **XcodeGen** | One YAML file (`project.yml`), generates the project and `Info.plist` deterministically. |

## Decision

Use XcodeGen 2.49.1. `scripts/regenerate-project.sh` clones the `2.49.1` tag into `.tools/` (git-ignored), checks
that the tag still resolves to the commit recorded in the script (`9a5e725b`), and builds it with
`swift build -c release`. The tag was confirmed to exist with `git ls-remote --tags` before use. SwiftPM resolves
XcodeGen's own dependencies from the `Package.resolved` that ships in that tag.

`project.yml`, the generated `FleetPulse.xcodeproj` and `App/Info.plist` are all committed. A reader (or CI) can
open the project without running anything; changing a setting means editing `project.yml` and regenerating.

## Consequences

- First regeneration needs network access and takes about a minute (measured: 42 s for the XcodeGen build on
  the development Mac, after dependency fetch); later runs reuse `.tools/`.
- The generated project is deterministic: regenerating from a clean clone produced no diff (checked, see the
  README "Results").
- The scheme includes the package's test target (`package: FleetPulseKit/FleetPulseKitTests`), so one
  `xcodebuild test` runs app, UI and package tests.
- XcodeGen is a single-maintainer open source project. If it stops tracking Xcode, the committed `.xcodeproj`
  still works and can be maintained by hand.
