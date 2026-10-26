import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/services/push_messages.dart';
import 'package:ForgeForm/core/services/push_service.dart';

/// What each data-only push does, in the foreground and in the background.
/// `sync_requested` is new with part four of the sync rework
/// (`docs/sync-architecture.md`); chat must behave exactly as it did.
///
/// Each test was run with the one rule it pins taken out, and failed there.
void main() {
  late List<Map<String, dynamic>> shownChats;
  late int syncRequests;

  Future<void> showChat(Map<String, dynamic> data) async => shownChats.add(data);
  void requestSync() => syncRequests++;
  Future<bool> signedIn() async => true;
  Future<bool> signedOut() async => false;

  setUp(() {
    shownChats = [];
    syncRequests = 0;
  });

  const syncRequested = {'type': 'sync_requested'};
  const chatMessage = {
    'type': 'chat_message',
    'threadId': 'trainer-1',
    'senderName': 'Robert Meyer',
    'ciphertext': 'b64',
    'iv': 'iv',
    'encryptionVersion': '2',
  };

  group('a sync_requested', () {
    test('in the foreground asks for a pull and shows nothing', () async {
      await handleForegroundPush(
        syncRequested,
        isSignedIn: signedIn,
        showChat: showChat,
        requestSync: requestSync,
      );

      expect(syncRequests, 1);
      expect(shownChats, isEmpty);
    });

    test('in the background shows nothing', () async {
      await handleBackgroundPush(syncRequested, isSignedIn: signedIn, showChat: showChat);

      expect(shownChats, isEmpty);
    });
  });

  group('a chat message, as before', () {
    test('in the foreground is shown, and asks for no pull', () async {
      await handleForegroundPush(
        chatMessage,
        isSignedIn: signedIn,
        showChat: showChat,
        requestSync: requestSync,
      );

      expect(shownChats, [chatMessage]);
      expect(syncRequests, 0);
    });

    test('in the background is shown', () async {
      await handleBackgroundPush(chatMessage, isSignedIn: signedIn, showChat: showChat);

      expect(shownChats, [chatMessage]);
    });
  });

  // docs/security-revocation-reach.md: a session that ended by expiry or a
  // reset could not unregister this device, and the chat key survives
  // sign-out, so a push can still arrive here and still be decryptable.
  group('a signed-out device', () {
    test('shows no chat in the background', () async {
      await handleBackgroundPush(
        chatMessage,
        isSignedIn: signedOut,
        showChat: showChat,
      );

      expect(shownChats, isEmpty);
    });

    test('shows no chat and pulls nothing in the foreground', () async {
      await handleForegroundPush(
        chatMessage,
        isSignedIn: signedOut,
        showChat: showChat,
        requestSync: requestSync,
      );
      await handleForegroundPush(
        syncRequested,
        isSignedIn: signedOut,
        showChat: showChat,
        requestSync: requestSync,
      );

      expect(shownChats, isEmpty);
      expect(syncRequests, 0);
    });
  });

  test('a type this build does not know does nothing anywhere', () async {
    const unknown = {'type': 'licence_changed'};

    await handleForegroundPush(
      unknown,
      isSignedIn: signedIn,
      showChat: showChat,
      requestSync: requestSync,
    );
    await handleBackgroundPush(unknown, isSignedIn: signedIn, showChat: showChat);

    expect(shownChats, isEmpty);
    expect(syncRequests, 0);
  });

  test('PushService hands a requested pull to whoever is listening', () async {
    final push = PushService(client: ApiClient(baseUrl: 'https://example.invalid/'));
    final heard = <void>[];
    final subscription = push.onSyncRequested.listen(heard.add);

    push.requestSync();
    await Future<void>.delayed(Duration.zero);

    expect(heard, hasLength(1));
    await subscription.cancel();
    await push.dispose();
  });
}
