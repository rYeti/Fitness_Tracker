import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/app_database.dart';
import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/providers/enums.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_api.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/chat/data/upload_progress.dart';
import 'package:ForgeForm/feature/chat/domain/attachment_crypto.dart';
import 'package:ForgeForm/feature/chat/domain/models/chat_attachment_ref.dart';
import 'package:ForgeForm/feature/chat/domain/models/thread_message.dart';
import 'package:ForgeForm/feature/chat/presentation/providers/chat_attachment_provider.dart';

/// Serves fixed bytes for any URL — no real HTTP, and no dependency on
/// [ChatAttachmentTransfer]'s real `Dio` instance ever being asked to do
/// anything.
class _FixedBytesTransfer extends ChatAttachmentTransfer {
  final Uint8List bytes;
  int? maxBytes;
  _FixedBytesTransfer(this.bytes);

  @override
  Future<Uint8List> download(
    Uri url, {
    required int maxBytes,
    void Function(int received, int total)? onProgress,
  }) async {
    this.maxBytes = maxBytes;
    return bytes;
  }
}

/// Passes ciphertext through unchanged — never actually reached by the test
/// this fake exists for, since a malformed `key`/`iv` fails at the
/// `base64Decode` call that builds this method's own arguments.
class _PassthroughCrypto implements AttachmentCrypto {
  @override
  Future<SealedAttachment> seal(Uint8List plaintext) async =>
      SealedAttachment(
        ciphertext: plaintext,
        key: Uint8List(32),
        iv: Uint8List(12),
      );

  @override
  Future<Uint8List?> open(
    Uint8List ciphertext, {
    required Uint8List key,
    required Uint8List iv,
  }) async => ciphertext;
}

/// Counts `mintDownload` calls rather than actually reaching a server — the
/// assertion this file exists for is that a call *never happens* for an
/// expired attachment, not what a real response would look like.
class _CountingChatAttachmentApi extends ChatAttachmentApi {
  int mintDownloadCalls = 0;

  _CountingChatAttachmentApi()
    : super(client: ApiClient(baseUrl: 'http://localhost'));

  @override
  Future<Map<String, dynamic>> mintDownload(String attachmentId) async {
    mintDownloadCalls++;
    return {'downloadUrl': 'http://localhost/attachments/$attachmentId'};
  }
}

ChatAttachmentRef _pictureRef({String id = 'att-1'}) {
  return ChatAttachmentRef(
    id: id,
    kind: MediaType.picture,
    mime: 'image/jpeg',
    name: 'photo.jpg',
    size: 1024,
    key: 'a2V5',
    iv: 'aXY=',
    sha256: 'deadbeef',
  );
}

ThreadMessage _message({
  required DateTime timestamp,
  required ChatAttachmentRef attachment,
}) {
  return ThreadMessage(
    messageId: 'm1',
    body: null,
    timestamp: timestamp,
    isMine: false,
    status: ChatMessageStatus.sent,
    attachment: attachment,
    uploadStatus: AttachmentUploadStatus.uploaded,
  );
}

