/// The youngest a user may register: Germany kept the Art. 8 GDPR default of
/// 16. Mirrors the API's `MinimumAge`, which is what actually enforces it;
/// change both. docs/legal-compliance-eu-de.md §11.
const kMinimumAge = 16;

/// Whether someone born on [dateOfBirth] has turned [kMinimumAge] by [today],
/// by calendar date (a 365-day year is off by the leap days).
bool meetsMinimumAge(DateTime dateOfBirth, DateTime today) {
  var age = today.year - dateOfBirth.year;
  if (today.month < dateOfBirth.month ||
      (today.month == dateOfBirth.month && today.day < dateOfBirth.day)) {
    age--;
  }
  return age >= kMinimumAge;
}
