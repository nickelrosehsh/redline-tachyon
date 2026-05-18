# Changelog

All notable changes to SpeedDemon are documented in this file.

## 1.1 [Unreleased]

### Added
- Created end-user manual page at `docs/speed-demon-manual.html`.
- Added repository `PRIVACY.md` with explicit no-data-collection statement.
- Added a dedicated landscape HUD view with 4-quadrant telemetry and lower acceleration/altitude/location strip.
- Added shared constants/helpers in `Sources/Models/UnitConversion.swift`, `Sources/Models/TimeConversion.swift`, `Sources/Models/TelemetryUIConstants.swift`, and `Sources/Models/HeadingFormatter.swift` for unit/time conversions, telemetry UI values, and heading formatting.

### Changed
- Bumped marketing version to `1.1`.
- Enforced single-active-trip behavior consistently when adding a new trip (existing running trip is auto-paused first).
- CarPlay app template now surfaces active trip metrics (`Distance`, `Speed`, `Duration`, `Avg Speed`) in the live data section.
- CarPlay template title now includes active trip name (`Speed Demon - <TripName>`) and updates as active trip changes.
- Auto-pause movement detection is now speed-threshold based with sustained confirmation, independent of accelerometer/motion flags.
- Auto-pause check scheduling now uses a dedicated repeating timer lifecycle in `ContentView` for reliable background/foreground redraw behavior.
- Heading now uses a 16-point compass map (`N`, `NNE`, `NE`, ... `NNW`) with hysteresis to reduce boundary flicker.
- Heading orientation handling now uses `CLLocationManager.headingOrientation` updates from device orientation.
- Main UI/HUD/CarPlay were refactored to use centralized constants instead of repeated numeric literals.

### Fixed
- Auto-pause now avoids false moving-state resets from GPS speed jitter by requiring both motion signal and speed threshold.
- Live Activity now updates on speed changes (not only distance deltas), so stopped state/zero speed is reflected promptly.
- Live Activity duplication/stale-card issue mitigated by reusing existing activity instances and ending duplicates.
- CarPlay displayed speed now zeroes when motion is still, aligning with in-app stop behavior.
- Auto-pause now handles stationary-start edge cases by seeding/falling back stationary timing from active session start time.
- Added targeted unit coverage for stationary-start auto-pause threshold behavior in `AutoPauseCoordinatorTests`.
- Heading now uses orientation-aware correction across main UI, HUD, and CarPlay so landscape mounting aligns direction-of-travel display.
- Live Activity speed payloads now use a centralized filtered display-speed value, improving consistency of stopped-state zeroing.
- Removed temporary `Stationary at: HH:mm:ss` debug telemetry after auto-pause field validation.

## 1.0 - 14/5/2026

### Added
- Settings `About` section now shows app version/build as `x.y.z` and includes a `Report an issue` link to the public support repository.
- Added repository `SECURITY.md` with guidance for reporting vulnerabilities privately and using public issues only for non-sensitive support/bugs.
- Live Activity payload now includes `durationSeconds` and `averageSpeedKmh` so richer status can be rendered across surfaces.

### Changed
- Live Activity title now includes the monitored trip name when available (`Speed Demon - <TripName>`).
- Live Activity main display now presents two metric columns:
  - Left: `Distance`, `Speed`
  - Right: `Duration`, `Avg Speed`
- Refactored Live Activity manager update/start APIs to use a single snapshot payload model to satisfy lint parameter limits.
- Enforced single-active-trip behavior: starting a trip now auto-pauses any other active trip first.

### Fixed
- Resolved split-file access and signature mismatch regressions introduced during recent refactors (Settings helpers, Live Activity call sites).
- Addressed recurring SwiftLint issues around type/file organization and body size by extracting view helpers and simplifying call contracts.
- Recovered Xcode Run/Profile/Archive capability by restoring the app target/product references in `SpeedDemon.xcodeproj/project.pbxproj` from known-good remote state.
