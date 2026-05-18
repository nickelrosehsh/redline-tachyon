//==============================================================
//  File: ContentView+TripUIAndLogic.swift
//  Project: Speed Demon
//
//  Created by Craig Little on 13/05/2026
//  © 2026 Craig Little. All rights reserved.
//
//  Version: 1.1.94
//  Last Modified: 15/05/2026
//  Maintainer: Craig Little
//
//  Description:
//    Moves trip card UI and local speed/trip update helpers out of ContentView for lint-size compliance.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 13/05/2026 Extract trip UI and logic helpers from ContentView to reduce file and type body size.
//  Craig Little 15/05/2026 Include duration and average speed in Live Activity payload updates, enforce single active trip by auto-pausing
//  other running trips before starting a selected trip, apply the same rule when adding a new trip, and sync Live Activity on speed
//  updates.
//  Craig Little 15/05/2026 Seed stationary-timer state immediately when starting a trip while speed is below threshold so telemetry appears
//  instantly for stationary-start edge-case testing.
//  Craig Little 15/05/2026 Route Live Activity speed updates through centralized display speed filtering for reliable stopped-state
//  zeroing.
//  Craig Little 15/05/2026 Replace repeated unit/time literals with shared constants helpers for readability.
//  Craig Little 15/05/2026 Remove legacy local cardinal helper in favor of centralized 16-point stabilized heading output.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//
import SwiftUI

extension ContentView {
  // MARK: - Trip UI

  // swiftlint:disable:next function_body_length
  func tripCard(trip: Binding<Trip>, useImperialUnits: Bool) -> some View {
    let tripID = trip.wrappedValue.id.uuidString

    return VStack(alignment: .leading, spacing: GlassTheme.Spacing.small) {
      HStack(spacing: GlassTheme.Spacing.small) {
        TextField("Trip name", text: trip.name)
          .font(.headline)
          .foregroundStyle(GlassTheme.primaryText)
          .glassTextFieldStyle()
          .frame(maxWidth: .infinity, alignment: .leading)

        GlassContainer(spacing: GlassTheme.Spacing.small) {
          HStack(spacing: GlassTheme.Spacing.small) {
            Button {
              if trip.isRunning.wrappedValue {
                trip.isRunning.wrappedValue = false

                if let openIndex = trip.sessions.wrappedValue.lastIndex(where: { $0.endDate == nil }) {
                  trip.sessions.wrappedValue[openIndex].endDate = Date()
                  let place = locationManager.currentPlaceSummary
                  if !place.isEmpty {
                    trip.sessions.wrappedValue[openIndex].endLocationDescription = place
                    trip.wrappedValue.endLocationDescription = place
                  }
                }

                LiveActivityManager.shared.end()
              } else {
                let now = Date()
                let place = locationManager.currentPlaceSummary
                pauseOtherRunningTrips(exceptTripID: trip.wrappedValue.id, at: now, place: place)
                trip.isRunning.wrappedValue = true
                let newSession = TripSession(
                  startDate: now,
                  startLocationDescription: place.isEmpty ? nil : place)
                trip.sessions.wrappedValue.append(newSession)

                if !place.isEmpty {
                  trip.wrappedValue.startLocationDescription = place
                }
                seedStationaryTimerIfStartingWhileStill(at: now)

                LiveActivityManager.shared.startActivity(
                  snapshot: LiveActivitySnapshot(
                    tripName: trip.wrappedValue.name,
                    speedKmh: locationManager.displaySpeedKmh,
                    distanceMeters: trip.wrappedValue.distanceMeters,
                    altitudeMeters: locationManager.altitudeMeters,
                    durationSeconds: 0,
                    averageSpeedKmh: 0,
                    useImperialUnits: useImperialUnits))
              }
            } label: {
              Image(systemName: trip.isRunning.wrappedValue ? "pause.fill" : "play.fill")
                .font(.headline)
                .foregroundStyle(GlassTheme.primaryText)
            }
            .buttonStyle(GlassButtonStyle())
            .nativeGlassMotion(id: "trip-action-play-\(tripID)", in: glassNamespace)

            Button(role: .destructive) {
              let now = Date()
              let place = locationManager.currentPlaceSummary
              let isRunning = trip.isRunning.wrappedValue
              trip.distanceMeters.wrappedValue = 0

              if isRunning {
                if let openIndex = trip.sessions.wrappedValue.lastIndex(where: { $0.endDate == nil }) {
                  let existing = trip.sessions.wrappedValue[openIndex]
                  let startDescription = place.isEmpty ? existing.startLocationDescription : place
                  trip.sessions.wrappedValue[openIndex] = TripSession(
                    id: existing.id,
                    startDate: now,
                    endDate: nil,
                    distanceMeters: 0,
                    startLocationDescription: startDescription,
                    endLocationDescription: nil)
                } else {
                  trip.sessions.wrappedValue.append(
                    TripSession(
                      startDate: now,
                      startLocationDescription: place.isEmpty ? nil : place))
                }

                if !place.isEmpty {
                  trip.wrappedValue.startLocationDescription = place
                  trip.wrappedValue.endLocationDescription = nil
                }

                let metrics = liveActivityMetrics(for: trip.wrappedValue)
                LiveActivityManager.shared.update(
                  snapshot: LiveActivitySnapshot(
                    tripName: trip.wrappedValue.name,
                    speedKmh: locationManager.displaySpeedKmh,
                    distanceMeters: 0,
                    altitudeMeters: locationManager.altitudeMeters,
                    durationSeconds: metrics.durationSeconds,
                    averageSpeedKmh: metrics.averageSpeedKmh,
                    useImperialUnits: useImperialUnits))
              } else if let lastIndex = trip.sessions.wrappedValue.indices.last {
                let existing = trip.sessions.wrappedValue[lastIndex]
                trip.sessions.wrappedValue[lastIndex] = TripSession(
                  id: existing.id,
                  startDate: existing.startDate,
                  endDate: existing.startDate,
                  distanceMeters: 0,
                  startLocationDescription: existing.startLocationDescription,
                  endLocationDescription: existing.endLocationDescription)
              }
            } label: {
              Image(systemName: "arrow.counterclockwise")
                .font(.headline)
                .foregroundStyle(GlassTheme.primaryText)
            }
            .buttonStyle(GlassButtonStyle())
            .nativeGlassMotion(id: "trip-action-reset-\(tripID)", in: glassNamespace)

            NavigationLink(destination: TripHistoryView(trip: trip)) {
              Image(systemName: "clock.arrow.circlepath")
                .font(.headline)
                .foregroundStyle(GlassTheme.primaryText)
            }
            .buttonStyle(GlassButtonStyle())
            .nativeGlassMotion(id: "trip-action-history-\(tripID)", in: glassNamespace)

            Button {
              tripToDeleteID = trip.wrappedValue.id
              showDeleteAlert = true
            } label: {
              Image(systemName: "trash")
                .font(.headline)
                .foregroundStyle(.red)
            }
            .buttonStyle(GlassButtonStyle())
            .nativeGlassMotion(id: "trip-action-delete-\(tripID)", in: glassNamespace)
          }
          .nativeGlassMotion(id: "trip-actions-\(tripID)", in: glassNamespace)
        }
      }

      HStack {
        Text("Distance:")
          .font(.subheadline)
          .foregroundStyle(GlassTheme.secondaryText)

        let baseKm = trip.distanceMeters.wrappedValue / UnitConversion.metersPerKilometer
        let distance = useImperialUnits ? baseKm * UnitConversion.milesPerKilometer : baseKm
        let unitLabel = useImperialUnits ? "mi" : "km"

        Text(String(format: "%.3f %@", distance, unitLabel))
          .font(.title3.monospacedDigit())
          .foregroundStyle(GlassTheme.primaryText)
      }

      tripHealthStrip(trip: trip.wrappedValue, useImperialUnits: useImperialUnits)
    }
    .glassCard(
      cornerRadius: GlassTheme.Radius.medium,
      opacity: GlassTheme.Glass.cardOpacity)
    .nativeGlassMotion(id: trip.wrappedValue.id, in: glassNamespace)
  }

