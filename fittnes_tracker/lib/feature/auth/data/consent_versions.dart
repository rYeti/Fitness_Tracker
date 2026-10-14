/// Which wording of each consent text this build shows. The app sends the version
/// it showed and the API records it (Art. 7(1) GDPR: the operator proves consent),
/// and refuses any version it does not know. Change the text, change the number
/// here and in `ConsentVersions.cs` together. See docs/legal-compliance-eu-de.md §7.
const healthConsentVersion = '1';
const trainerSharingConsentVersion = '1';
