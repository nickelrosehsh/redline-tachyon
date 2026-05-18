//==============================================================
//  File: UnitConversion.swift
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
//    Shared unit conversion constants used across telemetry and UI formatting.
//
//  Changes:
//  Author  Date        Change
//  ----------------------------------------------------------------------------------
//  Craig Little 15/05/2026 Add shared unit conversion constants to reduce repeated numeric literals.
//  Craig Little 18/05/2026 Split shared constants into one-type-per-file layout to satisfy SwiftLint file ordering rules.
//==============================================================
//
// SPDX-FileCopyrightText: 2026 Craig Little
// SPDX-License-Identifier: GPL-3.0-or-later
//
enum UnitConversion {
  static let metersPerKilometer = 1000.0
  static let kilometersPerHourPerMetersPerSecond = 3.6
  static let milesPerKilometer = 0.621371
  static let feetPerMeter = 3.28084
}
