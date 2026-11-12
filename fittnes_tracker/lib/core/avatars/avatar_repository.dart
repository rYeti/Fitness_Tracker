import 'dart:typed_data';

import 'package:ForgeForm/core/di/service_locator.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';

/// One person's profile picture as `GET api/Avatar` lists it. [avatarId] names
/// the picture itself: a new picture is a new id, so bytes kept under it are
/// never stale. [url] is short-lived, and null for a picture this device has
/// just uploaded and so already holds.
class AvatarRef {
  final String avatarId;
  final Uri? url;

  const AvatarRef(this.avatarId, this.url);
}

/// `AvatarsDto`: the pictures the signed-in user may see.
class AvatarList {
  /// The signed-in user's own id, which nothing else on the device supplies
  /// to a widget.
  final String me;

  /// False when the server has no object store: setting one is not offered.
  final bool enabled;

  /// The cap a picture is downscaled to fit, as the server reports it.
  final int maxBytes;

  /// By user id: the caller, and the other side of each Active relationship.
  final Map<String, AvatarRef> people;

  const AvatarList({
    required this.me,
    required this.enabled,
    required this.maxBytes,
    required this.people,
  });

  factory AvatarList.fromJson(Map<String, dynamic> json) {
    final people = <String, AvatarRef>{};
    for (final entry in json['people'] as List? ?? const []) {
      if (entry is! Map) continue;
      final userId = entry['userId'];
      final avatarId = entry['avatarId'];
      final url = Uri.tryParse(entry['url'] as String? ?? '');
      // One malformed entry costs one picture, not the list.
      if (userId is! String || avatarId is! String || url == null) continue;
      people[userId] = AvatarRef(avatarId, url);
    }
    return AvatarList(
      me: json['me'] as String? ?? '',
      enabled: json['enabled'] as bool? ?? false,
      maxBytes: (json['maxBytes'] as num?)?.toInt() ?? 0,
      people: people,
    );
  }
}

/// Profile pictures over `api/Avatar`. docs/profile-pictures.md.
class AvatarRepository {
  final ApiClient? _injected;
  final ChatAttachmentTransfer _transfer;

  AvatarRepository({ApiClient? client, ChatAttachmentTransfer? transfer})
    : _injected = client,
      // The bucket is not the API: no bearer header, no refresh-on-401.
      _transfer = transfer ?? ChatAttachmentTransfer();

  ApiClient get _client =>
      _injected ?? sl<ApiClient>(instanceName: backendApiClient);

  Future<AvatarList> list() async {
    final response = await _client.get('api/Avatar');
    return AvatarList.fromJson(response.data as Map<String, dynamic>);
  }

  /// Uploads [jpeg] under [id] and makes it the caller's picture. Safe to
  /// repeat with the same id: the PUT overwrites and the set is idempotent.
  Future<void> set(String id, Uint8List jpeg) async {
    final minted =
        (await _client.post('api/Avatar/upload', data: {'avatarId': id})).data
            as Map<String, dynamic>;
    await _transfer.upload(Uri.parse(minted['uploadUrl'] as String), jpeg);
    await _client.put('api/Avatar', data: {'avatarId': id});
  }

  Future<void> remove() async {
    await _client.delete('api/Avatar');
  }

  Future<Uint8List> download(Uri url) => _transfer.download(url);
}
