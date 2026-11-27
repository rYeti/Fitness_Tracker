/// The host whose `https` links Android hands to ForgeForm once it has checked
/// `/.well-known/assetlinks.json` there (a verified App Link). Must match the
/// `autoVerify` intent filter in `AndroidManifest.xml` and the web app's host.
/// docs/email-confirmation-and-app-links.md §2.
const kAppLinkHost = 'app.forgeform.de';

/// The path of the reset link on [kAppLinkHost]: `/reset#token=TOKEN`.
const kResetLinkPath = '/reset';

/// The reset token a link carries, or null when it is not a reset link.
///
/// Three shapes, all kept, because links already mailed and builds already
/// shipped use the older ones:
///
/// * `https://app.forgeform.de/reset#token=TOKEN`: the verified App Link the
///   reset email points at. On the web it is the same address, read from
///   `Uri.base` (any host there, since the bundle is served from wherever it
///   is). The token is in the fragment, which no server receives.
/// * `forgeform://reset-password?token=TOKEN`: the API page's package-named
///   `intent:` link (FF-SEC-003), for links mailed before the App Link and
///   for the API page's fallback.
/// * `/#reset=TOKEN`: the web app's address the API page opens off Android.
String? resetTokenFromLink(Uri uri, {required bool web}) {
  String? token;
  if (uri.scheme == 'forgeform') {
    if (uri.host == 'reset-password') token = uri.queryParameters['token'];
  } else if (uri.scheme == 'https' || web) {
    final fragment = _fragmentParameters(uri);
    if (uri.path == kResetLinkPath && (web || uri.host == kAppLinkHost)) {
      token = fragment['token'];
    } else if (web) {
      token = fragment['reset'];
    }
  }
  return token == null || token.isEmpty ? null : token;
}

Map<String, String> _fragmentParameters(Uri uri) {
  try {
    return Uri.splitQueryString(uri.fragment);
  } on FormatException {
    // A fragment is user input; a malformed escape is just "no token".
    return const {};
  }
}
