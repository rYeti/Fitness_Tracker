import 'package:ForgeForm/core/avatars/avatar_repository.dart';
import 'package:ForgeForm/core/database/tables/sync_tables.dart' show newSyncId;
import 'package:ForgeForm/core/utils/app_logger.dart';
import 'package:ForgeForm/core/utils/chat_attachment_file.dart';
import 'package:ForgeForm/core/utils/image_downscale.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// How [AvatarProvider.setMine] ended.
enum AvatarChange { done, tooLarge, failed }

/// Brings a picked image under [maxBytes] as a JPEG; null when it can't be.
typedef AvatarPreparer =
    Future<Uint8List?> Function(Uint8List original, int maxBytes);

/// The profile pictures the signed-in user may see (their own, their trainer's,
/// their clients'), by user id, and the bytes of each once fetched.
///
/// `ClientAvatar` asks [bytesOf] while it builds and falls back to initials
/// for null, so nothing here ever surfaces a loading or an error state: a
/// picture that can't be had is a person shown as before.
/// docs/profile-pictures.md.
class AvatarProvider extends ChangeNotifier {
  AvatarProvider({
    AvatarRepository? repository,
    AvatarPreparer? prepare,
    Future<String?> Function()? baseDir,
  }) : _repository = repository ?? AvatarRepository(),
       _prepare = prepare ?? _downscale,
       _baseDir = baseDir ?? _supportDir;

  /// The widest a profile picture is stored; the largest avatar drawn is 80 px,
  /// on a 3x screen.
  static const pictureWidth = 256;

  final AvatarRepository _repository;
  final AvatarPreparer _prepare;
  final Future<String?> Function() _baseDir;

  AvatarList? _list;
  Map<String, AvatarRef> _people = {};

  /// By avatar id, which never changes what it names.
  final Map<String, Uint8List> _bytes = {};

  /// Avatar ids being fetched, or that failed since the last [load]: asked for
  /// once per list, not once per frame.
  final Set<String> _asked = {};

  bool _busy = false;
  bool _disposed = false;

  /// Whether a read has been started since the last [clear].
  bool _asking = false;

  /// False until a read says the server can store pictures: fail-closed, so
  /// the edit action is not offered where every upload would be refused.
  bool get enabled => _list?.enabled ?? false;

  /// Whether the user's own change is in flight.
  bool get busy => _busy;

  bool get hasMine => _people.containsKey(_list?.me);

  Future<void>? _loading;

  /// Reads who has a picture. A failure keeps what is shown. A call made while
  /// a read is in flight joins it: `PostAuthHome` and the console shell both
  /// ask on the same frame of a start, and that was two `api/Avatar` requests.
  // shortcut: a reload asked mid-read gets the read already running, which
  // started before whatever change prompted it; reread after it if that shows.
  Future<void> load() {
    final loading = _loading;
    if (loading != null) return loading;
    late final Future<void> read;
    read = _read(_generation).whenComplete(() {
      if (identical(_loading, read)) _loading = null;
    });
    return _loading = read;
  }

  /// Bumped by [clear]: a read started for the previous account lands after
  /// sign-out and must not fill the next account's list.
  int _generation = 0;

  Future<void> _read(int generation) async {
    _asking = true;
    try {
      final list = await _repository.list();
      if (_disposed || generation != _generation) return;
      _list = list;
      _people = Map.of(list.people);
      _asked.clear();
    } catch (e) {
      AppLogger.i('Could not load profile pictures: $e');
      return;
    }
    _notify();
  }

  /// The picture of [userId] (or the signed-in user's, with [self]), or null
  /// when they have none or it isn't here yet. A picture not yet held is
  /// fetched, and listeners hear when it lands.
  Uint8List? bytesOf(String userId, {bool self = false}) {
    // The first avatar drawn reads the list, whichever screen it is on: a
    // restored session can open on any route, and no single screen is on all
    // of them. Once; after that the refresh points in the app call [load].
    if (!_asking) load();
    final ref = _people[self ? _list?.me : userId];
    if (ref == null) return null;
    final held = _bytes[ref.avatarId];
    if (held == null && _asked.add(ref.avatarId)) _fetch(ref);
    return held;
  }

  Future<void> _fetch(AvatarRef ref) async {
    try {
      final file = await _fileFor(ref.avatarId);
      var bytes = file == null ? null : await readAttachmentBytes(file);
      if (bytes == null || !_isWholeJpeg(bytes)) {
        final url = ref.url;
        if (url == null) return;
        bytes = await _repository.download(url);
        if (file != null && _isWholeJpeg(bytes)) {
          await writeAttachmentBytes(file, bytes);
        }
      }
      if (_disposed) return;
      _bytes[ref.avatarId] = bytes;
      _notify();
    } catch (e) {
      // shortcut: a download URL lives 15 minutes, so a picture first drawn
      // later than that after a load stays initials until the next load;
      // reload on a 403 here if that is ever noticed.
      AppLogger.i('Could not fetch a profile picture: $e');
    }
  }

  /// Makes [original] the user's picture. Guarded before its first await, so a
  /// double tap is one upload.
  Future<AvatarChange> setMine(Uint8List original) async {
    final list = _list;
    if (_busy || list == null || !list.enabled) return AvatarChange.failed;
    _busy = true;
    _notify();
    try {
      final jpeg = await _prepare(original, list.maxBytes);
      if (jpeg == null) return AvatarChange.tooLarge;
      final id = newSyncId();
      await _repository.set(id, jpeg);
      _bytes[id] = jpeg;
      _people[list.me] = AvatarRef(id, null);
      final file = await _fileFor(id);
      if (file != null) await writeAttachmentBytes(file, jpeg);
      return AvatarChange.done;
    } catch (e) {
      AppLogger.i('Could not set the profile picture: $e');
      return AvatarChange.failed;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Removes the user's picture. False when the server did not confirm, and
  /// the picture stays.
  Future<bool> removeMine() async {
    final list = _list;
    if (_busy || list == null) return false;
    _busy = true;
    _notify();
    try {
      await _repository.remove();
      _people.remove(list.me);
      return true;
    } catch (e) {
      AppLogger.i('Could not remove the profile picture: $e');
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Sign-out: other people's faces are not the next account's to find.
  Future<void> clear() async {
    _list = null;
    _people = {};
    _bytes.clear();
    _asked.clear();
    _asking = false;
    _loading = null;
    _generation++;
    _notify();
    final dir = await _baseDir();
    if (dir != null) await deleteAttachmentDirectory(dir);
  }

  Future<String?> _fileFor(String avatarId) async {
    final dir = await _baseDir();
    return dir == null ? null : '$dir/$avatarId.jpg';
  }

  static Future<String?> _supportDir() async {
    // shortcut: no copy is kept in a browser, so the console downloads its
    // roster's pictures once per page load (a signed URL never hits the HTTP
    // cache); keep them in IndexedDB if that ever shows in the network tab.
    if (kIsWeb) return null;
    final support = await getApplicationSupportDirectory();
    return '${support.path}/avatars';
  }

  static Future<Uint8List?> _downscale(Uint8List original, int maxBytes) async =>
      (await ImageDownscale.forChat(
        original,
        maxPlaintextBytes: maxBytes,
        width: pictureWidth,
      ))?.bytes;

  /// A write the app was killed in the middle of leaves a file without the
  /// JPEG end marker; it is fetched again rather than shown half-drawn.
  static bool _isWholeJpeg(Uint8List b) =>
      b.length > 4 && b[b.length - 2] == 0xFF && b[b.length - 1] == 0xD9;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
