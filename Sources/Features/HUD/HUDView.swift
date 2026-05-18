//==============================================================
//  File: HUDView.swift
//  Project: Speed Demon
//
//  Created by Craig Little on 15/05/2026
//  © 2026 Craig Little. All rights reserved.
//
//  Version: 1.1.94
//  Last Modified: 15/05/2026
//  Maintainer: Craig Little
//
//  Description:
//    Displays a dedicated landscape-only HUD with primary driving telemetry and active trip status.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 15/05/2026 Add dedicated HUD screen with fixed landscape layout and 4-quadrant telemetry.
//  Craig Little 15/05/2026 Replace private background-style usage and deprecated rotation API in HUD orientation lock handling.
//  Craig Little 15/05/2026 Restore portrait unlock on HUD close, top-align HUD quadrants, inline unit labels, and prevent lower strip
//  overlap on compact iPhone layouts.
//  Craig Little 15/05/2026 Make lower-strip height content-driven so altitude/location remain visible on iPhone HUD.
//  Craig Little 15/05/2026 Use orientation-adjusted heading so HUD heading matches direction of travel in landscape mounting.
//  Craig Little 15/05/2026 Add explicit MARK sectioning and inline type/function comments for HUD maintainability.
//  Craig Little 15/05/2026 Replace repeated conversion and telemetry literals with shared constants for readability.
//  Craig Little 15/05/2026 Render heading cardinal text via stabilized 16-point hysteresis output from LocationManager.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//
import SwiftUI
import UIKit

/// Applies temporary orientation locking while the HUD screen is visible.
private struct LandscapeOrientationLock: ViewModifier {
  /// Applies landscape lock on appear and restores default app orientation on disappear.
  func body(content: Content) -> some View {
    content
      .onAppear {
        updateOrientation(lock: .landscape, requested: .landscapeRight)
      }
      .onDisappear {
        updateOrientation(lock: .allButUpsideDown, requested: .portrait)
      }
  }

  private func updateOrientation(lock: UIInterfaceOrientationMask, requested: UIInterfaceOrientationMask) {
    SpeedDemonAppDelegate.orientationLock = lock

    guard let windowScene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first(where: { $0.activationState == .foregroundActive })
    else {
      return
    }

    windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: requested))
    windowScene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
  }
}

