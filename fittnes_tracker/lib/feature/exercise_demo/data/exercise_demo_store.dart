import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import 'package:ForgeForm/feature/chat/data/chat_attachment_file.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_filename.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';

/// The trainee's demo videos on their own device, and the last list the server
/// gave them, so a phone that starts offline still knows which exercises have
/// one. Native only: the web has no permanent tier (`docs/chat-attachments.md`
/// §7), so every method is a quiet no-op there.
///
/// A file is named by its media id, which never changes (a replacement is a
/// new id), so there is nothing to invalidate. `index.json` is the commit: a
/// file counts as stored only once the index says so, which makes a download
/// that died half-way invisible instead of a video that plays for four seconds.
///
/// shortcut: a half-written file for a video that is then removed lingers until
/// sign-out, and bytes are written whole, not streamed. Both are bounded by the
/// 40 MB cap; revisit if either grows.
class ExerciseDemoStore {
  /// [baseDir] is for tests; the app uses app-private support storage.
  ExerciseDemoStore({Future<String?> Function()? baseDir})
    : _baseDir = baseDir ?? _supportDir;

  final Future<String?> Function() _baseDir;

  static Future<String?> _supportDir() async {
    if (kIsWeb) return null;
    final support = await getApplicationSupportDirectory();
    return '${support.path}/exercise_demos';
  }

  List<ClientExerciseMedia> _list = const [];
  Set<String> _stored = {};
  Future<void>? _loading;

  Future<String?> _base() => _baseDir();

  String _file(String base, String mediaId) =>
      '$base/${safeAttachmentIdSegment(mediaId)}.mp4';

  /// One read, awaited by everyone: a caller that arrives while it is running
  /// waits for it, rather than finding the store empty and then being
  /// overwritten when the read lands.
  Future<void> _load(String base) => _loading ??= _read(base);

  Future<void> _read(String base) async {
    final bytes = await readAttachmentBytes('$base/index.json');
    if (bytes == null) return;
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      _list = [
        for (final m in json['list'] as List)
          ClientExerciseMedia.fromJson(m as Map<String, dynamic>),
      ];
      _stored = {...(json['stored'] as List).cast<String>()};
    } catch (_) {
      // A corrupt index costs the list and the right to call a file stored;
      // the files themselves are overwritten or swept later.
    }
  }

  Future<void> _save(String base) => writeAttachmentBytes(
    '$base/index.json',
    Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'list': [for (final m in _list) m.toJson()],
          'stored': _stored.toList(),
        }),
      ),
    ),
  );

  /// The list as the server last gave it. Empty on web and before any read.
  Future<List<ClientExerciseMedia>> savedList() async {
    final base = await _base();
    if (base == null) return const [];
    await _load(base);
    return _list;
  }

  /// Keeps [list] and deletes every stored video it no longer names: replaced,
  /// removed, or the trainer is no longer this trainee's.
  Future<void> saveList(List<ClientExerciseMedia> list) async {
    final base = await _base();
    if (base == null) return;
    await _load(base);
    _list = list;
    final keep = {for (final m in list) m.mediaId};
    for (final gone in _stored.difference(keep)) {
      await deleteAttachmentFile(_file(base, gone));
    }
    _stored = _stored.intersection(keep);
    await _save(base);
  }

  /// Where [mediaId] is on this device, or null.
  Future<String?> pathFor(String mediaId) async {
    final base = await _base();
    if (base == null) return null;
    await _load(base);
    return _stored.contains(mediaId) ? _file(base, mediaId) : null;
  }

  Future<void> put(String mediaId, Uint8List bytes) async {
    final base = await _base();
    if (base == null) return;
    await _load(base);
    await writeAttachmentBytes(_file(base, mediaId), bytes);
    _stored.add(mediaId);
    await _save(base);
  }

  /// Forgets the list but leaves the videos: for a sign-in, where the next read
  /// prunes whatever is not that account's. [wipeFiles] is a sign-out.
  Future<void> clear({bool wipeFiles = false}) async {
    final base = await _base();
    if (base == null) return;
    await _load(base);
    _list = const [];
    if (wipeFiles) {
      _stored = {};
      await deleteAttachmentDirectory(base);
    } else {
      await _save(base);
    }
  }
}
