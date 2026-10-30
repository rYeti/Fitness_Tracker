/// SharedPreferences key for the API server URL.
const serverUrlPrefsKey = 'server_url';

/// When the app last *downloaded* server state, as opposed to
/// `last_sync_timestamp`, which records the last push. It spaces out the
/// pulls launch and resume ask for (two minutes, `_runInitialSync`).
///
/// They have to be separate keys. The background task stamped the shared one
/// after a push, so a background run that had downloaded nothing still
/// convinced the startup sync that everything was fresh — and the pull it then
/// skipped was the one that would have fetched the account's real data.
/// Cleared alongside the local database whenever accounts change, so the next
/// account's first launch pulls at once.
const lastPullPrefsKey = 'last_pull_timestamp';
/// The API this build talks to.
///
/// Overridable at build time so a review or e2e build can be pointed at a
/// local API with `--dart-define=FORGE_API_URL=http://127.0.0.1:5080/`. The
/// default is production and is what every shipped build uses.
///
/// It is a `fromEnvironment` rather than a plain const because the previous
/// way of pointing a build at localhost was to edit this line and remember to
/// revert it — which is a production URL one forgotten `git checkout` away
/// from being wrong, and it has to be re-verified by hand every time.
const serverUrlDefault = String.fromEnvironment(
  'FORGE_API_URL',
  defaultValue: 'https://fittracker-api-soav3zyeaa-ey.a.run.app/',
);

/// Where the built-in exercises' pictures are: a public bucket of their own,
/// never the attachment bucket (a public domain exposes a whole bucket, and
/// that one holds progress photos). Empty shows no pictures, which is every
/// build until the bucket exists. docs/built-in-exercise-images.md §2.
const catalogueMediaUrl = String.fromEnvironment('FORGE_MEDIA_URL');
