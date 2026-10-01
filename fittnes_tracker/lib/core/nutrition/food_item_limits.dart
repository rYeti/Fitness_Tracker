/// The ranges the API accepts for a food item.
///
/// **`FitTracker.Api/DTOs/FoodItemRequestDto.cs` is the authority.** This
/// mirrors it, and must change with it: a food outside these ranges is refused
/// with a 400 on every push for ever. The meal holding it can then never be
/// sent, and a pull that holds a row back never stored its cursor, so the phone
/// downloaded its whole account again on every app open. Nothing about `0`
/// grams or an empty name is a type error.
///
/// Where it is applied matters as much as what it says. The request body
/// (`NutritionSync._foodItemBody`) is the one place every food passes through
/// on its way to the server, however it came to be on the device, so that is
/// where these ranges are *kept*. The screens use [fitsOneEntry] and
/// [parseAmount] only to refuse, out loud, what the user is about to save. The
/// database stores what it is given. See `docs/mobile-data-usage.md`.
abstract final class FoodItemLimits {
  /// What a food nobody named is called. Open Food Facts answers
  /// `"product_name": ""` for products without one, and the API's `[Required]`
  /// refuses an empty name.
  static const fallbackName = 'Unknown';

  static const maxNameLength = 200;
  static const minGramm = 1;
  static const maxGramm = 100000;
  static const maxCalories = 20000;
  static const maxMacro = 5000;
  static const maxExtendedNutrientsJsonLength = 10000;

  /// [raw], trimmed and cut to [maxNameLength]; [fallbackName] when nothing is
  /// left of it.
  ///
  /// Dart's `length` counts UTF-16 units, as the API's `MaxLength` does. A cut
  /// at the limit can still split a surrogate pair, and half an emoji is not
  /// valid text to send, so a cut never ends on a high surrogate. Dart's
  /// `trim` removes everything .NET's `[Required]` counts as whitespace, and
  /// the byte-order mark besides.
  static String name(String raw) =>
      requiredText(raw, maxLength: maxNameLength, fallback: fallbackName);

  /// [raw] for a field the API requires: trimmed, [fallback] when nothing is
  /// left of it, and cut to [maxLength] ([cut]).
  static String requiredText(
    String raw, {
    required int maxLength,
    required String fallback,
  }) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? fallback : cut(trimmed, maxLength);
  }

  /// [raw] cut to [maxLength] UTF-16 units — the unit .NET's `MaxLength`
  /// counts — never ending on half of a surrogate pair.
  static String cut(String raw, int maxLength) {
    if (raw.length <= maxLength) return raw;
    final lastKept = raw.codeUnitAt(maxLength - 1);
    final splitsAPair = lastKept >= 0xD800 && lastKept <= 0xDBFF;
    return raw.substring(0, maxLength - (splitsAPair ? 1 : 0));
  }

  /// A number typed into a food form, read with a decimal point or a decimal
  /// comma; null for nothing, text, or a negative number. One parser for the
  /// validator and the save: the validator accepted "1,5" and `double.parse`
  /// then threw on it.
  ///
  /// Not a finite number is not a number here: `double.tryParse` reads "NaN",
  /// "Infinity" and "1e999", and `.round()` then throws on all three.
  static double? parseAmount(String? text) {
    final parsed = double.tryParse((text ?? '').trim().replaceAll(',', '.'));
    return parsed == null || !parsed.isFinite || parsed < 0 ? null : parsed;
  }

  /// Under [minGramm] becomes **100**, not 1. Every screen reads a food as
  /// `gramm > 0 ? gramm : 100` — a 0 means "these values are per 100 g" — so
  /// 100 is what the device already believes; raising it to 1 would have told
  /// the server a 250 kcal food was 250 kcal per gram.
  static int gramm(int value) =>
      value < minGramm ? 100 : (value > maxGramm ? maxGramm : value);

  static int calories(int value) => value.clamp(0, maxCalories);

  /// For protein, carbs and fat alike.
  static int macro(int value) => value.clamp(0, maxMacro);

  /// Whether one diary entry can hold this much. A screen that would save
  /// more says so and refuses: saving it anyway would have the server keep a
  /// different number from the diary, with nothing on screen to say so. An
  /// entry with no weight of its own (a template logged whole) passes null.
  ///
  /// **Micronutrients are left out on purpose.** The API sets no limit on any
  /// of their values: it stores the blob as an opaque string and never parses
  /// it (`docs/trainer-console-micronutrients.md`). Its only rule is the blob's
  /// length ([maxExtendedNutrientsJsonLength] here, 4000 for a meal-template
  /// item). Every screen that scales an entry re-encodes the blob from
  /// `ExtendedNutrients`' 21 known fields, which is under 1,000 characters at
  /// most, so no entry a screen makes can reach either limit. And they are
  /// scaled by the same ratio as the macros this checks, so they cannot run
  /// away from an entry that fits. A cap on their values would be a rule the
  /// API doesn't have, refusing entries it accepts. See
  /// `docs/mobile-data-usage.md` §4.
  static bool fitsOneEntry({
    int? gramm,
    required int calories,
    required int protein,
    required int carbs,
    required int fat,
  }) =>
      (gramm == null || gramm <= maxGramm) &&
      calories <= maxCalories &&
      protein <= maxMacro &&
      carbs <= maxMacro &&
      fat <= maxMacro;

  /// Null when [value] is over the API's limit. A cut-off JSON blob would no
  /// longer parse; "no micronutrient data" is the honest value.
  ///
  /// The only rule the API has about micronutrients. A blob this device wrote
  /// can't reach it ([fitsOneEntry]); one the server sent, written by another
  /// client, could, which is why the request body still keeps it.
  static String? extendedNutrientsJson(String? value) =>
      value != null && value.length > maxExtendedNutrientsJsonLength
          ? null
          : value;
}
