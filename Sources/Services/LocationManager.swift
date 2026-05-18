//==============================================================
//  File: LocationManager.swift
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
//    Defines LocationManager for the Speed Demon project.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 13/05/2026 Expose GPS diagnostics fields for debug display (auth + accuracy metrics).
//  Craig Little 13/05/2026 Add one-shot location refresh helper for periodic debug diagnostics updates.
//  Craig Little 15/05/2026 Add orientation-adjusted heading output so landscape mounting reports direction-of-travel correctly.
//  Craig Little 15/05/2026 Use CLLocationManager headingOrientation updates from device orientation to avoid cross-device offset drift.
//  Craig Little 15/05/2026 Add centralized speed display value for Live Activity and external surfaces to keep zeroing behavior consistent.
//  Craig Little 15/05/2026 Add explicit MARK sectioning and helper comments to clarify data flow and orientation handling.
//  Craig Little 15/05/2026 Replace repeated conversion literals with shared constants for readability.
//  Craig Little 15/05/2026 Add 16-point heading cardinal output with hysteresis to reduce flicker near direction boundaries.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//
import Combine
import CoreLocation
import CoreMotion
import Foundation
import UIKit

final class LocationManager: NSObject, ObservableObject {
  // MARK: - Shared Instance

  static let shared = LocationManager()

  // MARK: - Published State

  @Published var speedKmh: Double = 0
  @Published var stepDistance: Double = 0
  @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
  @Published var lastError: String?
  @Published var headingDegrees: Double = 0
  @Published var headingCardinalDirection: String = "N"
  @Published var altitudeMeters: Double = 0
  @Published var currentRoad: String = ""
  @Published var currentTown: String = ""
  @Published var isLikelyMoving: Bool = false
  @Published var accuracyAuthorization: CLAccuracyAuthorization = .reducedAccuracy
  @Published var horizontalAccuracy: Double = 0
  @Published var verticalAccuracy: Double = 0
  @Published var speedAccuracy: Double = 0

  // MARK: - Derived Outputs

  /// Heading normalized to the current UI orientation semantics.
  var adjustedHeadingDegrees: Double {
    normalizeHeading(headingDegrees)
  }

  /// Speed value used by external displays where stable stopped-state zeroing is preferred.
  var displaySpeedKmh: Double {
    guard isLikelyMoving else {
      return 0
    }
    return max(0, speedKmh)
  }

  var currentPlaceSummary: String {
    if !currentRoad.isEmpty, !currentTown.isEmpty {
      return "\(currentRoad), \(currentTown)"
    }

    if !currentTown.isEmpty {
      return currentTown
    }

    if !currentRoad.isEmpty {
      return currentRoad
    }

    return ""
  }

  // MARK: - Private Dependencies

  private let manager = CLLocationManager()
  private let motionManager = CMMotionManager()
  private let geocoder = CLGeocoder()

  private var lastLocation: CLLocation?
  private var speedCheckTimer: Timer?
  private var orientationObserver: NSObjectProtocol?
  private var lastHeadingCardinalIndex: Int?
  private var lastSignificantMotionTime: Date = .distantPast
  private var isGeocoding = false
  private var lastGeocodeLocation: CLLocation?
  private var lastGeocodeDate: Date?
  private var lastSpeedUpdateTime: Date = .init()

  private let speedZeroTimeout: TimeInterval = 3.0
  private let stationarySpeedThreshold: Double = 0.5
  private let motionUpdateInterval: TimeInterval = 0.1
  private let motionAccelerationThreshold: Double = 0.05
  private let motionStationaryTimeout: TimeInterval = 4.0

  // MARK: - Lifecycle

  override init() {
    super.init()

    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    manager.activityType = .automotiveNavigation
    manager.distanceFilter = 1
    manager.pausesLocationUpdatesAutomatically = false

    manager.requestWhenInUseAuthorization()
    manager.requestAlwaysAuthorization()
    UIDevice.current.beginGeneratingDeviceOrientationNotifications()
    updateHeadingOrientationForCurrentDevice()
    orientationObserver = NotificationCenter.default.addObserver(
      forName: UIDevice.orientationDidChangeNotification,
      object: nil,
      queue: .main)
    { [weak self] _ in
      self?.updateHeadingOrientationForCurrentDevice()
    }

    startMotionUpdates()
  }

  // MARK: - Control