  func tripHealthStrip(trip: Trip, useImperialUnits: Bool) -> some View {
    let totalDurationSeconds = trip.sessions.reduce(0.0) { $0 + $1.duration }
    let totalHours = totalDurationSeconds / TimeConversion.secondsPerHour
    let averageSpeedKmh = totalHours > 0 ? (trip.distanceMeters / UnitConversion.metersPerKilometer) / totalHours : 0
    let averageSpeed = useImperialUnits ? averageSpeedKmh * UnitConversion.milesPerKilometer : averageSpeedKmh
    let speedUnitLabel = useImperialUnits ? "mph" : "km/h"

    return HStack(spacing: GlassTheme.Spacing.small) {
      Label(formatDuration(totalDurationSeconds), systemImage: "clock")
      Spacer()
      Label(
        String(format: "Avg %.1f %@", averageSpeed, speedUnitLabel),
        systemImage: "gauge.with.needle")
      Spacer()
      Label("\(trip.sessions.count) session\(trip.sessions.count == 1 ? "" : "s")", systemImage: "list.bullet")
    }
    .font(.caption)
    .foregroundStyle(GlassTheme.secondaryText)
  }

  func formatDuration(_ timeInterval: TimeInterval) -> String {
    let totalSeconds = max(0, Int(timeInterval.rounded()))
    let hours = Int(Double(totalSeconds) / TimeConversion.secondsPerHour)
    let minutes = Int((Double(totalSeconds).truncatingRemainder(dividingBy: TimeConversion.secondsPerHour)) / TimeConversion
      .secondsPerMinute)

    if hours > 0 {
      return String(format: "%dh %02dm", hours, minutes)
    }

    return String(format: "%dm", minutes)
  }