/// Dedicated driving HUD with large telemetry readouts for in-vehicle viewing.
struct HUDView: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var locationManager = LocationManager.shared
  @ObservedObject var tripStore = TripStore.shared
  let useImperialUnits: Bool
  let accelerationMps2: Double

  // MARK: - Body

  var body: some View {
    ZStack {
      VStack(spacing: GlassTheme.Spacing.medium) {
        upperGrid
          .frame(maxWidth: .infinity, maxHeight: .infinity)

        lowerStrip
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .layoutPriority(1)
      }
      .padding(GlassTheme.Spacing.large)
    }
    .glassBackground()
    .toolbar {
      ToolbarItem(placement: .navigationBarLeading) {
        Button("Close") {
          dismiss()
        }
      }
    }
    .navigationBarTitleDisplayMode(.inline)
    .modifier(LandscapeOrientationLock())
  }

  // MARK: - Layout Sections

  /// Upper 2x2 telemetry grid (Speed, Heading, Trip Distance, Trip Timer).
  private var upperGrid: some View {
    GeometryReader { proxy in
      let cellHeight = max(100, (proxy.size.height - GlassTheme.Spacing.medium) / 2)

      VStack(spacing: GlassTheme.Spacing.medium) {
        HStack(spacing: GlassTheme.Spacing.medium) {
          hudCell(title: "Speed", value: speedDisplayText)
          hudCell(title: "Heading", value: headingDisplayText)
        }
        .frame(height: cellHeight)

        HStack(spacing: GlassTheme.Spacing.medium) {
          hudCell(title: "Trip Distance", value: activeTripDistanceDisplayText)
          hudCell(title: "Trip Timer", value: activeTripDurationText)
        }
        .frame(height: cellHeight)
      }
    }
  }

  /// Lower strip with acceleration bar and supporting altitude/location line.
  private var lowerStrip: some View {
    VStack(alignment: .leading, spacing: GlassTheme.Spacing.small) {
      VStack(alignment: .leading, spacing: GlassTheme.Spacing.xSmall) {
        HStack {
          Text("Acceleration")
            .font(.footnote.weight(.medium))
            .foregroundStyle(GlassTheme.secondaryText)
          Spacer()
          Text(String(format: "%.2f m/s²", accelerationMps2))
            .font(.footnote.monospacedDigit())
            .foregroundStyle(GlassTheme.primaryText)
        }

        GeometryReader { geo in
          let width = geo.size.width
          let mid = width / 2
          let maxMagnitude = TelemetryUIConstants.accelerationVisualMaxMps2
          let fraction = max(-1.0, min(1.0, accelerationMps2 / maxMagnitude))
          let barWidth = abs(fraction) * mid

          ZStack {
            RoundedRectangle(cornerRadius: TelemetryUIConstants.accelerationBarCornerRadius, style: .continuous)
              .fill(GlassTheme.backgroundStart.opacity(0.25))

            Rectangle()
              .fill(GlassTheme.secondaryText.opacity(0.6))
              .frame(width: 1)

            RoundedRectangle(cornerRadius: TelemetryUIConstants.accelerationBarCornerRadius, style: .continuous)
              .fill(fraction >= 0 ? Color.green.opacity(0.7) : Color.red.opacity(0.7))
              .frame(width: max(TelemetryUIConstants.accelerationBarMinFillWidth, barWidth), height: geo.size.height)
              .offset(x: fraction * mid)
              .animation(.easeOut(duration: 0.25), value: accelerationMps2)
          }
        }
        .frame(height: TelemetryUIConstants.accelerationBarHeight)
      }

      HStack {
        Text(altitudeText)
          .font(.footnote)
          .foregroundStyle(GlassTheme.secondaryText)
          .lineLimit(1)
        Spacer()
        Text(locationManager.currentPlaceSummary)
          .font(.footnote)
          .foregroundStyle(GlassTheme.secondaryText)
          .lineLimit(1)
      }
    }
    .glassCard()
  }

  // MARK: - Display Values

  /// Current speed text rendered with unit on the same line.
  private var speedDisplayText: String {
    let value = useImperialUnits ? locationManager.speedKmh * UnitConversion.milesPerKilometer : locationManager.speedKmh
    let unit = useImperialUnits ? "mph" : "km/h"
    return String(format: "%.0f %@", value, unit)
  }

  /// Current heading text rendered as degrees plus cardinal direction.
  private var headingDisplayText: String {
    let normalized = locationManager.adjustedHeadingDegrees
    return "\(Int(normalized.rounded()))° \(locationManager.headingCardinalDirection)"
  }

  /// Currently active running trip, if any.
  private var activeTrip: Trip? {
    tripStore.trips.first(where: \.isRunning)
  }

  /// Active trip distance rendered inline with units.
  private var activeTripDistanceDisplayText: String {
    guard let activeTrip else {
      return ""
    }

    let km = activeTrip.distanceMeters / UnitConversion.metersPerKilometer
    let displayValue = useImperialUnits ? km * UnitConversion.milesPerKilometer : km
    let unit = useImperialUnits ? "mi" : "km"
    return String(format: "%.3f %@", displayValue, unit)
  }

  /// Active trip elapsed time formatted as `hh:mm:ss`.
  private var activeTripDurationText: String {
    guard let activeTrip else {
      return ""
    }

    let totalSeconds = Int(activeTrip.sessions.reduce(0.0) { $0 + $1.duration }.rounded())
    let hours = Int(Double(totalSeconds) / TimeConversion.secondsPerHour)
    let minutes = Int((Double(totalSeconds).truncatingRemainder(dividingBy: TimeConversion.secondsPerHour)) / TimeConversion
      .secondsPerMinute)
    let seconds = Int(Double(totalSeconds).truncatingRemainder(dividingBy: TimeConversion.secondsPerMinute))
    return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
  }

  /// Altitude text with currently selected measurement units.
  private var altitudeText: String {
    let value = useImperialUnits ? locationManager.altitudeMeters * UnitConversion.feetPerMeter : locationManager.altitudeMeters
    let unit = useImperialUnits ? "ft" : "m"
    return String(format: "Alt: %.0f %@", value, unit)
  }

  // MARK: - Reusable Components

  /// Reusable top-aligned telemetry quadrant used by the upper HUD grid.
  private func hudCell(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: GlassTheme.Spacing.xSmall) {
      Text(title)
        .font(.headline)
        .foregroundStyle(GlassTheme.secondaryText)
      Text(value)
        .font(.system(size: 48, weight: .bold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(GlassTheme.primaryText)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .glassCard()
  }
}