void main() {
  group('upload progress', () {
    ThreadMessage uploading(ChatAttachmentRef ref) => ThreadMessage(
      messageId: 'm1',
      body: null,
      timestamp: DateTime.now().toUtc(),
      isMine: true,
      status: ChatMessageStatus.pending,
      attachment: ref,
      uploadStatus: AttachmentUploadStatus.uploading,
    );

    test('an uploading message carries the fraction that has gone up', () {
      final progress = UploadProgress();
      final provider = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        uploadProgress: progress,
      );
      final message = uploading(_pictureRef());

      expect(provider.stateFor(message).progress, isNull);

      progress.report('att-1', 300, 1000);

      final state = provider.stateFor(message);
      expect(state.phase, AttachmentPhase.uploading);
      expect(state.progress, 0.3);
    });

    test('a progress change tells listeners, so a bubble can redraw', () {
      final progress = UploadProgress();
      final provider = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        uploadProgress: progress,
      );
      var notified = 0;
      provider.addListener(() => notified++);

      progress.report('att-1', 500, 1000);

      expect(notified, 1);
    });

    test('UploadProgress ignores a total it was not given and small steps', () {
      final progress = UploadProgress();
      var notified = 0;
      progress.addListener(() => notified++);

      progress.report('a', 10, -1);
      progress.report('a', 10, 0);
      expect(progress.of('a'), isNull);
      expect(notified, 0);

      progress.report('a', 100, 1000);
      progress.report('a', 105, 1000); // +0.5%: under the step
      expect(notified, 1);
      progress.report('a', 1000, 1000); // completion always goes through
      expect(notified, 2);

      progress.finish('a');
      expect(progress.of('a'), isNull);
      expect(notified, 3);
    });
  });

  group('download bound', () {
    ThreadMessage incoming(ChatAttachmentRef ref) => _message(
      timestamp: DateTime.now().toUtc(),
      attachment: ref,
    );

    ChatAttachmentRef ref({required MediaType kind, required int size}) =>
        ChatAttachmentRef(
          id: 'att-1',
          kind: kind,
          mime: 'application/octet-stream',
          name: 'x',
          size: size,
          key: 'a2V5',
          iv: 'aXY=',
          sha256: 'deadbeef',
        );

    Future<int?> boundFor(ChatAttachmentRef r) async {
      final transfer = _FixedBytesTransfer(Uint8List(0));
      final provider = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        transfer: transfer,
      );
      await provider.fetch(incoming(r), threadId: 't');
      return transfer.maxBytes;
    }

    test('reads no more than the ciphertext the manifest describes', () async {
      expect(await boundFor(ref(kind: MediaType.picture, size: 1000)), 1016);
    });

    test('a manifest claiming 300 MB is still held to the server cap', () async {
      expect(
        await boundFor(ref(kind: MediaType.picture, size: 300 * 1024 * 1024)),
        8 * 1024 * 1024,
      );
      expect(
        await boundFor(ref(kind: MediaType.video, size: 300 * 1024 * 1024)),
        16 * 1024 * 1024,
      );
    });
  });

  group('retention', () {
    test('how old a message is depends on the provider\'s clock, not the machine\'s', () {
      final message = _message(
        timestamp: DateTime.utc(2026, 8, 26),
        attachment: _pictureRef(),
      );

      final theNextDay = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        now: () => DateTime.utc(2026, 8, 27),
      );
      final aYearOn = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        now: () => DateTime.utc(2027, 8, 27),
      );

      expect(theNextDay.stateFor(message).phase, isNot(AttachmentPhase.expired));
      expect(aYearOn.stateFor(message).phase, AttachmentPhase.expired);
    });

    test('the window is whatever the server last reported, not a constant', () {
      var days = 10;
      final provider = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
        retentionDays: () => days,
      );
      final message = _message(
        timestamp: DateTime.now().toUtc().subtract(const Duration(days: 20)),
        attachment: _pictureRef(),
      );

      expect(provider.stateFor(message).phase, AttachmentPhase.expired);

      days = 30;
      expect(provider.stateFor(message).phase, isNot(AttachmentPhase.expired));
    });

    test('a message inside the retention window is not expired', () {
      final provider = ChatAttachmentProvider(
        api: _CountingChatAttachmentApi(),
      );
      final message = _message(
        timestamp: DateTime.now().toUtc().subtract(const Duration(days: 10)),
        attachment: _pictureRef(),
      );

      expect(provider.stateFor(message).phase, isNot(AttachmentPhase.expired));
    });

    test(
      'a message past the retention window is expired without a store lookup',
      () {
        final provider = ChatAttachmentProvider(
          api: _CountingChatAttachmentApi(),
        );
        final message = _message(
          timestamp: DateTime.now().toUtc().subtract(const Duration(days: 46)),
          attachment: _pictureRef(),
        );

        expect(provider.stateFor(message).phase, AttachmentPhase.expired);
      },
    );

    // The load-bearing assertion: whatever prompted a fetch on an expired
    // attachment — auto-download, a retry tap, a stale rebuild — must never
    // reach the network. R2 has already forgotten the blob; a request would
    // only cost a round trip to learn what stateFor already knew.
    test(
      'fetch never mints a download URL for an expired attachment',
      () async {
        final api = _CountingChatAttachmentApi();
        final provider = ChatAttachmentProvider(api: api);
        final message = _message(
          timestamp: DateTime.now().toUtc().subtract(const Duration(days: 90)),
          attachment: _pictureRef(),
        );

        await provider.fetch(message, threadId: 'thread-1');

        expect(api.mintDownloadCalls, 0);
        expect(provider.stateFor(message).phase, AttachmentPhase.expired);
      },
    );

    test(
      'ensureAutoFetched also never fetches an expired attachment',
      () async {
        final api = _CountingChatAttachmentApi();
        final provider = ChatAttachmentProvider(api: api);
        final message = _message(
          timestamp: DateTime.now().toUtc().subtract(const Duration(days: 90)),
          attachment: _pictureRef(),
        );

        provider.ensureAutoFetched(message, threadId: 'thread-1');
        await Future<void>.delayed(Duration.zero);

        expect(api.mintDownloadCalls, 0);
      },
    );
  });

  group('upload in flight', () {
    test(
      'fetch is a no-op while this device is still uploading the attachment',
      () async {
        final api = _CountingChatAttachmentApi();
        final provider = ChatAttachmentProvider(api: api);
        final message = ThreadMessage(
          messageId: 'm1',
          body: null,
          timestamp: DateTime.now().toUtc(),
          isMine: true,
          status: ChatMessageStatus.pending,
          attachment: _pictureRef(),
          uploadStatus: AttachmentUploadStatus.uploading,
        );

        expect(provider.stateFor(message).phase, AttachmentPhase.uploading);

        await provider.fetch(message, threadId: 'thread-1');

        expect(api.mintDownloadCalls, 0);
      },
    );
  });

  group('fetch failure handling', () {
    // Before this, `fetch`'s inner closure only caught `DioException`. A
    // `FormatException` from a malformed `key`/`iv` — or any other exception
    // that isn't a `DioException` — escaped the closure entirely: the state
    // update and `_cache.inFlight.remove` after it never ran, so the bubble
    // stuck at `downloading` forever and the same rejected future was
    // rethrown to every later caller for that id.
    test(
      'a malformed key/iv leaves a recoverable downloadFailed state, not a stuck downloading one',
      () async {
        final bytes = Uint8List.fromList([1, 2, 3, 4]);
        final digest = crypto.sha256.convert(bytes).toString();

        final api = _CountingChatAttachmentApi();
        final provider = ChatAttachmentProvider(
          api: api,
          transfer: _FixedBytesTransfer(bytes),
          crypto: _PassthroughCrypto(),
        );
        final ref = ChatAttachmentRef(
          id: 'att-broken',
          kind: MediaType.picture,
          mime: 'image/jpeg',
          name: 'photo.jpg',
          size: bytes.length,
          // Not valid base64 -- what fetch() used to have no answer for.
          key: 'not valid base64 !!!',
          iv: 'also not valid base64 !!!',
          sha256: digest,
        );
        final message = _message(
          timestamp: DateTime.now().toUtc(),
          attachment: ref,
        );

        await provider.fetch(message, threadId: 'thread-1');

        final state = provider.stateFor(message);
        expect(state.phase, AttachmentPhase.downloadFailed);

        // Recoverable: a second attempt is a fresh try, not the same
        // poisoned future rethrown.
        await provider.fetch(message, threadId: 'thread-1');
        expect(provider.stateFor(message).phase, AttachmentPhase.downloadFailed);
      },
    );

    test('a sha256 mismatch fails the fetch without decrypting', () async {
      final bytes = Uint8List.fromList([9, 9, 9]);

      final api = _CountingChatAttachmentApi();
      final provider = ChatAttachmentProvider(
        api: api,
        transfer: _FixedBytesTransfer(bytes),
        crypto: _PassthroughCrypto(),
      );
      final ref = ChatAttachmentRef(
        id: 'att-tampered',
        kind: MediaType.picture,
        mime: 'image/jpeg',
        name: 'photo.jpg',
        size: bytes.length,
        key: 'a2V5',
        iv: 'aXY=',
        sha256: '0000000000000000000000000000000000000000000000000000000000000000',
      );
      final message = _message(timestamp: DateTime.now().toUtc(), attachment: ref);

      await provider.fetch(message, threadId: 'thread-1');

      expect(provider.stateFor(message).phase, AttachmentPhase.downloadFailed);
    });
  });
}
