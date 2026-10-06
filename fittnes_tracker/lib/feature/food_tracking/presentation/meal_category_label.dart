import 'package:ForgeForm/l10n/app_localizations.dart';

/// The meal category as the user reads it. Storage keeps the English key
/// ("Breakfast"); the screen never should.
///
/// This was a map copied into three screens, and the one place that called
/// none of them — the "+" button's screen-reader label on the diary — read
/// "Lebensmittel zu Breakfast hinzufügen" to a German user. One function, so
/// a label can't be built without it. An unknown key is shown as stored
/// rather than hidden.
String mealCategoryLabel(AppLocalizations loc, String category) =>
    switch (category) {
      'Breakfast' => loc.mealBreakfast,
      'Lunch' => loc.mealLunch,
      'Dinner' => loc.mealDinner,
      'Snacks' => loc.mealSnacks,
      _ => category,
    };
