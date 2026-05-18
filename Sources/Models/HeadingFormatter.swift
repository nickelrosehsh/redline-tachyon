//==============================================================
//  File: HeadingFormatter.swift
//  Project: Speed Demon
//
//  Created by Craig Little on 15/05/2026
//  © 2026 Craig Little. All rights reserved.
//
//  Version: 1.1.94
//  Last Modified: 18/05/2026
//  Maintainer: Craig Little
//
//  Description:
//    Shared heading normalization and stabilized 16-point cardinal direction mapping.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 18/05/2026 Extract heading formatter into dedicated file with 16-point map and hysteresis support.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//

enum HeadingFormatter {
  static let sectorCount = 16
  static let degreesPerSector = 360.0 / Double(sectorCount) // 22.5
  static let halfSectorDegrees = degreesPerSector / 2.0 // 11.25
  static let hysteresisDegrees = 4.0
  static let labels = [
    "N",
    "NNE",
    "NE",
    "ENE",
    "E",
    "ESE",
    "SE",
    "SSE",
    "S",
    "SSW",
    "SW",
    "WSW",
    "W",
    "WNW",
    "NW",
    "NNW"
  ]

  static func normalizedDegrees(_ heading: Double) -> Double {
    (heading.truncatingRemainder(dividingBy: 360) + 360)
      .truncatingRemainder(dividingBy: 360)
  }

  static func stabilizedCardinalDirection(
    from degrees: Double,
    previousIndex: Int?) -> (label: String, index: Int)
  {
    let angle = normalizedDegrees(degrees)
    let candidateIndex = sectorIndex(for: angle)

    guard let previousIndex else {
      return (labels[candidateIndex], candidateIndex)
    }

    let previousCenter = Double(previousIndex) * degreesPerSector
    let distanceFromPreviousCenter = angularDistance(from: angle, to: previousCenter)
    let stableWindow = halfSectorDegrees + hysteresisDegrees

    if distanceFromPreviousCenter <= stableWindow {
      return (labels[previousIndex], previousIndex)
    }

    return (labels[candidateIndex], candidateIndex)
  }

  private static func sectorIndex(for angle: Double) -> Int {
    let shifted = normalizedDegrees(angle + halfSectorDegrees)
    return Int(shifted / degreesPerSector) % sectorCount
  }

  private static func angularDistance(from lhs: Double, to rhs: Double) -> Double {
    let delta = abs(lhs - rhs).truncatingRemainder(dividingBy: 360)
    return min(delta, 360 - delta)
  }
}