  func start() {
    manager.startUpdatingLocation()
    manager.startUpdatingHeading()
    manager.desiredAccuracy = kCLLocationAccuracyBest

    speedCheckTimer?.invalidate()
    speedCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
      self?.evaluateStationaryState()
    }
  }

  func stop() {
    manager.stopUpdatingLocation()
    speedCheckTimer?.invalidate()
    speedCheckTimer = nil
  }

  func setBackgroundTracking(enabled: Bool) {
    manager.allowsBackgroundLocationUpdates = enabled
    manager.showsBackgroundLocationIndicator = enabled
  }

  func requestOneShotLocationUpdate() {
    guard authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse else {
      return
    }

    manager.requestLocation()
  }
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    authorizationStatus = manager.authorizationStatus
    accuracyAuthorization = manager.accuracyAuthorization

    switch authorizationStatus {
    case .authorizedWhenInUse, .authorizedAlways:
      lastError = nil
      start()
    case .denied, .restricted:
      lastError = "Location access denied. Enable it in Settings."
      stop()
    default:
      break
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
    let heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading

    DispatchQueue.main.async {
      self.headingDegrees = heading
      self.refreshHeadingCardinalDirection()
    }
  }

  func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let newLocation = locations.last else {
      return
    }

    let rawSpeed = max(newLocation.speed, 0)
    let computedSpeedKmh = rawSpeed * UnitConversion.kilometersPerHourPerMetersPerSecond
    lastSpeedUpdateTime = Date()

    DispatchQueue.main.async {
      self.speedKmh = computedSpeedKmh
      self.altitudeMeters = newLocation.altitude
      self.horizontalAccuracy = newLocation.horizontalAccuracy
      self.verticalAccuracy = newLocation.verticalAccuracy
      self.speedAccuracy = newLocation.speedAccuracy
      self.accuracyAuthorization = self.manager.accuracyAuthorization

      if rawSpeed >= self.stationarySpeedThreshold {
        self.lastSpeedUpdateTime = Date()
      }
    }

    var delta: Double = 0
    if let last = lastLocation, newLocation.horizontalAccuracy >= 0 {
      delta = newLocation.distance(from: last)
    }

    lastLocation = newLocation

    DispatchQueue.main.async {
      self.stepDistance = max(delta, 0)
    }

    maybeReverseGeocode(location: newLocation)
  }

  func locationManager(_: CLLocationManager, didFailWithError error: Error) {
    DispatchQueue.main.async {
      self.lastError = error.localizedDescription
    }
  }
}

// MARK: - Internal Helpers

private extension LocationManager {
  /// Starts Core Motion sampling used for likely-moving inference and speed jitter suppression.
  func startMotionUpdates() {
    guard motionManager.isDeviceMotionAvailable else {
      return
    }

    motionManager.deviceMotionUpdateInterval = motionUpdateInterval
    motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
      guard let self, let motion else {
        return
      }

      let acceleration = motion.userAcceleration
      let magnitude = sqrt(
        acceleration.x * acceleration.x +
          acceleration.y * acceleration.y +
          acceleration.z * acceleration.z)

      let now = Date()
      if magnitude > motionAccelerationThreshold {
        lastSignificantMotionTime = now
        isLikelyMoving = true
      } else {
        let timeSinceMotion = now.timeIntervalSince(lastSignificantMotionTime)
        if timeSinceMotion > motionStationaryTimeout {
          isLikelyMoving = false
        }
      }
    }
  }

  /// Performs coarse reverse geocoding throttled by distance and time.
  func maybeReverseGeocode(location: CLLocation) {
    let now = Date()

    if isGeocoding {
      return
    }

    if let lastLoc = lastGeocodeLocation,
       location.distance(from: lastLoc) < 200,
       let lastDate = lastGeocodeDate,
       now.timeIntervalSince(lastDate) < 30
    {
      return
    }

    isGeocoding = true
    lastGeocodeLocation = location
    lastGeocodeDate = now

    geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
      guard let self else {
        return
      }

      DispatchQueue.main.async {
        self.isGeocoding = false

        if let error {
          print("Reverse geocode error:", error)
          return
        }

        guard let placemark = placemarks?.first else {
          return
        }

        let road = placemark.thoroughfare ?? ""
        let town =
          placemark.locality ??
          placemark.subLocality ??
          placemark.administrativeArea ??
          ""

        self.currentRoad = road
        self.currentTown = town
      }
    }
  }

  /// Applies stale-data and no-motion heuristics to clamp noisy low-speed readings to zero.
  func evaluateStationaryState() {
    let now = Date()
    let timeSinceSpeedUpdate = now.timeIntervalSince(lastSpeedUpdateTime)
    let timeSinceMotion = now.timeIntervalSince(lastSignificantMotionTime)

    let gpsStale = timeSinceSpeedUpdate > speedZeroTimeout
    let noRecentMotion = timeSinceMotion > motionStationaryTimeout

    DispatchQueue.main.async {
      if gpsStale, noRecentMotion, self.speedKmh != 0 {
        self.speedKmh = 0
      }

      let lowSpeedThresholdKmh = 3.0
      if self.speedKmh > 0,
         self.speedKmh < lowSpeedThresholdKmh,
         noRecentMotion
      {
        self.speedKmh = 0
      }

      if gpsStale, noRecentMotion {
        self.isLikelyMoving = false
      }
    }
  }

  /// Normalizes heading into `[0, 360)` degrees.
  func normalizeHeading(_ heading: Double) -> Double {
    HeadingFormatter.normalizedDegrees(heading)
  }

  /// Updates `CLLocationManager.headingOrientation` to match current device orientation.
  func updateHeadingOrientationForCurrentDevice() {
    switch UIDevice.current.orientation {
    case .portrait:
      manager.headingOrientation = .portrait
    case .portraitUpsideDown:
      manager.headingOrientation = .portraitUpsideDown
    case .landscapeLeft:
      manager.headingOrientation = .landscapeLeft
    case .landscapeRight:
      manager.headingOrientation = .landscapeRight
    default:
      manager.headingOrientation = .portrait
    }

    refreshHeadingCardinalDirection()
  }

  /// Updates stabilized cardinal direction text using 16-point map plus hysteresis.
  func refreshHeadingCardinalDirection() {
    let result = HeadingFormatter.stabilizedCardinalDirection(
      from: adjustedHeadingDegrees,
      previousIndex: lastHeadingCardinalIndex)
    headingCardinalDirection = result.label
    lastHeadingCardinalIndex = result.index
  }
}
