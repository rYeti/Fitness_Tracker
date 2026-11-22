# Body measurements — spec

Prefix `MEAS` · Status: as-built 2026-11-22 · Code: app `lib/feature/body_measurements/`, `lib/core/measurements/`, `lib/core/database/daos/body_measurement_dao.dart`, `lib/core/sync/measurement_sync.dart`; API `Controllers/BodyMeasurementController.cs`, `Services/BodyMeasurementService.cs`, `GET api/TrainerConsole/{clientId}/measurements`

## 1. Purpose
A trainee records waist, hips, chest, upper arm, thigh and body fat; a trainer sees them when
the client has Pro.

## 2. Scope
In: entry, edit, delete, chart and export on the device; the console read and its lock.
Out: weight (`WEIGHT`).

## 3. Domain model
- **BodyMeasurement** (synced root, data area `measurements`) `(Id, UserId, Date, WaistCm?,
  HipsCm?, ChestCm?, UpperArmCm?, ThighCm?, BodyFatPercent?, Note?)`.
- Ranges (`BodyMeasure`): waist/hips/chest 20–300 cm, upper arm 5–100, thigh 10–200, body fat
  1–75 %. Note ≤1000 chars.

## 4. Requirements
- MEAS-R1 Every value SHALL be nullable; a measure nobody reported SHALL stay null through the
  form, push, pull, chart and console model, never 0.
- MEAS-R2 The write endpoint SHALL never be refused for premium.
- MEAS-R3 WHERE the user lacks Pro, the *entry* action SHALL be behind `PremiumGate`; editing,
  deleting and exporting existing entries SHALL stay free.
- MEAS-R4 The console's read SHALL be gated server-side on the **client's** entitlement; when
  locked the payload SHALL carry `locked: true` and no values.
- MEAS-R5 Ranges SHALL be refused out loud by the form (`isInRange`), never clamped on screen.
  The request body (`BodyMeasurementLimits.requestBody`) SHALL move an out-of-range value from an
  older row to the nearest end and drop a non-finite one, so no stored row is ever refused.
- MEAS-R6 A pull SHALL never overwrite a measurement's date.
- MEAS-R7 Body measurements SHALL be listed on the paywall (`paywallFeatureMeasurements`).

## 5. Invariants
- MEAS-I1 A dirty row the API refuses never leaves the phone and holds back every pull of the
  table (`docs/trainer-body-measurements.md`).
- MEAS-I2 A new synced root must be added in every hand-listed place (§6 of that doc); the
  compiler reports none of them.

## 6. Interfaces
`api/BodyMeasurement` (POST, GET, PUT/DELETE `{id}`); `BodyMeasurementsScreen`,
`AddEditMeasurementDialog`, `MeasurementChart`, `BodyMeasurementProvider`,
`BodyMeasurementRepository`; console `ClientMeasurements`.

## 7. Non-functional
Offline-first; free CSV export (`exportMeasurementsCsv`).

## 8. Acceptance criteria
- Given only waist entered, hips reads null on the server and in the console (MEAS-R1).
- Given a free client with Pro lapsed, their trainer sees `locked: true` and no numbers, and the
  client can still edit old entries (MEAS-R3, MEAS-R4).

## 9. Open questions
None.

## 10. Sources
`docs/trainer-body-measurements.md`.
