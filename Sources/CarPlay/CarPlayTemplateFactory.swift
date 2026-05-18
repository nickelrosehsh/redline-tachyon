//==============================================================
//  File: CarPlayTemplateFactory.swift
//  Project: Speed Demon
//
//  Created by Craig Little on 11/05/2026
//  © 2026 Craig Little. All rights reserved.
//
//  Version: 1.1.94
//  Last Modified: 15/05/2026
//  Maintainer: Craig Little
//
//  Description:
//    Builds CarPlay list templates and actions from live Speed Demon data.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 11/05/2026 Added initial CarPlay list template factory.
//  Craig Little 15/05/2026 Expand CarPlay live data section with active trip metrics (Distance, Speed, Duration, Avg Speed), include
//  active-trip name in the title, and zero displayed speed when motion is still.
//  Craig Little 15/05/2026 Reorder members to satisfy SwiftLint type-contents ordering without functional changes.
//  Craig Little 15/05/2026 Use orientation-adjusted heading so CarPlay heading matches direction of travel when phone is landscape-mounted.
//  Craig Little 15/05/2026 Replace repeated conversion literals with shared constants and centralized display-speed helper.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//

import CarPlay
import Foundation
import UIKit

/// Builds CarPlay templates using the current app state.
final class CarPlayTemplateFactory {
  // MARK: - Dependencies

  private let locationManager: LocationManager
  private let tripStore: TripStore
  private var carPlayDisplaySpeedKmh: Double {
    locationManager.displaySpeedKmh
  }

  // MARK: - Initialization

  /// Creates a factory that reads from shared location and trip models.
  init(locationManager: LocationManager, tripStore: TripStore) {
    self.locationManager = locationManager
    self.tripStore = tripStore
  }

  // MARK: - Public API

  /// Creates the root CarPlay template showing live speed and trip controls.
  func makeRootTemplate(interfaceController: CPInterfaceController) -> CPTemplate {
    let title = makeRootTitle()
    let statusSection = makeStatusSection()
    let tripSection = makeTripSection(interfaceController: interfaceController)

    let root = CPListTemplate(
      title: title,
      sections: [statusSection, tripSection])
    root.tabTitle = "Drive"
    root.tabImage = UIImage(systemName: "speedometer")
    return root
  }

  // MARK: - Template Sections

  /// Builds a section describing current telemetry values.
  private func makeStatusSection() -> CPListSection {
    let activeTrip = tripStore.trips.first(where: { $0.isRunning })
    let metrics = activeTrip.map { activeTripMetrics(for: $0) }

    let distanceText = metrics.map { String(format: "%.2f km", $0.distanceKm) } ?? "--"
    let speedText = String(format: "%.0f km/h", carPlayDisplaySpeedKmh)
    let durationText = metrics.map { formatDuration($0.durationSeconds) } ?? "--"
    let averageSpeedText = metrics.map { String(format: "%.1f km/h", $0.averageSpeedKmh) } ?? "--"

    let tripTitle = activeTrip?.name ?? "No Active Trip"
    let tripItem = CPListItem(text: "Trip", detailText: tripTitle)
    tripItem.isEnabled = false

    let distanceItem = CPListItem(text: "Distance", detailText: distanceText)
    distanceItem.isEnabled = false

    let speedItem = CPListItem(
      text: "Speed",
      detailText: speedText)
    speedItem.isEnabled = false

    let durationItem = CPListItem(text: "Duration", detailText: durationText)
    durationItem.isEnabled = false

    let averageSpeedItem = CPListItem(text: "Avg Speed", detailText: averageSpeedText)
    averageSpeedItem.isEnabled = false

    let headingItem = CPListItem(
      text: "Heading",
      detailText: String(format: "%.0f°", locationManager.adjustedHeadingDegrees))
    headingItem.isEnabled = false

    let altitudeItem = CPListItem(
      text: "Altitude",
      detailText: String(format: "%.0f m", locationManager.altitudeMeters))
    altitudeItem.isEnabled = false

    return CPListSection(
      items: [tripItem, distanceItem, speedItem, durationItem, averageSpeedItem, headingItem, altitudeItem],
      header: "Live Data",
      sectionIndexTitle: nil)
  }

  /// Builds a section with current trips and start/stop controls.
  private func makeTripSection(interfaceController: CPInterfaceController) -> CPListSection {
    if tripStore.trips.isEmpty {
      let emptyItem = CPListItem(text: "No Trips", detailText: "Create a trip on iPhone to control it from CarPlay.")
      emptyItem.isEnabled = false
      return CPListSection(items: [emptyItem], header: "Trips", sectionIndexTitle: nil)
    }

    let items = tripStore.trips.map { trip in
      makeTripItem(trip: trip, interfaceController: interfaceController)
    }
    return CPListSection(items: items, header: "Trips", sectionIndexTitle: nil)
  }

  /// Builds one list item for a trip with toggle behavior.
  private func makeTripItem(trip: Trip, interfaceController: CPInterfaceController) -> CPListItem {
    let detail = String(format: "%.2f km • %@", trip.distanceKm, trip.isRunning ? "Running" : "Paused")
    let item = CPListItem(text: trip.name, detailText: detail)

    item.handler = { [weak self] _, completion in
      guard let self else {
        completion()
        return
      }

      self.toggleTrip(tripID: trip.id)
      let refreshed = self.makeRootTemplate(interfaceController: interfaceController)
      interfaceController.setRootTemplate(refreshed, animated: true) { _, _ in }
      completion()
    }

    return item
  }

  // MARK: - Actions

  /// Toggles running state for a trip and opens/closes sessions accordingly.
  private func toggleTrip(tripID: UUID) {
    tripStore.toggleTripRunningState(tripID: tripID)
  }

  private func makeRootTitle() -> String {
    guard let activeTrip = tripStore.trips.first(where: { $0.isRunning }) else {
      return "Speed Demon"
    }

    let trimmed = activeTrip.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      return "Speed Demon"
    }

    return "Speed Demon - \(trimmed)"
  }

  private func activeTripMetrics(for trip: Trip) -> (distanceKm: Double, durationSeconds: Double, averageSpeedKmh: Double) {
    let totalDurationSeconds = trip.sessions.reduce(0.0) { $0 + $1.duration }
    let totalHours = totalDurationSeconds / TimeConversion.secondsPerHour
    let averageSpeedKmh = totalHours > 0 ? trip.distanceKm / totalHours : 0
    return (trip.distanceKm, totalDurationSeconds, averageSpeedKmh)
  }

  private func formatDuration(_ timeInterval: TimeInterval) -> String {
    let totalSeconds = max(0, Int(timeInterval.rounded()))
    let hours = Int(Double(totalSeconds) / TimeConversion.secondsPerHour)
    let minutes = Int((Double(totalSeconds).truncatingRemainder(dividingBy: TimeConversion.secondsPerHour)) / TimeConversion
      .secondsPerMinute)
    let seconds = Int(Double(totalSeconds).truncatingRemainder(dividingBy: TimeConversion.secondsPerMinute))

    if hours > 0 {
      return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }

    return String(format: "%d:%02d", minutes, seconds)
  }
}