  func updateAcceleration(with newSpeedKmh: Double) {
    let now = Date()

    if newSpeedKmh == 0 || !locationManager.isLikelyMoving {
      accelerationMps2 = 0
      lastSpeedForAccel = 0
      lastSpeedSampleTime = now
      return
    }

    if let lastTime = lastSpeedSampleTime {
      let dt = now.timeIntervalSince(lastTime)
      guard dt > 0.1 else {
        lastSpeedSampleTime = now
        lastSpeedForAccel = newSpeedKmh
        return
      }

      let dvKmh = newSpeedKmh - lastSpeedForAccel
      let dvMps = dvKmh * (UnitConversion.metersPerKilometer / TimeConversion.secondsPerHour)
      let rawAccel = dvMps / dt
      let clamped = max(-8.0, min(8.0, rawAccel))
      let smoothing = 0.7
      accelerationMps2 = accelerationMps2 * smoothing + clamped * (1 - smoothing)
    }

    lastSpeedSampleTime = now
    lastSpeedForAccel = newSpeedKmh
  }

  // MARK: - Logic

  func addTrip() {
    let now = Date()
    let place = locationManager.currentPlaceSummary
    pauseOtherRunningTrips(exceptTripID: UUID(), at: now, place: place)

    let newName = "Trip \(tripStore.trips.count + 1)"
    let newTrip = Trip(
      name: newName,
      isRunning: true,
      sessions: [
        TripSession(
          startDate: now,
          startLocationDescription: place.isEmpty ? nil : place)
      ])
    tripStore.trips.append(newTrip)
    seedStationaryTimerIfStartingWhileStill(at: now)

    let metrics = liveActivityMetrics(for: newTrip)
    LiveActivityManager.shared.startActivity(
      snapshot: LiveActivitySnapshot(
        tripName: newTrip.name,
        speedKmh: locationManager.displaySpeedKmh,
        distanceMeters: newTrip.distanceMeters,
        altitudeMeters: locationManager.altitudeMeters,
        durationSeconds: metrics.durationSeconds,
        averageSpeedKmh: metrics.averageSpeedKmh,
        useImperialUnits: useImperialUnits))
  }

  func updateTrips(with delta: Double) {
    guard delta > 0 else {
      return
    }

    let now = Date()

    for idx in tripStore.trips.indices {
      guard tripStore.trips[idx].isRunning else {
        continue
      }

      tripStore.trips[idx].distanceMeters += delta

      if let openIndex = tripStore.trips[idx].sessions.lastIndex(where: { $0.endDate == nil }) {
        tripStore.trips[idx].sessions[openIndex].distanceMeters += delta
      } else {
        let newSession = TripSession(startDate: now, distanceMeters: delta)
        tripStore.trips[idx].sessions.append(newSession)
      }
    }

    syncLiveActivityWithCurrentTrip()
  }

  func liveActivityMetrics(for trip: Trip) -> (durationSeconds: Double, averageSpeedKmh: Double) {
    let totalDurationSeconds = trip.sessions.reduce(0.0) { $0 + $1.duration }
    let totalHours = totalDurationSeconds / TimeConversion.secondsPerHour
    let averageSpeedKmh = totalHours > 0 ? (trip.distanceMeters / UnitConversion.metersPerKilometer) / totalHours : 0
    return (totalDurationSeconds, averageSpeedKmh)
  }

  func syncLiveActivityWithCurrentTrip() {
    if let activeTrip = tripStore.trips.first(where: { $0.isRunning }) {
      let metrics = liveActivityMetrics(for: activeTrip)
      LiveActivityManager.shared.update(
        snapshot: LiveActivitySnapshot(
          tripName: activeTrip.name,
          speedKmh: locationManager.displaySpeedKmh,
          distanceMeters: activeTrip.distanceMeters,
          altitudeMeters: locationManager.altitudeMeters,
          durationSeconds: metrics.durationSeconds,
          averageSpeedKmh: metrics.averageSpeedKmh,
          useImperialUnits: useImperialUnits))
    } else {
      LiveActivityManager.shared.end()
    }
  }

  func pauseOtherRunningTrips(exceptTripID: UUID, at now: Date, place: String) {
    for index in tripStore.trips.indices {
      guard tripStore.trips[index].id != exceptTripID, tripStore.trips[index].isRunning else {
        continue
      }

      tripStore.trips[index].isRunning = false

      if let openIndex = tripStore.trips[index].sessions.lastIndex(where: { $0.endDate == nil }) {
        tripStore.trips[index].sessions[openIndex].endDate = now

        if !place.isEmpty {
          tripStore.trips[index].sessions[openIndex].endLocationDescription = place
          tripStore.trips[index].endLocationDescription = place
        }
      }
    }
  }

  func seedStationaryTimerIfStartingWhileStill(at now: Date) {
    guard autoPauseMinutes > 0 else {
      return
    }

    guard locationManager.speedKmh < autoPauseMovingSpeedThresholdKmh else {
      return
    }

    stationarySince = stationarySince ?? now
    movingSince = nil
  }
}
