import 'package:ForgeForm/core/measurements/body_measure.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// What a measure is called in the reader's language.
String measureLabel(AppLocalizations l10n, BodyMeasure measure) =>
    switch (measure) {
      BodyMeasure.waist => l10n.measureWaist,
      BodyMeasure.hips => l10n.measureHips,
      BodyMeasure.chest => l10n.measureChest,
      BodyMeasure.upperArm => l10n.measureUpperArm,
      BodyMeasure.thigh => l10n.measureThigh,
      BodyMeasure.bodyFat => l10n.measureBodyFat,
    };
